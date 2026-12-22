# Flight feel plan: progress

Kish and Claude agreed on this on 21 December 2026, and Kish asked Claude to
work through it overnight with hourly check-ins. Any session picking this up:
read this file and `git log -5` first, then carry on with the next unchecked
item.

## What was agreed (Kish's approved summary)

Ace Wombat should fly the way Gran Turismo 7 drives, with Ace Combat as the
Forza: the jet never fights you, and flying it well is a real skill. A beginner
can pick it up and have fun right away. A good pilot gets more out of the same
jet by holding on to speed through a fight, turning at the jet's best speed,
riding the edge of a hard turn without going over, and trading speed for height
to cash back in later. Every real thing a jet does stays in the game, but only
if a player can feel it and use it, because the jet answers the moment you ask
and lets you feel what it's doing. A detail that just slows everyone down and
gives a good pilot nothing comes out. Speeds go up by one number using Kish's
ratio, so turns, rolls and the rest keep their timing while the jets go much
faster, because a jet in open sky has nothing near it to make real speeds feel
fast. Picking up speed gets quicker on top of that. The depth also comes from
everything happening around you: the missiles, the AI pilots working together,
the war on the ground, the clouds and the terrain. We tune it by feel instead of
by real jets: Kish flies a few key moments (hitting afterburner, a hard break
turn, letting go of the stick, a dive and pull-out) and says what's off, and
Claude tunes until it's right, so the numbers come out of the feel.

## The plan

1. **Write it down.** The summary above, without the comparisons, into the
   True Star, and a new stage for it in the Build plan. Both as suggestions
   for Kish to accept. Nothing in the game changes before that.
2. **Make each part adjustable.** Each part becomes its own number in data,
   starting at today's value, so nothing else in the game moves and the
   other sessions keep working (every test stays as it is).
3. **First test build.** The test range set to Claude's best arcade guess;
   Claude flies the four moments, films them and checks them before Kish sees
   anything. AI fights in that build stay rough until step 5.
4. **Tune it with Kish** (needs him): he flies, says what's off; repeat.
5. **Lock it in** (needs his sign-off): the signed-off numbers replace the old
   ones in the True Star's numbers table, the gate tests move to them (each
   still with a control), the AI pilots and the gun get retuned, the whole
   suite runs once, and Kish gets one note for the missiles (the number to
   scale their speed and range by, for him or Grok).

## Rules for this work

- Never touch missile, seeker, heat, fuse, blast, bomb or rocket code or data,
  or the logic of Kish's tests.
- Defaults stay at today's values until Kish signs off: with every new number
  at its default the sim must be bit-identical, so every test still passes.
- One concern per commit, push often, rebase on sim-core first.

## Status

- [x] Step 1: True Star suggestions (21 Dec, rev 84): the agreed idea as three
      Flying paragraphs before "The promise" (sg_o0wru32upj); Flight bullet 1
      reworded in two (sg_tzpvcpkj54, sg_ve533szc02); "Engines answer quickly"
      (sg_5xjtt7b4fl); a note under The numbers / Flight that those numbers are
      being set again by feel (sg_v903hefy5m). All wait for Kish to accept.
- [x] Step 1: Build plan "Flight feel" stage before Gate 1 (sg_daerex0cd6),
      waiting for Kish to accept.
