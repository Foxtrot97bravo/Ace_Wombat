# Ace Wombat light fighter — swept-back configuration with complete aft fuselage

The aircraft uses swept-back wings, one engine, and one vertical fin. A continuous closed aft-fuselage shell surrounds the engine and supports the fin and horizontal-tail roots. The turbine remains visible through the rear exhaust opening. Aircraft length, span, controls, animations, and contact positions are unchanged.

## Files

- `light_fighter.glb`: glTF 2.0 binary, all textures embedded.
- `light_fighter_swept_back.blend`: editable model with packed textures and animation source.
- `light_fighter_top.png`, `light_fighter_side.png`, `light_fighter_front.png`: orthographic views with a 1 m reference grid.
- `light_fighter_beauty.png`: whole-aircraft preview.
- `light_fighter_engine.png`: close-up looking into the rear nozzle.
- `light_fighter_rear.png`: rear three-quarter view of the complete aft body.
- `light_fighter_validation.json`: measured checks and connection results.

## Verified model properties

- 39,680 triangles; two materials (airframe and canopy).
- Length 14.10 m, span 11.00 m, wing reference area 30.01 m² including the 1.10 m center strip.
- One unit equals one meter. Root is at the supplied center-of-mass reference. All scales equal 1.
- Blender nose +Y / up +Z; exported glTF/Godot nose −Z / up +Y / right +X.
- Three embedded 2048 × 2048 textures: base color, tangent normal, and packed occlusion/roughness/metallic (R/G/B).
- All 28 required object names remain present.
- `gear_down`: 0–4.0 s, stowed/closed to extended/open.
- `hook_down`: 0–1.5 s, stowed to deployed.
- The wheel contact heights and x/z stations match the brief when fully extended. Checked nose, wingtip, fin-tip, and hook-tip discrepancies remain below 10 cm.
- Both main wings and both horizontal tails intersect the fuselage at their roots; source-assembly checks are included in the validation report.
- The exported GLB successfully reimports into a fresh Blender scene.

## Aft-fuselage construction

The aft body is a hollow, closed-wall shell extending from z=1.85 m to z=6.14 m, with about 35 mm modeled skin thickness. Its forward profile follows the existing fuselage. The rear annular lip overlaps the nozzle housing so the engine casing is enclosed around its circumference. The nozzle exit remains at z=6.50 m, preserving the 14.10 m aircraft length.

The shell had no boundary edges before assembly. After assembly, 432 radial inspections across twelve aft-body stations found no uncovered skin directions. Both wings, both horizontal tails, and the vertical fin intersect the body at their roots. The backplate behind the turbine closes the view into the forward fuselage.

## Turbine detail

The exhaust contains a separate `engine_turbine` mesh with 24 swept blades, a center hub/tail cone, and a surrounding `engine_exhaust_liner`. The rotor sits about 0.35 m inside the rear exit. Rotor radius is about 0.405 m; liner inner radius is 0.433 m. The blades are actual geometry.

`engine_turbine` has `spin_axis_local` metadata [0,0,1] in Godot coordinates. It is currently static; a controller can rotate it relative to its imported rest transform. The nozzle remains separate and has a fixed opening. Flames and smoke remain game effects.

## Attachment coordinates

Godot coordinates, meters: x right, y up, z toward the tail. The wing-mounted rails and pylons have returned to the original brief positions.

| Object | x | y | z | Status |
| --- | ---: | ---: | ---: | --- |
| missile_rail_wingtip_left | -5.4 | -0.25 | 2.0 | Original |
| missile_rail_wingtip_right | 5.4 | -0.25 | 2.0 | Original |
| missile_rail_wing_left | -3.6 | -0.6 | 1.0 | Restored to original |
| missile_rail_wing_right | 3.6 | -0.6 | 1.0 | Restored to original |
| pylon_wing_left | -3.0 | -0.5 | 0.4 | Restored to original |
| pylon_wing_right | 3.0 | -0.5 | 0.4 | Restored to original |
| pylon_centreline | 0.0 | -1.6 | 0.2 | Remains below the modeled belly |
| gear_nose_leg_upper, deployed pivot | 0.0 | -0.72 | -4.6 | Existing modeled fuselage hinge |
| gear_main_left_leg_upper, deployed pivot | -1.02 | -0.95 | 0.6 | Existing modeled fuselage hinge |
| gear_main_right_leg_upper, deployed pivot | 1.02 | -0.95 | 0.6 | Existing modeled fuselage hinge |

The centerline pylon and upper gear pivots retain the deviations documented in the previous prototype. Update any physics/controller anchors using those original values. Original gear attachment values remain in `brief_attachment_godot_m` extras; actual values remain in `actual_attachment_godot_m`. Wheel contact positions have not moved.

## Controls and remaining integration

Rotate each control surface relative to its imported rest orientation. `hinge_axis_local` extras use Godot coordinates. Ailerons/elevators use local X; the rudder uses local Y. Limits remain ±22°, ±25°, and ±30°. Nose steering remains ±25°. Suspension metadata specifies 0.45 m nose and 0.40 m main travel along local +Y; wheel spin axes are local X.

This is an integration prototype. It has not been tested in the friend's Godot project. Cockpit/gear-bay interior finishing, final markings, LODs, and further surface polish remain art work; the source Tripo fuselage retains some generated surface irregularities. The canopy is separate and has no opening clip yet. No pilot or weapons are included. Reference-grid renders show fully extended gear rather than compressed suspension.

The earlier Vectorworks file remains a coordinate reference. The game mesh and animations were assembled in Blender. This handoff includes the repaired aft fuselage in the swept-back configuration.
