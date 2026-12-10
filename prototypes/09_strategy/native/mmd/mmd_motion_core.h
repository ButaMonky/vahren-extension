// VMD の骨と表情のキーから、好きな時刻の値を取り出す。Godot に頼らない普通の C++。
// mmd_vmd.gd の sample_bone・sample_morph・bezier と同じ式（ベジェ曲線の補間・まっすぐな補間）。
#pragma once

#include "mmd_math.h"
#include "mmd_solver_core.h"
#include <vector>

namespace vx::mmd {

struct BoneKey {
	int frame = 0;
	V3 move;
	Q rotate;
	float curves[4][4] = {};  // X・Y・Z・回転、それぞれ (x1, y1, x2, y2)（0〜1）
};

struct BoneTrack {
	int bone = -1;  // モデルの骨の番号（無ければ -1）
	std::vector<BoneKey> keys;  // フレーム順
};

struct MorphKey {
	int frame = 0;
	float weight = 0;
};

class Motion {
public:
	std::vector<BoneTrack> bones;
	std::vector<std::vector<MorphKey>> morphs;  // 表情の並び（GDScript 側の名前の一覧と同じ順）

	// 骨の値を solver に付ける（モデルに無い骨は飛ばす）。
	void apply_bones(BoneSolver &solver, double frame) const;
	bool sample_bone(const BoneTrack &track, double frame, V3 &move, Q &rotate) const;
	float sample_morph(int index, double frame) const;
	static double bezier(const float p[4], double t);
};

} // namespace vx::mmd
