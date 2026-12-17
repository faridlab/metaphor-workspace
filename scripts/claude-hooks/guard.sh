#!/bin/sh
# The workspace's Claude Code PreToolUse hook: refuses the tool calls that most often break a
# Metaphor consumer workspace, and says what to do instead. See README.md beside this file.
#
#   1. modules/ is read-only        edits, writes and shell writes under <workspace>/modules/
#   2. generated files stay as is   a file whose header carries a generator banner, unless it is
#                                   `*.ext.rs` or matched by `user_owned:` in metaphor.codegen.yaml
#   3. other repos stay untouched   folders listed in protected-paths.txt (empty by default) or in
#                                   METAPHOR_GUARD_PROTECTED_PATHS (colon-separated)
#   4. secret env files stay unread `.env` and `.env.*` (not `*.example`) through Read, Edit, Write
#                                   and the common shell readers
#
# It reads the hook input (JSON) on stdin and answers on stdout with a deny decision, or says
# nothing to let the call run. It needs only sh, awk, sed and grep; it never touches the network.
# The shell analysis is a best-effort heuristic (quotes, here-documents, redirects, tee, sed -i,
# cp/mv/rm, dd, git checkout/restore, inline interpreter code); the pre-push checks are the backstop.
#
# When the guard itself fails, a read still passes and every other call is refused, so a broken
# guard never lets a risky call through.
#
# strict-mode-ok: a hook must answer every call; under -e a failed probe would end the script with
# an error status, and Claude Code lets the call run after a hook error.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
root=$(CDPATH='' cd -- "$here/../.." && pwd -P)
input=$(cat)

# The string value of the first top-level-looking "KEY": "..." in the JSON, still escaped.
json_str() {
    printf '%s' "$input" | tr '\n\r' '  ' | awk -v key="$1" '{
        pat = "\"" key "\"[ \t]*:[ \t]*\"([^\"\\\\]|\\\\.)*\""
        if (match($0, pat)) {
            s = substr($0, RSTART, RLENGTH)
            sub("^\"" key "\"[ \t]*:[ \t]*\"", "", s)
            sub(/"$/, "", s)
            print s
        }
    }'
}

# Undo the JSON escapes that matter for a path or a command.
unjson() {
    sed -e 's/\\n/\
/g' -e 's/\\t/ /g' -e 's/\\"/"/g' -e 's/\\\//\//g' -e 's/\\\\/\\/g'
}

# deny KIND REASON FIX: the answer for a refused call. Never returns.
deny() {
    text=$(printf '%s\n  fix: %s\n  see: scripts/claude-hooks/README.md#%s' "$2" "$3" "$1")
    esc=$(printf '%s' "$text" | tr -d '\000-\010\013-\037' | sed 's/\\/\\\\/g; s/"/\\"/g' \
        | awk 'BEGIN { ORS = "" } { if (NR > 1) print "\\n"; print }')
    printf '{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny", '
    printf '"permissionDecisionReason": "%s"}}\n' "$esc"
    exit 0
}

