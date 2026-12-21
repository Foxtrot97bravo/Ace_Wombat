// A round of crews' looks (sim/pilots/sight.gd's look), in native code: the
// world as every crew sees it this tick is handed over once (set_view), then
// each crew's look runs here, giving GDScript's answers to the bit: which
// enemies and jets it sees, kept in its contacts the same way, and which
// friends. Its lines of sight check the terrain (TerrainWalker) and the
// carrier's hull here, then the cloud and smoke: the burning wrecks' smoke
// columns here too (sim/air/smoke.gd's depth, handed over by set_smoke) after
// the wind's cloud_sight, called back where there's cloud; or, where a script
// changes how sight goes through the air, the world's own sight_through,
// called back unless the air is known to be clear.
#pragma once

#include "hull.h"
#include "terrain_walker.h"

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <vector>

namespace godot {

class SightLooker : public RefCounted {
	GDCLASS(SightLooker, RefCounted)

	std::vector<Vector3> positions;
	std::vector<double> half_z;
	std::vector<Vector3> centres;
	std::vector<double> lengths;
	std::vector<Vector3> velocities;
	std::vector<uint8_t> wrecked;
	std::vector<int32_t> sides;
	std::vector<Vector3> jet_positions;
	std::vector<Vector3> jet_velocities;
	std::vector<uint8_t> jet_crashed;
	std::vector<int32_t> jet_sides;
	PackedStringArray vehicle_keys;
	PackedStringArray jet_keys;
	Ref<TerrainWalker> walker;
	hull::Carrier carrier;
	Callable sight_through;
	bool clear_air = true;
	// Set by set_smoke for this view: the smoke worked out here, the cloud
	// through cloud_sight where there's any.
	bool native_air = false;
	bool has_cloud = false;
	Callable cloud_sight;
	std::vector<double> smoke;
	int64_t world_id = 0;
	int64_t tick = 0;
	String vehicle_kind;
	String jet_kind;
	String in_sight_key;
	// The contacts' keys, made once: a key written out each time is a new
	// string each time.
	Variant key_kind;
	Variant key_since;
	Variant key_spotted;
	Variant key_at;
	Variant key_heading;
	Variant key_tick;
	Variant key_in_sight;

	double reach(double p_length, double p_optics) const;
	bool beyond(const Vector3 &p_eyes, int64_t p_k, double p_optics, double p_visibility) const;
	bool sees(const Vector3 &p_eyes, const Vector3 &p_at, double p_length, double p_optics, double p_visibility) const;
	double smoke_depth(const Vector3 &p_a, const Vector3 &p_b) const;
	void update(Dictionary &p_contacts, const String &p_key, const String &p_kind, bool p_seen, const Vector3 &p_at,
			const Vector3 &p_velocity, double p_reaction) const;

protected:
	static void _bind_methods();

public:
	// vehicles: [positions, half.z, exposed centres, lengths shown, velocities,
	// wrecked (PackedByteArray), sides]. jets: [positions, velocities, crashed
	// (PackedByteArray), sides]. The keys: sight.gd's "vehicle k" and "jet j".
	// carrier: as rounds_stepper's. sight_through(from, to, tick): the
	// world's; clear_air: whether it is known to let every line through.
	void set_view(const Array &p_vehicles, const Array &p_jets, const PackedStringArray &p_vehicle_keys,
			const PackedStringArray &p_jet_keys, Object *p_walker, const Array &p_carrier, const Callable &p_sight_through,
			bool p_clear_air, int64_t p_world_id, int64_t p_tick);
	// After set_view, for this view: the smoke columns burning now, as
	// smoke.gd's columns_at hands them (foot x, y, z, radius, height, lean x,
	// lean z, strength each), worked out here; the cloud through the wind's
	// cloud_sight(from, to, tick) where has_cloud.
	void set_smoke(const PackedFloat64Array &p_columns, const Callable &p_cloud_sight, bool p_has_cloud);
	// smoke.gd's inside_share: the share of the line from a to b inside a
	// leaning column.
	static double inside_share(const Vector3 &p_a, const Vector3 &p_b, double x, double y, double z, double radius,
			double top, double lean_x, double lean_z);
	// Whether this view is of that world at that tick.
	bool matches(int64_t p_world_id, int64_t p_tick) const;
	// One crew's look out: updates its contacts in place, as sight.gd's look
	// does, and returns its friends in sight. self: its vehicle's index in the
	// world (-1 for none); unit: its unit's vehicles' indices.
	Dictionary look(Dictionary p_contacts, const Vector3 &p_eyes, int64_t p_side, double p_optics, double p_visibility,
			int64_t p_self, const PackedInt32Array &p_unit, double p_reaction) const;
};

} // namespace godot
