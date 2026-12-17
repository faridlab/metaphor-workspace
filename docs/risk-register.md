# Risk register

## What goes here

A change that touches money, auth or permissions, order or payment state, data erasure or privacy, or a
contract other modules use gets one line in this register when it merges: the date, what changed, and
which suite, walk or chaos run proves it. The line stays open until that proof has run on the tagged
tree (the weekly full run is the natural moment); the person or agent who runs it then closes the line
with the result. `metaphor done` looks here before it calls a tracked task finished, and a task that
touches one of these areas without a line is reported as missing one. A change that only looks risky and
is not (a rename, a comment) needs no line; say why in the task's report instead.

Keep each line self-contained: someone reading it in a year, without the conversation that made the
change, must understand what changed and how to re-prove it. Name the proof precisely (a test target, a
chaos experiment, a walk), not "tested".

| Date | What changed | Proven by | Status |
|---|---|---|---|
