// MMD の物理と骨の計算の GDExtension の入り口（戦闘の .dll とは別の小さな .dll / .so）。
#include "mmd_physics_native.h"
#include "mmd_solver_native.h"
#include "mmd_motion_native.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void initialize_mmd_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(MmdPhysicsNative);
	GDREGISTER_CLASS(MmdSolverNative);
	GDREGISTER_CLASS(MmdMotionNative);
}

static void uninitialize_mmd_module(ModuleInitializationLevel p_level) {
}

extern "C" {
GDExtensionBool GDE_EXPORT mmd_physics_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_mmd_module);
	init_obj.register_terminator(uninitialize_mmd_module);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
