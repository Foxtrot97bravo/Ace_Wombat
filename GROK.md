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

## Work waiting on Grok or Kish

Claude sessions don't do this work: a safety check stops them on weapon aiming, missile guidance and seekers, however it's worded. Claude uses what's built here as it is, and only measures it from outside. It waits here until Grok or Kish takes it. Claude adds to this list as it finds more, and whoever finishes an item deletes it.

Missiles (Grok):
- Stage 8, guidance and seekers. The Build plan shows it Not started.
- Stage 9, heat, radar and warnings. Kish merged a Stage 9 branch into sim-core (#2); the Build plan still shows it Not started, so its gate still needs running and its results writing.
- Missile data, seeker and flight tests, and fuses.
- Stage 12's vapor test waits for the heat seekers, so Stage 12 stays Building until then.
- Grok's special weapons plan.
- Front Line surface-to-air missile sites (piece 9, Bases and the win): firing Kish's missiles from a site, and deciding when a site has a lock and fires. The sites themselves, their crews' sights and the radar are Claude's and are built (data/ground/sites.json, sim/pilots/defenses.gd).
- Front Line ship missiles: the Build plan says ships fire Kish's Stage 7 and Stage 8 missiles too.
- Infantry's shoulder-fired anti-air missile (Front Line piece 12, infantry): every few waves one squad carries one (True Star, Kish, December 2026). Claude builds the squad that carries it; firing it, the lock and when to fire are missile work.
- Missile craters (Front Line piece 10, the mess): bombs, rockets and shells that burst on the ground leave craters (sim/world/craters.gd, crater_m in their blasts), but missiles don't. A missile that should dig one needs a crater_m in data/missiles/blasts.json and its ground bursts handed to craters.leave. Burning wrecks' smoke already cuts what a seeker sees, through the world's sight_through.

The gunner, sim/pilots/gunner.gd (Kish):
- Its aim and lead. Claude never edits this file.
- Its cost. With an enemy jet in sight, about 1 call in 30 takes over 1 ms (7 ms on average, up to 38 ms). That's the main thing still over the 8.3 ms tick budget with 16 jets.
- It now lays every gun in Front Line: tanks, anti-air vehicles, the destroyers' main guns, the patrol boats' and the carrier's guns, and the land side's anti-air sites and coastal guns. At 2 to 5 km, a destroyer's shells burst 40 to 80 m from their target at the median and 1 to 4 m at the nearest, measured from outside.
- Infantry weapons (Front Line piece 12, infantry): rifles, machine guns and three anti-tank weapons a wave, one MAAWS-style recoilless rifle and the rest M72-style one-shot launchers. Claude gives each squad its weapons as guns the gunner can lay, the way vehicles carry theirs; if the gunner needs changes to aim them, those are Kish's.

## Waiting on other Claude sessions

- Alert fighters taking off and flying: AI pilot work, for the Stage 15 session. Claude's part is built: the radar calls the scramble (sim/pilots/defenses.gd, scramble_called).
- The jets' flight in C++: waits until the flight model is locked in (Kish, 21 December). Another session is reworking the flight model now.