# under PATH DIR: true when PATH is inside DIR (not DIR itself).
under() {
    case "$1" in "$2"/*) return 0 ;; esac
    return 1
}

# norm PATH: an absolute path without `.`, `..` or doubled slashes (lexical).
norm() {
    printf '%s' "$1" | awk -F/ '{
        n = 0
        for (i = 1; i <= NF; i++) {
            if ($i == "" || $i == ".") continue
            if ($i == "..") { if (n > 0) n--; continue }
            a[++n] = $i
        }
        out = ""
        for (i = 1; i <= n; i++) out = out "/" a[i]
        print (out == "" ? "/" : out)
    }'
}

# physical PATH: norm, with the part that exists resolved through symlinks (macOS /tmp, /var).
physical() {
    p=$(norm "$1")
    tail=''
    while [ "$p" != "/" ] && [ ! -d "$p" ]; do
        tail="/${p##*/}$tail"
        p=${p%/*}
        [ -z "$p" ] && p=/
    done
    base=$(CDPATH='' cd -- "$p" 2>/dev/null && pwd -P) || base=$p
    printf '%s%s' "${base%/}" "$tail"
}

# resolve PATH: absolute and physical; a relative path is read against the call's folder.
resolve() {
    case "$1" in
        \~/*) set -- "$HOME/${1#\~/}" ;;
        /*) ;;
        *) set -- "${cwd:-$PWD}/$1" ;;
    esac
    physical "$1"
}

# Rule 1: modules/ of this workspace, or of any folder above the path that holds a metaphor.yaml.
check_modules() { # ABSOLUTE-PATH
    if under "$1" "$root/modules"; then
        deny modules-readonly "$1 is inside the workspace's modules/ folder: read-only upstream clones that \`metaphor sync\` overwrites." \
            "fix the module upstream, release it, bump the version (cargo update in the service, or its ref in metaphor.yaml), then run \`metaphor sync\`"
    fi
    d=${1%/*}
    while [ -n "$d" ]; do
        if [ -f "$d/metaphor.yaml" ] && under "$1" "$d/modules"; then
            deny modules-readonly "$1 is inside a workspace's modules/ folder ($d/modules): read-only upstream clones that \`metaphor sync\` overwrites." \
                "fix the module upstream, release it, bump the version, then run \`metaphor sync\` in that workspace"
        fi
        d=${d%/*}
    done
}

# Rule 3: folders listed in protected-paths.txt and METAPHOR_GUARD_PROTECTED_PATHS. A line that
# starts with `!` is an exception. The workspace itself is never counted as another repo.
protected_entries() {
    {
        [ -f "$here/protected-paths.txt" ] && cat "$here/protected-paths.txt"
        printf '%s\n' "${METAPHOR_GUARD_PROTECTED_PATHS:-}" | tr ':' '\n'
    } 2>/dev/null | sed -e 's/[[:space:]]*#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d'
}
check_protected() { # ABSOLUTE-PATH
    if [ "$1" = "$root" ] || under "$1" "$root"; then return 0; fi
    hit=''
    allowed=''
    for entry in $(protected_entries | sed 's/ /\\040/g'); do
        entry=$(printf '%s' "$entry" | sed 's/\\040/ /g')
        neg=''
        case "$entry" in "!"*) neg=1; entry=${entry#!} ;; esac
        case "$entry" in \~/*) entry="$HOME/${entry#\~/}" ;; esac
        entry=$(physical "$entry")
        if [ "$1" = "$entry" ] || under "$1" "$entry"; then
            if [ -n "$neg" ]; then allowed=1; else hit=$entry; fi
        fi
    done
    if [ -n "$hit" ] && [ -z "$allowed" ]; then
        deny foreign-repo "$1 belongs to another repo ($hit), outside this workspace." \
            "open a session in that repo and read its CLAUDE.md first; the folders the guard protects are listed in scripts/claude-hooks/protected-paths.txt"
    fi
}

# Rule 2: an existing file that a generator wrote.
codegen_root() { # ABSOLUTE-PATH: the nearest folder above it (at most 15 up) with metaphor.codegen.yaml
    d=${1%/*}
    i=0
    while [ -n "$d" ] && [ "$i" -lt 15 ]; do
        if [ -f "$d/metaphor.codegen.yaml" ]; then printf '%s' "$d"; return 0; fi
        d=${d%/*}
        i=$((i + 1))
    done
    return 1
}
in_apps() { # ABSOLUTE-PATH: inside <workspace>/apps/
    if under "$1" "$root/apps"; then return 0; fi
    d=${1%/*}
    while [ -n "$d" ]; do
        if [ -f "$d/metaphor.yaml" ] && under "$1" "$d/apps"; then return 0; fi
        d=${d%/*}
    done
    return 1
}
# user_owned_match YAML RELATIVE-PATH: true when a `user_owned:` glob of the YAML matches.
user_owned_match() {
    awk -v rel="$2" '
        function g2r(p,   i, c, out) {
            out = "^"; i = 1
            while (i <= length(p)) {
                c = substr(p, i, 1)
                if (substr(p, i, 3) == "**/") { out = out "(.*/)?"; i += 3 }
                else if (substr(p, i, 2) == "**") { out = out ".*"; i += 2 }
                else if (c == "*") { out = out "[^/]*"; i++ }
                else if (c == "?") { out = out "[^/]"; i++ }
                else { if (index(".+^$(){}|[]\\", c)) out = out "\\"; out = out c; i++ }
            }
            return out "$"
        }
        /^user_owned[ \t]*:/ { inside = 1; next }
        inside && /^[A-Za-z_][A-Za-z0-9_-]*[ \t]*:/ { exit }
        inside && /^[ \t]*-/ {
            g = $0
            sub(/^[ \t]*-[ \t]*/, "", g); sub(/[ \t]+#.*$/, "", g); sub(/[ \t]+$/, "", g)
            gsub(/^["\047]|["\047]$/, "", g)
            if (g != "" && rel ~ g2r(g)) found = 1
        }
        END { exit(found ? 0 : 1) }
    ' "$1"
}
check_generated() { # ABSOLUTE-PATH: only for a file that exists
    f=$1
    [ -f "$f" ] || return 0
    case "${f##*/}" in *.ext.rs) return 0 ;; esac
    cg=$(codegen_root "$f") || cg=''
    if [ -z "$cg" ] && ! in_apps "$f"; then return 0; fi
    head=$(head -n 15 "$f" 2>/dev/null | tr -d '\000')
    case "$head" in *"Safe to edit"*) return 0 ;; esac
    banner=$(printf '%s\n' "$head" \
        | grep -Ei '(auto-)?generated[[:space:]]+by[[:space:]]+(metaphor|backbone)-(schema|webgen|cli)' | head -n 1) || return 0
    [ -n "$banner" ] || return 0
    if [ -n "$cg" ] && user_owned_match "$cg/metaphor.codegen.yaml" "${f#"$cg"/}"; then return 0; fi
    stem=${f##*/}
    stem=${stem%.*}
    banner=$(printf '%s' "$banner" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | cut -c1-100)
    deny generated-file "$f is generated (its header says \"$banner\"); the next regeneration overwrites any hand edit." \
        "put hand code in \`$stem.ext.rs\` beside it (or a folder listed under user_owned: in metaphor.codegen.yaml); to change what is generated, change the schema and run \`metaphor schema generate\`"
}