- [x] Step 2: the adjustable numbers (jet.gd apply_feel; world.flight_feel;
      identity probe proves today's flight is bit-identical at the defaults):
      speed_ratio, thrust_scale (fades out Mach 0.8 to 1), alpha_scale,
      lift_scale, let_go_hold, spool_scale, height_scale. The AI's lift
      estimate and the buffet read the wing's angle.
- [x] Test build feel in data/feel/test_build.json (2, 2.5, 3, 1, 1, 0.35,
      0.5); the test range flies it by default, 0 switches to today's.
      Measured: 1,440 to 2,000 km/h in 4.7 s at sea level, top 2,448 km/h;
      pull and let-go: 9 G in under 1 s, nose 8 deg above the path, and
      hands off it holds the path (nose stays within 4 deg), no bounce.
- [x] Step 3: the four moments flown on the keyboard in the test range with
      wip/feel_moments_probe.gd, today's and the test build's, and put side
      by side in one video (/home/claude/ace_wombat_four_moments.mp4 in
      Claude's workspace; rebuild with the probe and ffmpeg if it's gone).
      Fixed on the way: the feel's extra thrust pitched the jet down with
      stores on (fly-by-wire now trims it: e785857). Checked: a runway
      takeoff works (686 km/h after 526 m); Stage 14 passes with the buffet
      on wing_alpha. Known: AI fights are rough under the speed ratio (a
      Rookie flew straight into a hands-off player head-on), as planned
      until the lock-in retune.
- [x] Step 3 check, two fly-by-wire fixes (both apply to today's flight too):
      the G trim became an elevator trim (88697e2): after a hands-off dive
      with stores on, full stick pulled 9.3 G today and 9.4 to 9.5 G in the
      test build, because a trim learned as a fraction of the G asked grew
      with the G; now 8.9 to 9.06 G (wip/feel_dive_trim_probe.gd,
      wip/feel_pull_probe.gd). And the fly-by-wire's sideslip under the speed
      ratio (deaedf4): full pedal flew 3.1 deg in the test build where today
      flies 4.8 deg; now the same (wip/feel_pedal_probe.gd).
      New identity hashes at the defaults, after the trim change (Hardcore
      unchanged): light_fighter assists true cb4ddcbe, false d93b176a;
      heavy_interceptor assists true 87bc7b90, false ca24da80; airfield
      takeoff fd6e0a23.
      Short runs on the trim change: Stage 3 all passed; Stage 5's three sim
      tests passed (its visual test needs Xvfb, rerun); Stages 2, 4, 6 next.
- [x] Re-filmed after the trim fix (the old video showed 9.5 G in the dive):
      all eight runs of wip/feel_moments_probe.gd (DISPLAY=:99, --fixed-fps
      60), then bash wip/feel_moments_video.sh (33.5 s). Test build against
      today's: afterburner 1,469 to 2,166 km/h in 8.5 s, 2,000 at 5.9 s
      (today 723 to 830); break turn 95% of 9 G after 1.0 s of pull, 95 deg
      in the 4 s pull, 1,522 to 1,303 km/h (today 7.0 G, 93 deg, 729 to 596);
      let go from 7.2 G: under 1.2 G in 0.9 s, nose 8.5 deg over the path
      at release (today 25 deg), settling to 1 deg, no bounce; dive pull-out
      9.08 G at most (today 8.61, alpha-limited).
- [x] Stage 15 rerun on the trim fix (the AI flies through the fly-by-wire):
      all 7 passed. Stage 5 rerun with a screen: all passed, its visual
      test and the test range's weapon keys included.
- [x] Morning note sent to Kish (22 Dec, about 04:30 UTC) with the video.

Steps 1 to 3 are done. Nothing more happens before Kish flies the test
build: an hourly check-in that finds this has nothing to do and sends
nothing. Step 4 starts when he says what's off.

## Open for Kish (do not decide these for him)

- How much faster: the one speed number (about 2 puts the light fighter near
  2,450 km/h).
- Takeoff and landing once speeds go up (twice the landing speed and runway).
- The gun gets harder at the longer fight distances: accept it, or tighten
  the bullet spread.

## Speed feel plan (22 Dec, after Kish flew the test build) - proposed

Kish's verdict: the air lines are way too much, the air sound is too much,
and the real problem is the ground goes by far too slowly, even low in the
canyon and on the deck. Ace Combat 7 and 8 both feel faster at the same
speed. (Height alone is not the answer: he flew low.)

Research: speed of self-motion is judged from how fast the scene flows
(speed over height) and from how many edges pass per second, the second
counting for more (Larish & Flach 1990). Kono (AC director): speed is felt
against something - a jet you chase, the ground, buildings, cloud edges -
and the team leads players there; AC8 built its cloud tech because speed
can't be felt in empty sky; AC8 is real scale (older games faked it 10x)
and locks 60 fps. Our test range: open sky, plain ground, few clouds at
fight height, so almost nothing goes past.

Plan (Kish said go on 22 Dec, about 14:50 UTC: his laptop runs the
prototype at 60 frames a second and 100% sim speed, so step 6 needs nothing):
1. Ground full of things to pass: detail from metres to hundreds of
   metres, and things standing on it (trees, rocks, houses, roads, the
   trucks). Test versions in code; real art later (art director, modeller).
2. Clouds at fight height: layers and loose puffs to skim and punch
   through; a punch-through whoosh and grey flash.
3. Camera that reacts to speed: lens widens as speed builds, afterburner
   push and shake. Motion blur waits on Kish's laptop frame rate.
4. Test range start and AI fights placed where the things are (canyon,
   cloud edges, the ground war).
5. Cut the stand-ins: air specks way down or out; the air sound follows
   what the jet feels, not the doubled speed number.
6. Kish's laptop frame rate (top-right readout) - under 60 is its own fix.
7. Kish flies it: four moments plus a canyon run and a cloud punch. Speed
   number stays 2 unless it still feels slow after this.

### Speed feel status (22 Dec)

- [x] Step 5, the stand-ins: air specks off (737d34f, `show_air_specks`);
      the wind's hiss follows the speed the jet feels (37a5906): test build
      at 2,000 km/h 2.6 dB quieter and less hissy than this morning, still
      about 3 dB over today's flight at 830 km/h (the jet pushes more air).
- [x] Step 1, the ground: the ground shader draws fields with hedges and
      crop rows, copses, scrub, rock, beach and waves; the 100 m and 1 km
      grids are gone (9db0bf6). Woods, hedge trees, rocks and farm buildings
      in 1 km chunks built off the main thread from the same noise
      (game/test_range/ground_clutter.gd, d7c2ce8); scenery only, nothing
      collides with them yet. Cliffs and the towers streaked (noise laid
      from above runs down a vertical face): the noise is laid from the
      side a slope faces too now (31d0d84); flat ground looks the same.
      Not done: roads, moving trucks.
- [x] Step 2, clouds: the cloud puff weather kind (d9f4b5a, ff0de76), 46
      puffs in data/weather/test_range_cloud_field.json (e5e2b00, made by
      wip/make_cloud_field.py; test_range_weather.json untouched, tests load
      it), drawn as heaps (94d13b8) where the sim has them, a grey flash
      going in (23e545a), a cloud event in the feedback (08f49bf) and a rush
      of air in the sound (bd1e420); far puffs skipped in the wind field,
      same answers (0eabb0a, wip/cloud_puff_probe.gd). Not done: cloud
      layers.
- [x] Step 3, camera (805e9bb): lens 55 to 69 deg from 700 to 2,400 km/h,
      afterburner kick (5 m back, 4 deg wider, a shake), a faint tremble
      near top speed. Not done: motion blur.
- [x] Step 4, starts (677172a): Air start 450 m over the farmland at
      (2000, 450, 5000) heading north; AI fights at FIGHT_AT
      (3000, 1300, 3000) among the low puffs. wip/fight_start_probe.gd, both
      sides AI-flown, two fights per level: none ended in the ground, lowest
      853 m over it.
- [x] Checks: identity probe unchanged (all five hashes above). Stage 12: 4
      of 5; "Heat-seeker range inside storm cloud" fails (the storm doesn't
      cut the lock range), and fails the same at 1acf439 before any of this:
      missile side, Kish's, left alone. Stage 14 all passed. Visual tests
      both passed (Display readable at the deepest vignette; Test range
      weapon keys). The weapon keys test's control world (no trucks) trips
      the assert in sim_world.gd restore ("The snapshot holds squads this
      world never had", from ec8112e, another session's) and prints a
      SCRIPT ERROR, at 1acf439 too; the test still passes.
- [x] Before and after: wip/speed_film_probe.gd films each moment with its
      sound at the same spot in this morning's build (a copy of the project
      at 1acf439) and the new one; wip/speed_film_video.sh joins them, each
      moment twice (this morning's sound, then the new build's):
      /home/claude/ace_wombat_speed_before_after.mp4.
- [ ] Step 7: Kish flies it. If his frame rate drops with the trees, the
      lever is REACH in ground_clutter.gd (how far out each kind is drawn).
