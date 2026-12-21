// The native module's entry point: registers its classes with Godot.
#include <gdextension_interface.h>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

#include "ground_surfaces.h"
#include "rounds_stepper.h"
#include "route_follower.h"
#include "sight_looker.h"
#include "terrain_walker.h"
#include "vehicle_drive.h"

using namespace godot;

static void initialize_ace_wombat_native(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(TerrainWalker);
	GDREGISTER_CLASS(RoundsStepper);
	GDREGISTER_CLASS(SightLooker);
	GDREGISTER_CLASS(GroundSurfaces);
	GDREGISTER_CLASS(VehicleDrive);
	GDREGISTER_CLASS(RouteFollower);
}

static void uninitialize_ace_wombat_native(ModuleInitializationLevel p_level) {
}

extern "C" {
GDExtensionBool GDE_EXPORT ace_wombat_native_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_ace_wombat_native);
	init_obj.register_terminator(uninitialize_ace_wombat_native);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
