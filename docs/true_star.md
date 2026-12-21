Ace Wombat — True Star
Dec 18, 2026 · @Nicklaus Spencer 
Ace Wombat is a multiplayer fighter jet game flown by critter pilots. Its heart is the sim core: how the air works, how jets fly, how missiles fly and track, and what a hit does. Every missile comes from a small magazine, so a direct hit feels devastating and a razor-thin dodge feels fair.
This tab holds only what the game is. Where Ace Wombat comes from, and why it leaves Ace Combat behind, lives in North Star.
The feel
Ace Wombat is heavy and deep, and still a game.
• Heavy. Every jet, missile and round plays by the same rules. Energy, position and geometry decide fights, and every mistake costs something real.
• Deep. Builds, seekers, countermeasures, damage and modes reward knowledge and skill.
• Still a game. It stays fast, accessible and controller-friendly. Fly-by-wire assists are on by default, total ammo is infinite, and nothing ever takes the controller away.
The promise: within five seconds of flying, players feel the jet fighting the air. Every launch counts, a direct hit feels devastating, and a razor-thin dodge feels completely fair.
Pillars
Four pillars carry Ace Wombat. Every feature strengthens at least one of them, and a feature that strengthens none gets cut.
[widget]
Pillar	The rule	What it rules out
Meaningful missiles	A magazine of 2, 4, 6 or 8 base missiles per chassis, plus 1 or 2 special-weapon slots; total ammo is infinite. Emptying the magazine opens a real reload window, so the gun matters. Each airframe has its own base missile, always weaker than its special weapons.	Missile racks with no reload window, and parts that only pad maximum ammo
Sidegrade parts	Every swap is a build choice: the gun, airframe, wing and engine packages set how you fight. Pylons, wings, weapon bays and avionics set which of 7 or more special weapons you carry, one heavy or two light. Four players in one airframe can fill four roles.	A linear grind from weak stock parts to the best parts
A custom flight solver	A dedicated aerodynamic solver: the flight path decoupled from the nose, air density by altitude, engine spool time, and weight and drag from ordnance. Controls stay crisp and accessible.	Camera-on-rails flight, instant throttle response, and generic engine rigidbody physics
High-G risk without stamina timeouts	A hidden G-force meter drives a creeping vignette with heavy breathing and suit-strain sound. Hold the pull and you fly by feel and instruments; ease off and your vision clears at once.	Forced blackouts, stamina bars, and anything that takes the controller away
Pilots and setting
• Pilots are anthropomorphic critters: wombats, rats, capybaras, crocodiles, chameleons, sloths, honeybees and more.
• Every pilot stands 5 ft 5 in to 6 ft tall, sized to fit a real cockpit.
• The tone is tongue-in-cheek; the dogfighting is serious.
• There is no campaign. All the work goes into flying, building and dogfighting, in multiplayer and skirmish.
How it works
Every system below is part of the sim core or sits directly on it. The targets each one is built to are in The numbers, below.
The air
• A standard atmosphere: thick air low gives more drag and snappier turns, and thin air high trades turn authority for speed.
• Wind, turbulence and storm cells are forces in the flight solver. Storms buffet the airframe, and their water vapor shortens heat-seeker range.
• Weather makes low-visibility ambush corridors, with no artificial timers.
• Terrain is solid: everything collides with it, and it blocks radar and line of sight.
Flight
• The flight path is decoupled from the nose. The jet drifts and fights the air, building real angle of attack, momentum and energy bleed.
• Lift and drag follow airspeed and angle-of-attack curves for each airframe.
• Energy matters: diving builds speed to cash in later, climbing costs it, and sloppy high-G turns bleed it.
• Engines take time to spool up and down.
• Ordnance has weight and drag on its own pylon. Lopsided loads pull the jet, and firing lightens it.
• Roll and yaw carry inertia: a released roll carries on a little, and slow-speed nose pointing takes coordinated rudder and roll.
• Wings really stall, and a jet pushed too far departs from controlled flight. Pilots fly it back.
• Airframes differ in shape, not in multipliers: a heavy interceptor and a light fighter fly on different curves.
• Takeoffs, landings and carrier traps run on the same physics: gear, brakes, crosswind and the arresting wire.
Controls and Hardcore
• Fly-by-wire assists are on by default. The stick asks for G and roll rate, with an angle-of-attack limiter, auto-trim, coordinated turns and stall protection.
• Assists never add energy or performance. They only fly the same physics for the pilot.
• Hardcore lobbies switch the assists off. The angle-of-attack limit becomes the pilot’s job, so cobras and tighter breaks are possible, and so is departing the jet.
• Gamepad comes first. The keyboard and mouse scheme is an open decision.
Pilot G
• A hidden G meter builds with sustained G and drains when the pilot eases off.
• It drives a creeping vignette with heavy breathing and suit-strain sound. Hold the pull and the pilot flies by feel, instruments and instinct.
• Easing off clears vision at once. There is no blackout timeout and no stamina bar, and the pilot never loses control.
Missiles
• Missiles are game rules built from real behaviours: each one comes from a few design numbers, tuned by feel so it acts the way players expect a missile to, never from how real weapons are engineered.
• A missile drops off the rail unguided for 0.2–0.5 s, carrying the jet’s velocity plus an ejection kick. Then its motor lights.
• It boosts for 2–5 s with a bright plume and smoke trail, then coasts without smoke.
• Coasting, it loses speed: faster in the thick air down low, and on every climb and hard turn, but gains some back in a dive.
• Launch speed and height set the range. Fast and high is deadly; slow and low burns the motor just getting up to speed.
• A minimum arming distance leaves knife-fight range to the gun.
• A missile ends by hitting, fusing, crashing or running out of energy, never on a timer.
Guidance and seekers
• Missiles lead their target: they steer for where it’s going, not where it is, so they cut it off instead of chasing its tail.
• Each missile has a turn limit that shrinks as it slows. An overshooting missile can’t come back.
• Seeker cones run from 30° to 60°. Once the target leaves the cone, the lock is gone for good.
• Missiles don’t avoid terrain: drag one into a canyon wall and it hits the rock.
Heat, radar and warnings
• A heat-seeker goes for whatever has the highest heat value in its cone: enemy jets, friendly jets, flares, burning jets and the sun.
• A jet’s heat value rises with throttle and afterburner. Flares only work when they burn hotter than the tailpipe, so pilots chop the throttle or break line of sight.
• A radar lock holds unless the target notches with terrain behind it, turning side-on to the missile. Chaff and hard turns also work.
• Radar contacts need line of sight and come from the fitted radar and avionics. Terrain hides jets for ambushes, and contact returns by sight or from high ground.
• Radar locks and launches warn at once. Heat-seekers stay silent unless the pilot spots the plume or carries a missile approach warning part.
Guns
• Rounds carry the jet’s velocity, drop with gravity and slow with drag.
• Each gun has its own ballistics: a high-rate 20 mm Vulcan, a heavy 30 mm autocannon, twin-linked guns or a slow sniper cannon.
• A gyro gunsight predicts the lead accurately from the real closing velocity.
• The gun carries the jet through every missile reload window.
Collision, fuses and damage
• Swept collision runs every tick: each missile, round and jet checks the whole path it moved since the last tick. It checks against terrain and tight hitboxes, a fuselage capsule plus wing boxes.
• A missile explodes when it passes close enough to a jet, and never once it’s flown past. A direct hit is catastrophic, 1–3 m is heavy shrapnel, and the outer edge is a glancing rattle.
• Outside the fuse is a clean miss.
• Damage is readable. A wing hit costs a little roll rate and trails fuel or smoke, and an engine hit shaves peak afterburner thrust. A dead-center hit kills.
• Visuals and collision run off the same tick data, so what you see is what hit you.
Bombs and ground targets
• Bombs and rockets have a directional blast with shrapnel falloff. A heavy bomb landing among three trucks wrecks them by distance and shockwave.
• Cover and structures are destructible where they fit.
• Ground and sea targets include radar, surface-to-air missile sites, anti-air guns, runways, tank columns, convoys and ships.
Sound and feedback
• Sound comes from the physics: Mach cones, a supersonic snap when a missile just misses, and clangs and shrapnel rattles on outer-edge hits. Wind roar shifts with angle of attack and airspeed.
• The smoke trail cuts out when a missile’s motor burns out, which makes a coasting missile hard to spot.
• Cockpit sound follows the G meter.
Builds
Sidegrade parts
• Every swap is a build choice, even when it bends realism, like thrust-vectoring nozzles on a heavy interceptor.
• The gun sets how you spend each reload window.
• Airframe, wing and engine packages tune speed, acceleration and post-stall agility, from boom-and-zoom to close-in brawler.
• Pylons, wings, weapon bays and avionics set which special weapons a jet can carry from a pool of 7 or more: one heavy or two light.
• Avionics parts include the radar and the missile approach warning system.
• Four players in the same airframe can fill four roles: brawler, interceptor, missile-bay specialist and gun duelist.
Airframes and matchmaking
• Every airframe is an original design. Each has its own curves, its own base missile and a clear tier, such as Tiers 1–5, that shows its rough speed, era and feel.
• The design notes recommend matching on a narrow bracket or an exact cost cap: base airframe plus fitted parts. Sidegrades shift that battle cost slightly, with no stock grind.
• Matchmaking also groups players of similar skill.
• The matchmaking model is still an open decision.
The match
[widget]
Missiles and guns trade off inside every fight, and rearming happens in the world, never in a cutscene. The killcam and telemetry card feed the next build.
• Front Line. The war pilots fly in, between two bases, until one falls. The Front Line section below sets it out.
• Strike. Eight pilots share one sky in two teams of four, against one defended enemy area whose targets are all shared. Players pick their own teams, and an empty seat gets an AI pilot instead of a stranger. The other team can be shot down, since every round plays by the same rules, but that scores nothing: it sends them home to fly back in. Points come from the targets, split by the damage each team did.
• Rival Squadron. Four named AI Aces, each flying one of the four roles, with their own livery and radio chatter. Their edge is skill and teamwork, never tools. In Front Line they launch when you hit something they care about, such as their carrier or their radar.
• Scoring. Points belong to the team, never to one pilot. Nothing pays for a streak and no pilot is worth more than another. In Front Line a death costs its side a few tickets, far less than what its ground forces lose while its pilots are out of the fight. Leave a fight quickly and for a reason; running for its own sake is never rewarded.
• Capture the Sky. Teams hold altitude bands, or protect or hunt a live airborne warning and control plane or tanker that flies the map.
• 1v1 and 2v2 duels. Symmetrical arenas with optional terrain and canyons and no third party: basic fighter maneuvers, gunnery and energy management.
• Hardcore lobbies. Any mode with the fly-by-wire assists off.
• Custom lobbies. Private rules: banned special weapons, tuned magazine reloads, locked maps and 1v1 brackets.
• Rearming in the world. Dive down to a carrier deck or forward airstrip, or fly alongside a tanker, for a few seconds. It swaps your loadout, patches damage and resets your magazine.
• Killcam. A 3-second missile chase or gun pass that shows the intercept curve, the proximity distance or the terrain dodge.
• Telemetry card. After each match: shots fired against hits, average engagement speed, maximum G pulled and closest near-miss distance. It also credits the screens you ran: the chasers you drove off a teammate.
• Netcode. The server owns every hit and validates it with rewind on one shared tick, so a dodge on your screen is a dodge.
• Squadrons. Tags, liveries and nose art.
Front Line
Front Line is the war pilots fly in, not just a mode. Pilots fly it like real pilots in a real war. Their work has a massive effect: they watch the troops they protect advance, and they fight enemy players and AI pilots for the sky, eight pilots a side. Real armies and navies fight between two bases, and the war ends only when a base falls.
The map
• On a carrier-against-airbase map, the land side starts out holding most of the map, 80 to 90 percent of it.
• The carrier side starts at sea. It has to land its troops, break the ground and push through.
• The carrier moves with its group, but always stays close enough that a jet won’t notice.
• Front Line has maps of its own, built for the war. The test range stays a test range.
• Each map sets its two sides and what they send, all made-up forces and never real countries: the 725th Strike Carrier Group on one map, a made-up country’s air force on another.
The armies
• Each base sends out its troops in waves, battalion after battalion, and each team upgrades its troops as the war goes.
• Troops travel natural routes, such as the canyon road and the coast.
• A land wave moves like a real column: scouts out front, tanks with their anti-air vehicle in the main body, and the convoy behind.
• Scouts find the enemy first. Kill them and the tanks have to slow down and feel their way.
• Close to contact, tanks move in pairs: one covers while the other moves up.
• The anti-air vehicle stays with its tanks, so a pilot who wants the tanks has to deal with it first.
• When two waves collide, the side whose scouts saw the other first gets set up first.
• The armies fight each other on the same rules as the jets. Their gunners see only through their own sights, so nothing aims through a ridge.
• Things reach each other and finish. A winning wave drives into the gap if the enemy broke, or digs in on the ground it took if it’s spent, ready for the counterattack.
• Each side has defenses where it holds ground: surface-to-air missile sites, anti-air guns, coastal guns and radar.
• Every push wears itself out deep in enemy ground, where the other side’s fresh battalion hits it. That’s why the front swings back and forth on its own.
• The mess stays: wrecks burn where they die and block the road, their smoke blocks sight for everyone, and bomb craters slow whatever comes next.
• Convoys and supply ships are worth cutting: reinforcements that never arrive never fight.
Breaking
• Troops break on hope, not on losses. Hope comes from what a crew can see and hear.
• Hope drops when a crew sees more enemies than friends, when fire keeps landing that it can’t answer, when the tank beside it goes up or losses come fast, and when the enemy keeps coming whatever it throws back.
• Hope rises when a crew sees its own jets hitting the enemy in front of it, or when friends arrive.
• A unit can break with only 10 percent losses. The break is when the dying starts: crews leave their fighting positions and run, and most of a broken unit’s losses come after it breaks.
• Any unit that has lost 30 to 40 percent breaks, whatever its hope.
• A beaten wave pulls back toward its own ground, leaving its wrecks behind.
The navy
• Ships are as strong as ships really are. Their guns:
    ◦ pound the beach defenses while the landing craft run in, then lift their fire inland ahead of the troops;
    ◦ close right in to the shore to hit positions holding the troops down;
    ◦ break counterattacks near the coast, tanks included;
    ◦ hit targets behind the beach and along the coast road;
    ◦ duel enemy ships and coastal guns.
