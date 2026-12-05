#include "mmd_physics_native.h"
#include "mmd_solver_native.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/vector3.hpp>

using namespace godot;

namespace {

vx::MmdXf to_xf(const Transform3D &t) {
	vx::MmdXf x;
	for (int r = 0; r < 3; r++) {
		for (int c = 0; c < 3; c++) {
			x.basis[r * 3 + c] = float(t.basis.rows[r][c]);
		}
	}
	x.origin[0] = float(t.origin.x);
	x.origin[1] = float(t.origin.y);
	x.origin[2] = float(t.origin.z);
	return x;
}

Transform3D from_xf(const vx::MmdXf &x) {
	Basis b(x.basis[0], x.basis[1], x.basis[2], x.basis[3], x.basis[4], x.basis[5], x.basis[6], x.basis[7], x.basis[8]);
	return Transform3D(b, Vector3(x.origin[0], x.origin[1], x.origin[2]));
}

void put3(float *out, const Dictionary &d, const char *key, Vector3 fallback = Vector3()) {
	Vector3 v = d.get(key, fallback);
	out[0] = float(v.x);
	out[1] = float(v.y);
	out[2] = float(v.z);
}

} // namespace

// bodies：{shape(0 球 1 箱 2 カプセル), size, transform（全体）, mass, linear_damping, angular_damping, restitution, friction, kinematic, group, mask}
// joints：{a, b, transform, move_lower, move_upper, rotate_lower, rotate_upper, spring_move, spring_rotate}
// options：{gravity, ground, fixed_step, max_substeps}
bool MmdPhysicsNative::setup(const Array &bodies, const Array &joints, const Dictionary &options) {
	std::vector<vx::MmdBodyDesc> bd;
	for (int i = 0; i < bodies.size(); i++) {
		Dictionary d = bodies[i];
		vx::MmdBodyDesc b;
		b.shape = int(d.get("shape", 0));
		put3(b.size, d, "size", Vector3(1, 1, 1));
		b.world = to_xf(d.get("transform", Transform3D()));
		b.mass = float(d.get("mass", 1.0));
		b.linear_damping = float(d.get("linear_damping", 0.0));
		b.angular_damping = float(d.get("angular_damping", 0.0));
		b.restitution = float(d.get("restitution", 0.0));
		b.friction = float(d.get("friction", 0.5));
		b.kinematic = bool(d.get("kinematic", true));
		b.group = int(d.get("group", 0));
		b.mask = int(d.get("mask", 0xFFFF));
		bd.push_back(b);
	}
	std::vector<vx::MmdJointDesc> jd;
	for (int i = 0; i < joints.size(); i++) {
		Dictionary d = joints[i];
		vx::MmdJointDesc j;
		j.a = int(d.get("a", -1));
		j.b = int(d.get("b", -1));
		j.world = to_xf(d.get("transform", Transform3D()));
		put3(j.move_lower, d, "move_lower");
		put3(j.move_upper, d, "move_upper");
		put3(j.rotate_lower, d, "rotate_lower");
		put3(j.rotate_upper, d, "rotate_upper");
		put3(j.spring_move, d, "spring_move");
		put3(j.spring_rotate, d, "spring_rotate");
		jd.push_back(j);
	}
	vx::MmdWorldOptions o;
	put3(o.gravity, options, "gravity", Vector3(0, -98, 0));
	o.ground = bool(options.get("ground", true));
	o.fixed_step = float(options.get("fixed_step", 1.0 / 120.0));
	o.max_substeps = int(options.get("max_substeps", 12));
	return physics.setup(bd, jd, o);
}

void MmdPhysicsNative::set_kinematic(int index, const Transform3D &xf) {
	physics.set_kinematic(index, to_xf(xf));
}

void MmdPhysicsNative::reset(const Array &transforms) {
	std::vector<vx::MmdXf> xs;
	for (int i = 0; i < transforms.size(); i++) {
		xs.push_back(to_xf(transforms[i]));
	}
	physics.reset(xs);
}

void MmdPhysicsNative::step(double dt) {
	physics.step(float(dt));
}

Transform3D MmdPhysicsNative::get_transform(int index) const {
	return from_xf(physics.get_transform(index));
}

Array MmdPhysicsNative::get_transforms() const {
	Array out;
	for (int i = 0; i < physics.body_count(); i++) {
		out.append(from_xf(physics.get_transform(i)));
	}
	return out;
}

namespace {
std::vector<vx::mmd::X> unpack(const PackedFloat32Array &p) {
	std::vector<vx::mmd::X> out;
	for (int64_t i = 0; i + 12 <= p.size(); i += 12) {
		const float *q = p.ptr() + i;
		vx::mmd::M3 b;
		b.set(q[0], q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8]);
		out.push_back(vx::mmd::X(b, vx::mmd::V3(q[9], q[10], q[11])));
	}
	return out;
}
} // namespace

void MmdPhysicsNative::bind_rig(const PackedInt32Array &bones, const PackedInt32Array &kinds, const PackedFloat32Array &offsets, const PackedFloat32Array &rest, const PackedInt32Array &driven) {
	rig = vx::mmd::RigBinding();
	rig.bones.assign(bones.ptr(), bones.ptr() + bones.size());
	rig.kinds.assign(kinds.ptr(), kinds.ptr() + kinds.size());
	rig.offsets = unpack(offsets);
	rig.rest = unpack(rest);
	for (const vx::mmd::X &x : rig.offsets) rig.inverse_offsets.push_back(x.affine_inverse());
	rig.driven.assign(driven.ptr(), driven.ptr() + driven.size());
	size_t n = rig.bones.size();
	bound = rig.kinds.size() == n && rig.offsets.size() == n && rig.rest.size() == n && int(n) == physics.body_count();
}

bool MmdPhysicsNative::step_with_solver(Object *solver, double dt, bool reset) {
	MmdSolverNative *s = Object::cast_to<MmdSolverNative>(solver);
	if (s == nullptr || !bound) {
		return false;
	}
	vx::mmd::step_rig(physics, s->core(), rig, float(dt), reset);
	return true;
}

void MmdPhysicsNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind_rig", "bones", "kinds", "offsets", "rest", "driven"), &MmdPhysicsNative::bind_rig);
	ClassDB::bind_method(D_METHOD("step_with_solver", "solver", "dt", "reset"), &MmdPhysicsNative::step_with_solver);
	ClassDB::bind_method(D_METHOD("setup", "bodies", "joints", "options"), &MmdPhysicsNative::setup);
	ClassDB::bind_method(D_METHOD("set_kinematic", "index", "transform"), &MmdPhysicsNative::set_kinematic);
	ClassDB::bind_method(D_METHOD("reset", "transforms"), &MmdPhysicsNative::reset);
	ClassDB::bind_method(D_METHOD("step", "dt"), &MmdPhysicsNative::step);
	ClassDB::bind_method(D_METHOD("get_transform", "index"), &MmdPhysicsNative::get_transform);
	ClassDB::bind_method(D_METHOD("get_transforms"), &MmdPhysicsNative::get_transforms);
	ClassDB::bind_method(D_METHOD("get_body_count"), &MmdPhysicsNative::get_body_count);
}