# Rule 4: a secret env file is \`.env\` or \`.env.*\` that is not an example.
is_secret() { # PATH
    case "${1##*/}" in
        .env.example | .env.*.example | .env.sample | .env.*.sample | .env.template | .env.*.template) return 1 ;;
        .env | .env.*) return 0 ;;
    esac
    return 1
}
check_secret() { # PATH
    if is_secret "$1"; then
        deny secret-env-file "$1 is a secret env file: reading or printing it puts the values into transcripts and logs." \
            "read the matching *.example for the variable names; ask the owner to set a value; source it silently with \`set -a; . <file>; set +a\` when a command needs it"
    fi
}

# Everything a Bash command writes, removes or reads, one `KIND<TAB>target` line each:
# W overwritten or created, D removed or moved away, R read (for the secret rule), G a git folder,
# I inline interpreter code, U a write target the guard cannot read.
analyse_bash() {
    awk '
    function flush() { if (inword) { toks[++nt] = cur; kinds[nt] = nextkind; nextkind = ""; cur = ""; inword = 0 } }
    function emit(k, t) {
        if (t ~ /^[$`]/ || t ~ /\$\{?[A-Za-z_(]/) { if (k == "W" || k == "D") print "U\t" t; return }
        if (t == "" || t == "/dev/null" || t ~ /^&/) return
        if (t !~ /^[\/~]/ && cwdrel != "") t = cwdrel "/" t
        print k "\t" t
    }
    function base(p,   n, a) { n = split(p, a, "/"); return a[n] }
    function segment(   i, cmd, args, na, c, opts, nonopt, nn, hasI, w, j, k, sub1, dd) {
        flush()
        if (nt == 0) { return }
        cmd = ""; na = 0; nn = 0; hasI = 0; sub1 = ""
        for (i = 1; i <= nt; i++) {
            if (kinds[i] == "REDIR") { emit("W", toks[i]); continue }
            if (kinds[i] == "SKIP") continue
            if (cmd == "") {
                if (toks[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) continue
                if (toks[i] ~ /^(sudo|env|command|exec|time|nohup|builtin)$/) continue
                cmd = base(toks[i]); continue
            }
            args[++na] = toks[i]
        }
        if (cmd == "") { nt = 0; return }
        for (i = 1; i <= na; i++) {
            if (args[i] == "--") { for (j = i + 1; j <= na; j++) nonopt[++nn] = args[j]; break }
            if (args[i] ~ /^-/ && args[i] != "-") {
                if (args[i] ~ /^--in-place/ || args[i] ~ /^-[A-Za-z]*i/ ) hasI = 1
                if (args[i] ~ /^-[ce]$/ || args[i] ~ /^-[a-z]*[ce]$/) inl = 1
                continue
            }
            nonopt[++nn] = args[i]
        }
        if (cmd == "cd") { if (nn >= 1) { t = nonopt[1]; if (t ~ /^\//) cwdrel = t; else if (t ~ /^[$`~-]/) cwdrel = cwdrel; else cwdrel = (cwdrel == "" ? t : cwdrel "/" t) } }
        else if (cmd == "tee") { for (i = 1; i <= nn; i++) emit("W", nonopt[i]) }
        else if (cmd == "sed" || cmd == "perl") { if (hasI) for (i = 1; i <= nn; i++) emit("W", nonopt[i]); else if (cmd == "sed") for (i = 1; i <= nn; i++) emit("R", nonopt[i]) }
        else if (cmd == "cp" || cmd == "install" || cmd == "rsync" || cmd == "ln" || cmd == "mv") {
            if (nn >= 2) {
                emit("W", nonopt[nn])
                for (i = 1; i < nn; i++) {
                    emit("W", nonopt[nn] "/" base(nonopt[i]))
                    if (cmd == "mv") emit("D", nonopt[i]); else if (cmd != "ln") emit("R", nonopt[i])
                }
            }
        }
        else if (cmd ~ /^(rm|rmdir|unlink)$/) { for (i = 1; i <= nn; i++) { if (nonopt[i] == "modules" || nonopt[i] == "modules/") continue; emit("D", nonopt[i]) } }
        else if (cmd == "shred" || cmd == "truncate") { for (i = 1; i <= nn; i++) emit("W", nonopt[i]) }
        else if (cmd == "dd") { for (i = 1; i <= na; i++) if (args[i] ~ /^of=/) emit("W", substr(args[i], 4)) }
        else if (cmd == "git") {
            dir = ""
            for (i = 1; i <= na; i++) { if (args[i] == "-C" && i < na) { dir = args[i + 1]; i++; continue } if (args[i] !~ /^-/) { sub1 = args[i]; break } }
            if (sub1 ~ /^(checkout|restore|reset|clean|apply|am|rm|mv|stash|merge|pull|rebase|cherry-pick|revert|switch|commit|add)$/) {
                gd = (dir != "" ? dir : "."); if (gd !~ /^\// && cwdrel != "") gd = cwdrel "/" gd
                print "G\t" gd
                if (sub1 == "checkout" || sub1 == "restore") { seen = 0; for (i = 1; i <= na; i++) { if (args[i] == "--") seen = 1; else if (seen) emit("W", args[i]) } }
            }
        }
        else if (cmd ~ /^(cat|head|tail|less|more|bat|nl|od|xxd|strings|grep|egrep|fgrep|awk|gawk|cut|sort|uniq|diff|cmp|base64|openssl|jq|yq|source|\.)$/) {
            if (cmd != "source" && cmd != ".") for (i = 1; i <= nn; i++) emit("R", nonopt[i])
        }
        else if (cmd ~ /^(python|python3|node|ruby|perl|php|deno|bun)[0-9.]*$/) { if (inl || sawheredoc) print "I\t" cmd }
        nt = 0; inl = 0
    }
    {
        # Here-documents: keep the command line, drop the body.
        line = $0
        if (skiptag != "") { t = line; sub(/^[ \t]+/, "", t); if (t == skiptag || line == skiptag) skiptag = ""; next }
        if (match(line, /<<-?[ \t]*["\047]?[A-Za-z_][A-Za-z0-9_]*["\047]?/) && line !~ /<<</) {
            tag = substr(line, RSTART, RLENGTH); sub(/^<<-?[ \t]*["\047]?/, "", tag); sub(/["\047]$/, "", tag)
            skiptag = tag; sawheredoc = 1
        }
        n = length(line); q = ""
        for (p = 1; p <= n; p++) {
            ch = substr(line, p, 1)
            if (q == "\047") { if (ch == "\047") q = ""; else { cur = cur ch; inword = 1 } continue }
            if (q == "\"") {
                if (ch == "\\" && p < n) { p++; cur = cur substr(line, p, 1); inword = 1; continue }
                if (ch == "\"") { q = ""; continue }
                cur = cur ch; inword = 1; continue
            }
            if (ch == "\\" && p < n) { p++; cur = cur substr(line, p, 1); inword = 1; continue }
            if (ch == "\047" || ch == "\"") { q = ch; inword = 1; continue }
            if (ch == " " || ch == "\t") { flush(); continue }
            if (ch == ";" || ch == "|" || ch == "(" || ch == ")" || (ch == "&" && substr(line, p + 1, 1) != ">")) {
                segment(); if (ch == "&" && substr(line, p + 1, 1) == "&") p++; if (ch == "|" && substr(line, p + 1, 1) == "|") p++; continue
            }
            if (ch == "&" && substr(line, p + 1, 1) == ">") { flush(); p++; if (substr(line, p + 1, 1) == ">") p++; nextkind = "REDIR"; continue }
            if (ch == ">") {
                if (inword && cur ~ /^[0-9]$/) { cur = ""; inword = 0 } else flush()
                if (substr(line, p + 1, 1) == ">") p++
                if (substr(line, p + 1, 1) == "&") { p++; nextkind = "SKIP" } else { if (substr(line, p + 1, 1) == "|") p++; nextkind = "REDIR" }
                while (substr(line, p + 1, 1) == " ") p++
                continue
            }
            if (ch == "<") { flush(); while (substr(line, p + 1, 1) == "<") p++; nextkind = "SKIP"; while (substr(line, p + 1, 1) == " ") p++; continue }
            cur = cur ch; inword = 1
        }
        segment()
    }
    '
}