• Troops can show the ships a target by firing on it.
• The carrier side lands its troops on a beach. Its landing craft are its most exposed moment: covering them is its pilots’ big job, and hunting them is the other side’s.
• The beach is defended ground. Hitting its coastal guns and anti-air before the boats arrive is work for the attack pilots.
• In the carrier group, the carrier and its jets do the attacking and the escorts mostly defend. They sail in an outer and an inner ring, with a picket destroyer out ahead and jets on patrol overhead. Kill the picket and they see the next raid later.
• Supply ships sail escorted. The sea wave, a destroyer with patrol boats, guards them along the coast, so cutting them means fighting the escort first.
The air
• Ground-pounders have three jobs. Close air support saves the fight happening now, interdiction stops the battalion coming next, and suppressing air defenses opens a hole for a strike package.
• Ruling the sky decides whose troops keep their nerve: troops under their own jets hold, and troops under enemy jets break.
• Ground troops call pilots on the radio the way wingmen do: for help when they take fire, and to call it out when the enemy breaks.
• An airbase keeps a pair of fighters on alert that scramble when its radar sees a raid. Kill the radar first and they launch late.
• Interceptors, ground-pounders and brawlers all get real jobs.
Bases and the win
• Each base is the core: the airbase has its own anti-air close around it, and the carrier has its escorts.
• A base can be hit at any time, but its air defenses have to come down first, and that takes time. Going in alone is suicide; a strike package with a real screen can get a bomber through for big damage.
• Finishing a base is earned, normally with the front at its gates.
• A cratered runway or a hit deck can’t launch or rearm.
• A match ends only when a base falls. Nothing ends on a clock, and kills alone pay nothing.
• A side can snowball, but only through its pilots’ skill and how they develop the battlefield, never through levels, gold or bought parts.
Tickets
• Each side has one pile of tickets. A wave costs its vehicles when it leaves its base, and a pilot’s respawn costs a few.
• Repairing and rearming cost nothing. A pilot who doesn’t die can limp back to base, repair, rearm their chaff and flares, and get back out.
• A side out of tickets sends no more waves and its pilots can’t respawn. Then it’s that side and its defenses against the other team, and the match still ends only when a base falls.
• The carrier side has fewer tickets than the airbase, but stronger defenses.
AI pilots
AI pilots ship at launch, as enemies and as wingmen. They are smart and they never cheat: anything an AI pilot does, a player could do with the same jet and the same information.
They are built from goals, tactics and a library of real fighter maneuvers, flown through honest limits. No machine learning is needed.
The fair-play rules
• Same jet. AI pilots fly the same airframes, parts and physics through the same stick, throttle, rudder and buttons a player uses.
• Same senses. An AI pilot knows only what its jet and its eyes give it: radar contacts in line of sight, warnings its avionics can detect, what it can see from the cockpit, and what its wingmen call on the radio. The code gives it no other window onto the world.
• Same memory. When it loses sight of you, it remembers where you were and where you were heading, and it can be wrong. It has to search; it never just knows.
• Same reflexes. It reacts after a human reaction time and moves the stick with human smoothness, never with instant, perfect corrections.
• Same aim. It shoots through the same gunsight with human aiming error, and it fires missiles only with a real lock inside a real envelope.
• Same body. The G meter applies to AI pilots too: a hard pull narrows what they can see and slows what they notice.
• Same rules. Same magazines, reload windows, flares, chaff and rearm points.
• Difficulty is skill, never stats. Harder AI pilots react faster, aim better, know more tactics and work better as a team. No difficulty adds speed, turn rate, toughness, ammo or damage.
• Same rules on the ground and at sea. Tank, ship and anti-air gunners see only through their own sights and aim with human limits, like AI pilots.
• Proof anyone can check. Any fight can be replayed from an AI pilot’s cockpit, showing its own stick, throttle and buttons, and the telemetry card counts its flares against yours.
How an AI pilot thinks
Layer	What it does
Senses	Builds a picture from radar, eyes, warnings and wingman calls, limited by line of sight, range, field of view, sun glare, cloud and G.
Memory	Keeps a belief about every contact: where it was last seen, where it’s probably going, and how sure the pilot is. Beliefs fade, and they can be wrong.
Read of the fight	Works out who is offensive, defensive or neutral, each jet’s energy, each weapon’s envelope and every threat.
Decision	Scores its goals by its personality and the fight: attack, defend, rebuild energy, cover a wingman, play the objective or head home to rearm. Then it picks a tactic.
Maneuvers	Flies real fighter maneuvers: lead, pure and lag pursuit, high and low yo-yos, scissors, break turns, extensions, notching and cranking.
Hands	Turns each maneuver into stick, throttle and rudder through the player’s controls, with human reaction time and smoothing.
What makes them smart
• They fight as a team. A pair splits to bracket you from both sides, so you can’t notch both radars or face both noses. One keeps you busy while the other takes the shot.
• They make you react. An AI pilot fires a missile at the edge of its range to force you to turn and bleed energy, so its wingman gets the good shot.
• They flush you out. Hide in a canyon and they climb for a look-down radar picture, or send a heat-seeker to make you flare and give yourself away.
• They treat energy like a shield. Low on energy, an AI pilot extends, climbs, rebuilds and comes back. A badly damaged jet heads for a rearm point.
• They have personalities. A temperament shapes each pilot’s choices, never its stats: the turn-fighter who wants a knife fight, the patient boom-and-zoom hunter, the missile sniper and the loyal wingman.
• They tell you what they’re doing. Pilots call their moves on the radio, like “Breaking left!” or “Bracket, go!”, so a smart move reads as smart instead of unfair. You hear enemy pilots within visual range.
• They make smart mistakes, never dumb ones. They can misjudge your energy, lose track of you, overshoot or commit too hard, and a good pilot punishes it. They never fly into the ground for no reason or ignore an obvious threat.
• They have morale. If the flight lead goes down, wingmen regroup, bug out or go reckless, by temperament. Outnumbered, they call for help or disengage.
• They have their own jobs. AI flights escort bombers, patrol over airfields, guard tankers and hunt the airborne warning plane. They react to the whole battle, not only to you.
Skill levels
	Rookie	Veteran	Ace
