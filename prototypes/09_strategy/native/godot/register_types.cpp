// GDExtension の入り口。Godot が .dll / .so を読み込んだときに、BattleNative を登録する。
#include "battle_native.h"
#include "sprite_batch.h"
#include "weather_field.h"
#include "terrain_native.h"
#include "paint_native.h"
#include "layer_native.h"
#include "auto_placement_native.h"
#include "audio_native.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void initialize_battle_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(BattleNative);
	GDREGISTER_CLASS(SpriteBatcher);
	GDREGISTER_CLASS(WeatherField);
	GDREGISTER_CLASS(TerrainNative);
	GDREGISTER_CLASS(PaintNative);
	GDREGISTER_CLASS(LayerNative);
	GDREGISTER_CLASS(AutoPlacementNative);
	GDREGISTER_CLASS(AudioNative);
	GDREGISTER_CLASS(CutsceneAudioEffectInstanceNative);
	GDREGISTER_CLASS(CutsceneAudioEffectNative);
}

static void uninitialize_battle_module(ModuleInitializationLevel p_level) {
}

extern "C" {
GDExtensionBool GDE_EXPORT battle_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_battle_module);
	init_obj.register_terminator(uninitialize_battle_module);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
