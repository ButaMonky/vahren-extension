#include "mmd_solver_native.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/vector3.hpp>

using namespace godot;
using vx::mmd::M3;
using vx::mmd::Q;
using vx::mmd::V3;
using vx::mmd::X;

namespace {

V3 v3(const Variant &v) {
	Vector3 a = v;
	return V3(float(a.x), float(a.y), float(a.z));
}

Q q4(const Variant &v) {
	Quaternion a = v;
	return Q(float(a.x), float(a.y), float(a.z), float(a.w));
}

void put(PackedFloat32Array &out, int at, const X &x) {
	float *p = out.ptrw() + at * 12;
	for (int r = 0; r < 3; r++) {
		for (int c = 0; c < 3; c++) {
			p[r * 3 + c] = x.b.r[r][c];
		}
	}
	p[9] = x.o.x;
	p[10] = x.o.y;
	p[11] = x.o.z;
}

PackedFloat32Array flatten(const std::vector<X> &list) {
	PackedFloat32Array out;
	out.resize(int64_t(list.size()) * 12);
	for (size_t i = 0; i < list.size(); i++) put(out, int(i), list[i]);
	return out;
}

} // namespace

// bones：mmd_reader.gd の骨の辞書の配列（parent, position, layer, after_physics, append, fixed_axis, ik）
// morphs：表情の辞書の配列（kind, offsets）。骨とグループの表情だけを使う。
bool MmdSolverNative::setup(const Array &bones, const Array &morphs) {
	std::vector<vx::mmd::BoneDesc> bd;
	for (int i = 0; i < bones.size(); i++) {
		Dictionary b = bones[i];
		vx::mmd::BoneDesc d;
		d.parent = int(b.get("parent", -1));
		d.position = v3(b.get("position", Vector3()));
		d.layer = int(b.get("layer", 0));
		d.after_physics = bool(b.get("after_physics", false));
		if (b.has("append")) {
			Dictionary ap = b["append"];
			d.has_append = true;
			d.append_parent = int(ap.get("parent", -1));
			d.append_ratio = float(ap.get("ratio", 0.0));
			d.append_rotate = bool(ap.get("rotate", false));
			d.append_translate = bool(ap.get("translate", false));
			d.append_local = bool(ap.get("local", false));
		}
		if (b.has("fixed_axis")) {
			d.has_fixed_axis = true;
			d.fixed_axis = v3(b["fixed_axis"]);
		}
		if (b.has("ik")) {
			Dictionary ik = b["ik"];
			d.has_ik = true;
			d.ik_target = int(ik.get("target", -1));
			d.ik_loop = int(ik.get("loop", 1));
			d.ik_limit = float(ik.get("limit", 0.0));
			Array links = ik.get("links", Array());
			for (int k = 0; k < links.size(); k++) {
				Dictionary l = links[k];
				vx::mmd::IkLink link;
				link.bone = int(l.get("bone", -1));
				link.limited = bool(l.get("limited", false));
				if (link.limited) {
					link.lower = v3(l.get("lower", Vector3()));
					link.upper = v3(l.get("upper", Vector3()));
				}
				d.links.push_back(link);
			}
		}
		bd.push_back(d);
	}
	std::vector<vx::mmd::MorphDesc> md;
	for (int i = 0; i < morphs.size(); i++) {
		Dictionary m = morphs[i];
		vx::mmd::MorphDesc d;
		String kind = m.get("kind", "");
		Array offsets = m.get("offsets", Array());
		if (kind == "bone") {
			d.kind = 1;
			for (int k = 0; k < offsets.size(); k++) {
				Dictionary o = offsets[k];
				vx::mmd::BoneMorphOffset bo;
				bo.bone = int(o.get("bone", -1));
				bo.move = v3(o.get("move", Vector3()));
				bo.rotate = q4(o.get("rotate", Quaternion()));
				d.bones.push_back(bo);
			}
		} else if (kind == "group") {
			d.kind = 2;
			for (int k = 0; k < offsets.size(); k++) {
				Dictionary o = offsets[k];
				d.group.push_back({ int(o.get("morph", -1)), float(o.get("ratio", 0.0)) });
			}
		}
		md.push_back(d);
	}
	solver.setup(bd, md);
	return true;
}

