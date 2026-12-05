// MMD の物理を Godot から使う窓口（薄いつなぎ役）。中身は mmd_physics_core。
#pragma once

#include "mmd_physics_core.h"
#include "mmd_rig_core.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

namespace godot {

class MmdPhysicsNative : public RefCounted {
	GDCLASS(MmdPhysicsNative, RefCounted)
	vx::MmdPhysics physics;
	vx::mmd::RigBinding rig;
	bool bound = false;

protected:
	static void _bind_methods();

public:
	bool setup(const Array &bodies, const Array &joints, const Dictionary &options);
	void set_kinematic(int index, const Transform3D &xf);
	void reset(const Array &transforms);
	void step(double dt);
	Transform3D get_transform(int index) const;
	Array get_transforms() const;
	int get_body_count() const { return physics.body_count(); }
	// 剛体と骨のつながり（mmd_physics.gd が作った物）を渡し、骨の計算（MmdSolverNative）と C++ の中で受け渡す。
	void bind_rig(const PackedInt32Array &bones, const PackedInt32Array &kinds, const PackedFloat32Array &offsets, const PackedFloat32Array &rest, const PackedInt32Array &driven);
	bool step_with_solver(Object *solver, double dt, bool reset);
};

} // namespace godot
