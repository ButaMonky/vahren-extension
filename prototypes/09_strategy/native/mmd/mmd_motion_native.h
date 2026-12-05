// VMD の補間を Godot から使う窓口（薄いつなぎ役）。中身は mmd_motion_core。
#pragma once

#include "mmd_motion_core.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

namespace godot {

class MmdMotionNative : public RefCounted {
	GDCLASS(MmdMotionNative, RefCounted)
	vx::mmd::Motion motion;

protected:
	static void _bind_methods();

public:
	// bones：mmd_vmd.gd の bones（名前 → キーの配列）。bone_index：同じ順の名前ごとのモデルの骨の番号。
	// morphs：表情のキーの配列の配列（GDScript 側で名前の一覧と同じ順に並べた物）。
	void setup(const Array &bone_tracks, const PackedInt32Array &bone_index, const Array &morph_tracks);
	bool apply_to(Object *solver, double frame) const;
	PackedFloat32Array sample_morphs(double frame) const;
	Array sample_bone(int track, double frame) const;
};

} // namespace godot
