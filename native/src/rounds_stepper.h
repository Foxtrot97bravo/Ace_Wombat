// Gun rounds in flight (sim/bodies/rounds.gd's step), in native code: the
// same tick for every round, step for step, in the same number types, so it
// gives GDScript's answers to the bit. rounds.gd hands it its rounds each tick
// with the gun types, the wind each round is in, each jet's reach and the
// ground; checking a round's path against a jet's hitboxes and a jet taking a
// hit stay in GDScript, called back for the few rounds that come near a jet.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

namespace godot {

class RoundsStepper : public RefCounted {
	GDCLASS(RoundsStepper, RefCounted)

protected:
	static void _bind_methods();

public:
	// Flies every round one tick. rounds: [ids, shooters, types, ages,
	// positions, velocities]. types: [each gun type's drag_per_m,
	// lifetime_ticks, damage]. winds: the air's velocity where each round is,
	// or empty in calm air. lows, highs: each jet's reach this tick as a box.
	// walker: the terrain's TerrainWalker. carrier: [deck_centre, deck_right,
	// deck_forward, deck_width, deck_length, hull_bottom] (structures.gd), or
	// empty. hit_on(jet, p0, p1) -> Vector2(share, part) or (-1, -1);
	// take_hit(jet, part, damage). Returns [the six arrays of the rounds still
	// flying, the ends of those that ended].
	Array step(const Array &p_rounds, const Array &p_types, const PackedVector3Array &p_winds,
			const PackedVector3Array &p_lows, const PackedVector3Array &p_highs, Object *p_walker,
			const Array &p_carrier, double p_dt, double p_solid_top, int64_t p_tick, const Callable &p_hit_on,
			const Callable &p_take_hit);

	// The air's density, kg/m³ (sim/air/atmosphere.gd), for the native test.
	static double density(double p_altitude);
	double air_density(double p_altitude) const;
};

} // namespace godot
