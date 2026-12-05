// MMD の骨の計算を Godot から使う窓口（薄いつなぎ役）。中身は mmd_solver_core。
#pragma once

#include "mmd_solver_core.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/skeleton3d.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/quaternion.hpp>
#include <godot_cpp/variant/transform3d.hpp>

namespace godot {

class MmdSolverNative : public RefCounted {
	GDCLASS(MmdSolverNative, RefCounted)
	vx::mmd::BoneSolver solver;

protected:
	static void _bind_methods();

public:
	bool setup(const Array &bones, const Array &morphs);
	PackedInt32Array get_order() const;
	int get_split() const { return solver.split(); }
	void clear_pose() { solver.clear_pose(); }
	void set_bone(int index, const Vector3 &move, const Quaternion &rotate);
	void set_morph_weights(const PackedFloat32Array &weights);
	void set_ik_enabled(int bone, bool on) { solver.set_ik_enabled(bone, on); }
	void clear_ik_enabled() { solver.clear_ik_enabled(); }
	void solve_before_physics() { solver.solve_before_physics(); }
	void solve_after_physics() { solver.solve_after_physics(); }
	void apply_physics(const PackedInt32Array &bones, const PackedFloat32Array &globals);
	PackedFloat32Array get_globals() const;
	PackedFloat32Array get_locals() const;
	void write_to(Skeleton3D *skeleton, double unit) const;
	vx::mmd::BoneSolver &core() { return solver; }
};

} // namespace godot
