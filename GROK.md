# Working on Ace Wombat (Grok sessions)

These rules apply to any Grok session that edits this repo. They exist because earlier sessions shipped missing preloads, used fields that do not exist, wrote lazy tests, and introduced parse errors.

## True Star first

- Check every change against the True Star tab. If the North Star disagrees, the True Star wins.
- Do not invent rules. If the True Star is silent, ask before adding behavior.

## File writes

- Use the GitHub API for every write. Do not use the web editor on files larger than a few hundred lines. The web editor has truncated `jet.gd` and left extra tabs in `sim_world.gd`.
- One concern per commit. The commit message states that concern.
- Before pushing a test file, confirm every class it uses has a `preload` at the top. A missing preload stops the test runner for every session.
- Before pushing any file, confirm it parses. A load check is the minimum.

## Fields and APIs

- Do not invent fields. Jets have `core_spool` and `afterburner`, not `throttle`. Missiles have the fields declared in `missile.gd`. If a field is not in the class, do not read or write it.
- When the other session reports a field does not exist, fix the call site. Do not add the field unless the True Star requires it.

## Tests

- A gate test has multiple trials, a numeric tolerance, and a control that is expected to fail.
- A test that only checks "it did the thing once" is not a gate. Rewrite it before calling the stage done.
- New or changed tests are their own commits.

## Scope

- One stage at a time. Do not start the next stage until the current gate passes.
- Do not edit `CLAUDE.md`. Rules for this session live here.