main() {
    tool=$(json_str tool_name)
    cwd=$(json_str cwd | unjson)
    [ -n "$cwd" ] || cwd=$PWD

    case "$tool" in
        Edit | Write | MultiEdit | NotebookEdit | Read)
            raw=$(json_str file_path)
            [ -n "$raw" ] || raw=$(json_str notebook_path)
            if [ -z "$raw" ]; then
                if [ "$tool" = Read ]; then return 0; fi
                deny guard-failed "the guard could not read the target path of this $tool call, so it refuses the call." \
                    "run \`sh scripts/claude-hooks/guard.test.sh\` to check the hook, then retry"
            fi
            path=$(resolve "$(printf '%s' "$raw" | unjson)")
            check_secret "$path"
            if [ "$tool" != Read ]; then
                check_modules "$path"
                check_protected "$path"
                check_generated "$path"
            fi
            ;;
        Bash)
            cmd=$(json_str command | unjson)
            [ -n "$cmd" ] || return 0
            findings=$(printf '%s\n' "$cmd" | analyse_bash)
            tab=$(printf '\t')
            while IFS="$tab" read -r kind target; do
                [ -n "$kind" ] || continue
                case "$kind" in
                    U)
                        case "$cmd" in
                            *modules/*)
                                deny shell-write-unseen "this command writes to a target the guard cannot read ($target) and it mentions modules/, so it refuses it." \
                                    "name each file on the command line; hand code goes through Edit or Write in a \`*.ext.rs\` or \`user_owned:\` file, never into modules/"
                                ;;
                        esac
                        ;;
                    I)
                        case "$cmd" in
                            *modules/*)
                                deny shell-write-unseen "this command runs inline $target code that mentions modules/; the guard cannot tell whether it writes there." \
                                    "run read-only code, or name the files and use Edit or Write for changes outside modules/"
                                ;;
                        esac
                        ;;
                    G)
                        gd=$(resolve "$target")
                        check_modules "$gd/x"
                        ;;
                    R)
                        check_secret "$target"
                        ;;
                    W | D)
                        path=$(resolve "$target")
                        check_modules "$path"
                        check_protected "$path"
                        if [ "$kind" = W ]; then check_generated "$path"; fi
                        ;;
                esac
            done <<EOF
$findings
EOF
            ;;
    esac
    warn_hooks
    return 0
}

# Once per machine and workspace: say so when the git hooks are not switched on.
warn_hooks() {
    [ -d "$root/.githooks" ] || return 0
    [ -d "$root/.git" ] || [ -f "$root/.git" ] || return 0
    marker="${TMPDIR:-/tmp}/metaphor-guard-hooks-$(id -u)-$(printf '%s' "$root" | cksum | cut -d' ' -f1)"
    [ -f "$marker" ] && return 0
    if [ -z "$(git -C "$root" config --get core.hooksPath 2>/dev/null)" ]; then
        : > "$marker" 2>/dev/null
        printf '{"systemMessage": "The workspace git hooks are not switched on (commit-guard on commits and pushes, the env contract on push). Run once: git config core.hooksPath .githooks"}\n'
    fi
}

# A read passes when the guard breaks; anything else is refused with the reason.
out=$(main 2>/dev/null)
status=$?
if [ "$status" -ne 0 ]; then
    tool=$(json_str tool_name)
    case "$tool" in
        Read | Grep | Glob | LS | NotebookRead) exit 0 ;;
    esac
    deny guard-failed "the guard hook failed (status $status) on this $tool call, so it refuses the call; reads still pass." \
        "run \`sh scripts/claude-hooks/guard.test.sh\` to find the failure, and fix scripts/claude-hooks/guard.sh"
fi
[ -n "$out" ] && printf '%s\n' "$out"
exit 0