Reaction time	Slow	Quick	As fast as a sharp human, never faster
Gun aim	Wide, and fires early	Tight in steady turns	Leads hard turns, never tighter than the best tester
Tactics	Pursuit, break turns and flares	Adds yo-yos, energy fighting, notching and cranking	Adds brackets, baiting, timed flares and terrain masking
Teamwork	Sticks near its lead	Calls threats and covers	Runs coordinated attacks
Mistakes	Many, and easy to read	Few	Rare, and still human
Reaction times and aim limits are in The numbers.
Where the ideas come from
Source	Lesson	How Ace Wombat uses it
Bungie’s AI rules for Halo: Combat Evolved	AI shouldn’t see or do what the player can’t, has no psychic knowledge or perfect aim, shows what it’s thinking, and keeps clear personalities	The fair-play rules, radio callouts and temperaments
Damian Isla on the Halo series’ AI	Each AI holds its own picture of the player, which can be wrong; good mistakes let players feel smart	Memory, searching and smart mistakes
Jeff Orkin on the AI of F.E.A.R.	Goals are planned into actions; squads lay suppression while others move; dialogue makes teamwork visible	The decision layer, team tactics and callouts
Dmitriy Iassenev on S.T.A.L.K.E.R.: Shadow of Chernobyl	Every character pursues its own goals instead of waiting for the player	AI flights with their own jobs
DARPA’s AlphaDogfight Trials (Breaking Defense, Defense News)	An AI with perfect information and superhuman aim beat an expert F-16 pilot 5–0, taking shots pilots never take in training	Human senses, reaction and aim limits on every AI pilot
The numbers
Every number the game is built to. Design numbers come from the design notes; drafts are starting points for Kish to approve or change after flying them. The Build plan tests against this table as it stands.
Flight
Number	Target	Source
1 G stall speed	about 250 km/h	Draft
Corner speed, the best turning speed	about 650 km/h	Draft
Sustained 360° turn at corner speed, sea level, full afterburner	about 18 s	Draft
Speed lost in a max-G turn at corner speed	about 70 km/h a second	Draft
Time to regain 300 km/h, level, full afterburner	12–15 s	Draft
Speed gained in a dive	about 200 km/h per 1,000 m	Draft
Turn at 9,000 m, against sea level at the same stick and true airspeed	at least 1.5 times wider	Draft
Nose off the flight path, in turns above 5 G below 800 km/h	at least 8°	Draft
Engine spool, idle to full afterburner	about 3 s	Draft
Two heavy bombs loaded	top speed down about 8%, roll rate down about 15%	Draft
Angle-of-attack limit, assists on	about 25°	Draft
Stall recovery, assists on	3–5 s	Draft
Roll overshoot after releasing a full-rate roll, Hardcore	5°–15°	Draft
Approach angle of attack, gear down	about 12°: about 325 km/h on the light fighter	Draft
Missiles and guns
Number	Target	Source
Base missiles in the magazine	2, 4, 6 or 8, by chassis	Design
Special-weapon slots	1 heavy or 2 light, from a pool of 7 or more	Design
Total ammo	infinite	Design
Missile reload	about 3 s per missile	Draft
Rail drop before ignition	0.2–0.5 s	Design
Motor burn	2–5 s, by missile	Design
Base missile peak speed	about Mach 2.5	Draft
Base missile range	2 km slow and low, to 6 km fast and high	Draft
Long-range special weapon range	up to about 12 km	Draft
No-escape zone behind the target	about 2 km	Draft
Minimum arming distance	about 300 m	Draft
Seeker cone	30°–60°, by seeker	Design
Proximity fuse	direct hit catastrophic; heavy shrapnel at 1–3 m; outer edge at 6 m, or 8 m	Design
Near-miss snap	within about 10 m	Draft
Gun effective range	about 1 km	Draft
Gun kill, standard 20 mm on a fighter	about 2 s of steady hits	Draft
Wing hit	roll rate down about 15%	Draft
Engine hit	peak afterburner thrust down about 20%	Draft
Countermeasures and weather
Number	Target	Source
Idle throttle plus flares, against a long-range heat-seeker	beats it about 7 times in 10	Draft
Afterburner plus flares, against the same shot	beats it at most 1 time in 10	Draft
Notching a radar missile with terrain behind	beats it about 7 times in 10	Draft
Heat-seeker fired within 10° of the sun	chases the sun about half the time	Draft
Heat-seeker range inside a storm cloud	about half	Draft
Storm buffet	about ±0.5 G	Draft
Pace and pilot
Number	Target	Source
Radar contact range, standard fighter radar	15–20 km	Draft
Merge to kill	20–60 s	Draft
G vignette	starts after about 3 s above 7 G; clears within 1 s of easing off	Draft
Killcam	3 s	Design
AI pilots
Number	Target	Source
Reaction time, Rookie	about 0.6 s	Draft
Reaction time, Veteran	about 0.35 s	Draft
Reaction time, Ace	about 0.2 s, never faster	Draft
Decisions re-checked	about 5 times a second	Draft
Ace gun aim	never tighter than the best tester’s recorded tracking	Draft
Spotting a fighter by eye, clear air	about 5 km, less into the sun or in cloud	Draft
Proof
Eight playtest checks show the pillars and the promise work. The Build plan runs each one at its gate.
Check	Passes when	Proves
Five-second test	New players notice the jet fighting the air within five seconds of taking control	A custom flight solver
Gun test	Players reach for the gun during reload windows instead of waiting them out	Meaningful missiles
Same-jet test	Four players in one airframe settle into four different roles	Sidegrade parts
No-lockout test	Nobody loses control to G-force, yet holding a hard pull visibly costs vision	High-G risk without stamina timeouts
Fair-dodge test	A dodge that missed on the defender’s screen never scores as a hit	The promise
Killcam test	Every death can be read from its killcam: the intercept curve, the near-miss distance or the terrain dodge	The promise
First-minute test	New players get airborne, find a target and fire within their first minute, with no tutorial	Still a game
Fair-fight test	Testers never call an AI kill a cheat, and every AI kill reads in its killcam	AI pilots
What stays out
• No campaign. No cutscenes, voiced radio drama or scripted missions.
• No module micromanagement. Damage stays readable.
• No stock grind. Every part is a sidegrade.
• No stamina bar and no blackout timeout. The pilot never loses control.
• No pity explosions. Outside the fuse is a clean miss.
• No all-seeing radar. Contacts follow line of sight and the fitted radar and avionics.
• No resupply cutscene. Rearming happens in the world.
• No cheating AI. No bonus speed, hidden knowledge or perfect aim, at any difficulty.
• No clock in Front Line. A war ends only when a base falls.
• No levels, gold or shops in a match. A side snowballs only through skill and how it develops the battlefield.
Open decisions
Ten calls are still Kish’s to make. The Build plan says when each one is needed and what gets built until then.
[ ] Missile reload length for each chassis.
[ ] Proximity-fuse outer edge: 8 m (first pass) or 6 m (engineering blueprint).
[ ] Matchmaking model: the airframe-tier plus part-cost hybrid, or another model.
[ ] Airframe G limits: whether over-G damages the airframe. Today there is no structural limit.
[ ] Post-stall maneuvers with assists on: Hardcore only, or a held override in every lobby.
[ ] Keyboard and mouse: the mouse moves the stick, or the jet flies toward the mouse.
[ ] Friendly fire: whether a heat-seeker that chases a friendly jet can damage it.
[ ] Skirmish opponents: computer-flown jets on the same physics, or players only. Decided: AI pilots ship at launch.
[ ] Aircraft: real aircraft or original designs. ORiginal desings!!!!!!!
[ ] Lobby size: how many players fill a match. Decided for Front Line: 8 pilots a side.
[ ] Critter species: looks and squadron identity only, or something that changes play.
[ ] First mode to build: attack and defense, Capture the Sky, or duels.