PackedInt32Array MmdSolverNative::get_order() const {
	PackedInt32Array out;
	for (int i : solver.order()) out.append(i);
	return out;
}

void MmdSolverNative::set_bone(int index, const Vector3 &move, const Quaternion &rotate) {
	solver.set_bone(index, V3(move.x, move.y, move.z), Q(rotate.x, rotate.y, rotate.z, rotate.w));
}

void MmdSolverNative::set_morph_weights(const PackedFloat32Array &weights) {
	std::vector<float> w(weights.ptr(), weights.ptr() + weights.size());
	solver.set_morph_weights(w);
}

void MmdSolverNative::apply_physics(const PackedInt32Array &bones, const PackedFloat32Array &globals) {
	std::vector<int> driven(bones.ptr(), bones.ptr() + bones.size());
	std::vector<X> xs;
	const float *p = globals.ptr();
	for (int i = 0; i < bones.size() && (i + 1) * 12 <= globals.size(); i++) {
		const float *q = p + i * 12;
		M3 b;
		b.set(q[0], q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8]);
		xs.push_back(X(b, V3(q[9], q[10], q[11])));
	}
	solver.apply_physics(driven, xs);
}

PackedFloat32Array MmdSolverNative::get_globals() const { return flatten(solver.global_xf); }

PackedFloat32Array MmdSolverNative::get_locals() const { return flatten(solver.local_xf); }

// MMD（左手系）→ Godot（右手系）：位置は Z を反転、回転は (x, y, z, w) → (-x, -y, z, w)。
void MmdSolverNative::write_to(Skeleton3D *skeleton, double unit) const {
	if (skeleton == nullptr) return;
	int n = std::min(solver.count(), int(skeleton->get_bone_count()));
	for (int i = 0; i < n; i++) {
		const X &x = solver.local_xf[i];
		Q q = x.b.rotation_quaternion();
		skeleton->set_bone_pose_position(i, Vector3(x.o.x, x.o.y, -x.o.z) * unit);
		skeleton->set_bone_pose_rotation(i, Quaternion(-q.x, -q.y, q.z, q.w));
	}
}

void MmdSolverNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "bones", "morphs"), &MmdSolverNative::setup);
	ClassDB::bind_method(D_METHOD("get_order"), &MmdSolverNative::get_order);
	ClassDB::bind_method(D_METHOD("get_split"), &MmdSolverNative::get_split);
	ClassDB::bind_method(D_METHOD("clear_pose"), &MmdSolverNative::clear_pose);
	ClassDB::bind_method(D_METHOD("set_bone", "index", "move", "rotate"), &MmdSolverNative::set_bone);
	ClassDB::bind_method(D_METHOD("set_morph_weights", "weights"), &MmdSolverNative::set_morph_weights);
	ClassDB::bind_method(D_METHOD("set_ik_enabled", "bone", "on"), &MmdSolverNative::set_ik_enabled);
	ClassDB::bind_method(D_METHOD("clear_ik_enabled"), &MmdSolverNative::clear_ik_enabled);
	ClassDB::bind_method(D_METHOD("solve_before_physics"), &MmdSolverNative::solve_before_physics);
	ClassDB::bind_method(D_METHOD("solve_after_physics"), &MmdSolverNative::solve_after_physics);
	ClassDB::bind_method(D_METHOD("apply_physics", "bones", "globals"), &MmdSolverNative::apply_physics);
	ClassDB::bind_method(D_METHOD("get_globals"), &MmdSolverNative::get_globals);
	ClassDB::bind_method(D_METHOD("get_locals"), &MmdSolverNative::get_locals);
	ClassDB::bind_method(D_METHOD("write_to", "skeleton", "unit"), &MmdSolverNative::write_to);
}
