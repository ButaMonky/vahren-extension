// MMD の物理を Godot から使う窓口（薄いつなぎ役）。中身は mmd_physics_core。
#pragma once

#include "mmd_physics_core.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/transform3d.hpp>

namespace godot {

class MmdPhysicsNative : public RefCounted {
	GDCLASS(MmdPhysicsNative, RefCounted)
	vx::MmdPhysics physics;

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
};

} // namespace godot
