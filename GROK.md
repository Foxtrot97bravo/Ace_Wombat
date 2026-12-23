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
- Infantry's shoulder-fired anti-air missile (Front Line piece 12, infantry): every few waves one squad carries one (True Star, Kish, December 2026). The carrying is built: every third wave from a base (columns.json's anti_air_missile, a draft), its rifle squad's `anti_air_missile` names "shoulder_anti_air" (sim/bodies/squad.gd). The missile itself (no such missile is in data/missiles yet), firing it from the squad, the lock and when to fire are missile work.
- Missile blasts and men (Front Line piece 12): squads lose men to every bomb, rocket and shell burst (sim/sim_world.gd's `_squad_casualties`, with each blast's men_m), but the world's missile `_blast` doesn't call it, so a missile kills no men. A missile that should needs a men_m in data/missiles/blasts.json and its burst handed to `_squad_casualties`.
- Missile craters (Front Line piece 10, the mess): bombs, rockets and shells that burst on the ground leave craters (sim/world/craters.gd, crater_m in their blasts), but missiles don't. A missile that should dig one needs a crater_m in data/missiles/blasts.json and its ground bursts handed to craters.leave. Burning wrecks' smoke already cuts what a seeker sees, through the world's sight_through.
- Smoke screens (Front Line piece 13): a vehicle's smoke grenades put up low screens (sim/air/smoke.gd's throw_screen, data/ground/smoke_screens.json) that hide it from crews on the ground for about a minute but not from a jet looking down over them. They are columns of the same smoke as burning wrecks', so a seeker that looks through the world's sight_through already sees them; whether a screen should also blind a missile's seeker is Grok's call.

The gunner, sim/pilots/gunner.gd (Kish):
- Its aim and lead. Claude never edits this file.
- Its cost. With an enemy jet in sight, about 1 call in 30 takes over 1 ms (7 ms on average, up to 38 ms). That's the main thing still over the 8.3 ms tick budget with 16 jets.
- It now lays every gun in Front Line: tanks, anti-air vehicles, the destroyers' main guns, the patrol boats' and the carrier's guns, and the land side's anti-air sites and coastal guns. At 2 to 5 km, a destroyer's shells burst 40 to 80 m from their target at the median and 1 to 4 m at the nearest, measured from outside.
- Infantry weapons (Front Line piece 12, infantry): rifles, machine guns and three anti-tank weapons a wave, one MAAWS-style recoilless rifle and the rest M72-style one-shot launchers. The anti-tank weapons are built, and the gunner lays them as it is (data/ground/gunnery.json's recoilless_squad and launcher_squad, firing shells.json's recoilless_round and launcher_rocket): measured from outside (tests/front_line_infantry_test.gd), one hit wrecks a truck, scout car or anti-air vehicle 300 m off, two a tank side-on, and a tank's front turns them.
- Waiting on the gunner: the infantry's rifles and machine guns. The gunner lays shell guns only at vehicles and round guns only at jets; laying rounds at men and at vehicles would need it to hunt both. Until then squads fire no rounds, and infantry die only to bursts.
- Waiting on the gunner: crews who bail out (Front Line piece 13). A crew that gets out of a worn-down vehicle is a squad of the "crew" kind (data/ground/squads.json, like a rifle squad with 4 men) and joins its wave on foot (sim/pilots/base_command.gd's take_crews); the True Star has it fight on foot like the infantry, so its rifles wait on the same thing as the infantry's. Until then crews fire nothing.
- Waiting on the gunner: tanks firing at infantry. A shell gun's gunner hunts only contacts of kind "vehicle"; squads its crew sees are contacts of kind "squad" (sim/pilots/sight.gd). A tank's high-explosive shell bursting on a squad would kill the men its men_m reaches (shells.json), as it does now when one bursts near them.
- Its cost with slow rounds: aiming a recoilless rifle or one-shot launcher at a tank kilometres off, beyond the weapon's reach, a squad's gunner took about 175 microseconds a tick, against about 22 for a tank's. The column now lets a squad's gunner aim only once its men have an enemy vehicle within the weapon's reach (sim/pilots/column.gd's `_target_in_reach`).

## Waiting on other Claude sessions

- Alert fighters taking off and flying: AI pilot work, for the Stage 15 session. Claude's part is built: the radar calls the scramble (sim/pilots/defenses.gd, scramble_called).
- The jets' flight in C++: waits until the flight model is locked in (Kish, 21 December). Another session is reworking the flight model now.
