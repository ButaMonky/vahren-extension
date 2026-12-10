#include "mmd_motion_native.h"
#include "mmd_solver_native.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/quaternion.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/vector4.hpp>

using namespace godot;

void MmdMotionNative::setup(const Array &bone_tracks, const PackedInt32Array &bone_index, const Array &morph_tracks) {
	motion = vx::mmd::Motion();
	for (int t = 0; t < bone_tracks.size(); t++) {
		Array keys = bone_tracks[t];
		vx::mmd::BoneTrack track;
		track.bone = t < bone_index.size() ? bone_index[t] : -1;
		for (int k = 0; k < keys.size(); k++) {
			Dictionary d = keys[k];
			vx::mmd::BoneKey key;
			key.frame = int(d.get("frame", 0));
			Vector3 m = d.get("move", Vector3());
			key.move = vx::mmd::V3(m.x, m.y, m.z);
			Quaternion q = d.get("rotate", Quaternion());
			key.rotate = vx::mmd::Q(q.x, q.y, q.z, q.w);
			Array curves = d.get("curves", Array());
			for (int c = 0; c < 4 && c < curves.size(); c++) {
				Vector4 v = curves[c];
				key.curves[c][0] = v.x;
				key.curves[c][1] = v.y;
				key.curves[c][2] = v.z;
				key.curves[c][3] = v.w;
			}
			track.keys.push_back(key);
		}
		motion.bones.push_back(track);
	}
	for (int t = 0; t < morph_tracks.size(); t++) {
		Array keys = morph_tracks[t];
		std::vector<vx::mmd::MorphKey> list;
		for (int k = 0; k < keys.size(); k++) {
			Dictionary d = keys[k];
			list.push_back({ int(d.get("frame", 0)), float(d.get("weight", 0.0)) });
		}
		motion.morphs.push_back(list);
	}
}

bool MmdMotionNative::apply_to(Object *solver, double frame) const {
	MmdSolverNative *s = Object::cast_to<MmdSolverNative>(solver);
	if (s == nullptr) return false;
	motion.apply_bones(s->core(), frame);
	return true;
}

PackedFloat32Array MmdMotionNative::sample_morphs(double frame) const {
	PackedFloat32Array out;
	out.resize(int64_t(motion.morphs.size()));
	for (size_t i = 0; i < motion.morphs.size(); i++) out.set(int64_t(i), motion.sample_morph(int(i), frame));
	return out;
}

// 試験用：1 本の骨の値 [移動, 回転]（キーが無ければ空）。
Array MmdMotionNative::sample_bone(int track, double frame) const {
	Array out;
	if (track < 0 || track >= int(motion.bones.size())) return out;
	vx::mmd::V3 m;
	vx::mmd::Q q;
	if (motion.sample_bone(motion.bones[track], frame, m, q)) {
		out.append(Vector3(m.x, m.y, m.z));
		out.append(Quaternion(q.x, q.y, q.z, q.w));
	}
	return out;
}

void MmdMotionNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "bone_tracks", "bone_index", "morph_tracks"), &MmdMotionNative::setup);
	ClassDB::bind_method(D_METHOD("apply_to", "solver", "frame"), &MmdMotionNative::apply_to);
	ClassDB::bind_method(D_METHOD("sample_morphs", "frame"), &MmdMotionNative::sample_morphs);
	ClassDB::bind_method(D_METHOD("sample_bone", "track", "frame"), &MmdMotionNative::sample_bone);
}
