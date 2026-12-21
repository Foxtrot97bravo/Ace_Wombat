# Ace Wombat

A multiplayer fighter jet game flown by critter pilots. Its heart is the sim
core: how the air works, how jets fly, how missiles fly and track, and what a
hit does.

The design brief and the build plan live in the Ace Wombat doc on Claude
(True Star and Build plan tabs).

## Run it

You need [Godot 4.8](https://godotengine.org/download).

- **Fly the test range:** open this folder in Godot and press Play, or run
  `godot --path .`
- **Run every gate test:** `godot --headless --path . --script res://tests/run_tests.gd`
  (the few that measure the picture open a window of their own; on a machine
  with no screen, start Xvfb and set `DISPLAY` first)

Test range controls:

| Action | Keyboard and mouse | Gamepad |
| --- | --- | --- |
| Pitch | Mouse forward / back, or W / S | Left stick up / down |
| Roll | Mouse left / right, or A / D | Left stick left / right |
| Yaw, and nose-wheel steering on the ground | Q / E | Bumpers |
| Throttle | Shift / Ctrl | Right / left trigger |
| Brakes (hold) | B | X |
| Gear up or down | G | D-pad up |
| Hook up or down | K | D-pad down |
| Fire a missile | Space | B |
| Fire the gun (hold) | F, or the left mouse button once the mouse is captured | Y |
| Hardcore (assists off) on and off | H | |
| Start in the air, on the runway, on final to the runway, or on final to the carrier | 1, 2, 3, 4 | Back cycles them |
| Fight an AI pilot in the same jet: a Rookie, a Veteran or an Ace | 7, 8, 9 | Back cycles on to them |
| Fly with three AI wingmen against the Rival Squadron's four Aces | 5 | Back cycles on to it |
| Fly again after a crash or being shot down | R | A or Start |

Click in the window to fly with the mouse (it moves the stick, which springs
back to centre); Esc frees the mouse.

A fight starts you 5 km nose to nose with a Stage 15 AI pilot at 3,000 m,
south-east of the airfield. It flies the same jet through the same controls
and knows only what its own senses tell it. It fires its missiles and drops
flares and chaff with the same buttons you use. When it shoots you down, its
killcam plays like any other. R flies the same fight again.

A Rival Squadron match puts you and three AI wingmen nose to nose with the
Rival Squadron's four AI Aces, 15 km apart at 4,000 m, everyone in the light
fighter with clean pylons. It ends when one flight has no jet left flying.
The screen shows each flight's count and the radio calls. The Aces' names
are placeholders until they're named.

- **Export a Windows build:** in Godot, install the export templates once
  (Editor, Manage Export Templates), then Project, Export, and the Windows
  Desktop preset. Keep the native module's `.dll` next to the `.exe`.

Pull hard and the G tells: past 7 G for about 3 s the pilot's vision greys and
narrows, with strained breathing and the G-suit creaking; ease off and it
clears within a second. The controls never go soft.

With the gear down, the stick asks for a climb or descent rate instead of G,
and hands off holds the flight path: fly the approach at the approach angle of
attack (12° on the light fighter), flare by raising the nose to it, and hold
it off until the wheels touch. Lower the hook for the carrier and fly into the
deck without a flare.

Each jet carries a magazine of its own base missile: 4 on the light fighter, 6
on the heavy interceptor. A missile drops off its rail, lights its motor and,
until Stage 8 gives it a seeker, flies straight along the line your nose was
pointing. Fired fast and high it reaches about 6 km; slow and low, about 2 km.
Empty the magazine and nothing fires until it's full again, 3 s for every
missile it holds.

Each jet has a gun: the light fighter a 20 mm Vulcan, the heavy interceptor a
30 mm autocannon. Rounds leave with the jet's velocity plus the gun's own,
drop with gravity and slow with drag, and every round is drawn as a tracer on
its true path. When the gun ranges on a jet ahead, the gunsight's ring shows
where to put it: put the ring on the target and the rounds meet it, turning
or not. Hits read: a hit wing costs about 15% of your roll rate, a hit engine
about 20% of your peak afterburner thrust, and a wing, engine or centre shot
through ends the jet. A steady stream of 20 mm hits kills a fighter in about
2 s.

Three target drones fly over the airfield: a steady turn, a jinking target
to the north and a straight runner to the east. Each is flown by a drone
pilot through the same controls you use, so it can only do what your jet can.

The light fighter is drawn with its model (`art/light_fighter`), and the sim
poses it every frame. The ailerons, elevators and rudder move as far as the
sim moves them; the gear and hook swing down in the sim's 4 s and 1.5 s; each
leg squeezes into its strut as far as the sim's does, so the wheels sit on the
runway; the wheels roll as far as the jet goes, the nose wheel steers as the
sim steers it, and the turbine spins with the engine. The heavy interceptor is
a red wireframe until its model comes. The light fighter's hitboxes are fitted
to the model: a chain of capsules along the fuselage with boxes round the
intakes, and a swept prism over each wing. They hold 99% of its skin within
5 cm and reach 4.5 cm past it on average. Its fin and tailplanes aren't
hitboxes yet, as the damage model has no tail part, so rounds pass through
them. Its Vulcan fires from the right side of its nose.

The test range has weather. A light westerly blows, stronger with height, and
your jet drifts with it. A bank of cloud fills the valley west of the airfield:
inside it you can see about 250 m, so it's a corridor to sneak along unseen.
A storm cell stands to the north-east and drifts east on the wind. Inside it
you can see about 150 m, the air is rough enough to bounce the G meter about
±0.5 G with assists off (the fly-by-wire rides out about two thirds of that),
its updraft lifts you and its rain shaft drops you. Slower jets bounce less,
as real ones do. None of it runs on a timer: the weather moves with the air,
and the same air always gives the same ride.

When you go down, the killcam plays back the last 3 s. It isn't a recording:
it flies those 3 s again from the tick history, so what it shows is exactly
what happened. A gun kill is seen from behind the shooter down the line of
fire, with every tracer and a mark on each hit; a missile kill chases the
missile in and shows where it fused; flying into the ground is seen from
behind your jet as it hits, naming whoever was on your tail. After it comes
your telemetry card: rounds fired and how many hit, missiles fired and how
many hit, your average speed while a jet was within 5 km of you, the most G
you pulled and the closest any missile came to you without fusing. Every
number on the card is counted from the sim, tick by tick.

Everything you hear and see comes from the sim's state, tick by tick. The wind
roars louder the faster you go and the harder the air pushes, and shudders as
you near the stall; the engine whines and the afterburner roars; the gun
buzzes; under G the pilot strains and the G-suit creaks and hisses; other jets
roar past, their pitch shifted as they come and go. A jet faster than sound is
silent until its Mach cone sweeps over you, and then you hear the boom. A
missile that passes within 10 m without its fuse firing cracks past you; a
round that hits you clangs; a fuse's blast reaches you at the speed of sound.
A missile's smoke trail starts when its motor lights and stops on the tick it
burns out, so a coasting missile is hard to spot; the smoke drifts with the
wind and thins as it spreads. A hit wing streams fuel, and smoke once it's
badly hit; a hit engine trails smoke. None of it runs on a timer of its own,
so a replay sounds and looks exactly like the flight.

## Layout

| Folder | What lives there |
| --- | --- |
| `sim/` | The sim core. No rendering code: it runs the same headless, in tests and on the server. |
| `data/` | Airframes, engines, missiles, guns and parts, as data files. |
| `tests/` | Gate tests and the headless runner. |
| `reports/` | The latest gate report, with every number. |
| `game/` | Everything the player sees and hears. It reads sim state and feeds input, never the reverse. |
| `art/` | The jets' models and textures as the modeller hands them over. Godot doesn't import this folder; the game reads each model at run time. |

## Branches

Phase 1 (the sim core) is built on the `sim-core` branch. It comes to `main`
when Gate 1 passes.
