// MMD の骨の計算（付与・軸固定・IK・骨の表情、物理の前後の 2 段）。Godot に頼らない普通の C++。
// mmd_bone_solver.gd（GDScript 版）と同じ手順・同じ式。値は MMD の座標と単位のまま。
#pragma once

#include "mmd_math.h"
#include <vector>

namespace vx::mmd {

struct IkLink {
	int bone = -1;
	bool limited = false;
	V3 lower, upper;
};

struct BoneDesc {
	int parent = -1;
	V3 position;
	int layer = 0;
	bool after_physics = false;
	bool has_append = false;
	int append_parent = -1;
	float append_ratio = 0;
	bool append_rotate = false, append_translate = false, append_local = false;
	bool has_fixed_axis = false;
	V3 fixed_axis;
	bool has_ik = false;
	int ik_target = -1;
	int ik_loop = 1;
	float ik_limit = 0;
	std::vector<IkLink> links;
};

struct BoneMorphOffset {
	int bone = -1;
	V3 move;
	Q rotate;
};

struct MorphDesc {
	int kind = 0;  // 0 ほか・1 骨・2 グループ
	std::vector<BoneMorphOffset> bones;
	std::vector<std::pair<int, float>> group;  // 中の表情の番号と割合
};

class BoneSolver {
public:
	void setup(const std::vector<BoneDesc> &bones, const std::vector<MorphDesc> &morphs);
	int count() const { return int(bones_.size()); }
	const std::vector<int> &order() const { return order_; }
	int split() const { return split_; }
	int parent(int i) const { return bones_[i].parent; }

	void clear_pose();
	void set_bone(int index, const V3 &move, const Q &rotate);
	void set_morph_weights(const std::vector<float> &weights);  // 表情の番号ごと
	void set_ik_enabled(int bone, bool on);
	void clear_ik_enabled();

	// 物理の前の骨まで（stage 1）・物理の後の骨（stage 2）。物理を使わなければ両方を続けて呼ぶ。
	void solve_before_physics();
	void solve_after_physics();
	// 物理で動かした骨の全体の姿勢を受け取り、局所の姿勢と、物理の前の骨の全体の姿勢を付け直す。
	void apply_physics(const std::vector<int> &driven, const std::vector<X> &globals);

	std::vector<X> local_xf, global_xf;

private:
	std::vector<BoneDesc> bones_;
	std::vector<MorphDesc> morphs_;
	std::vector<int> order_;
	int split_ = 0;
	std::vector<V3> rest_local_;
	std::vector<std::vector<int>> children_;
	std::vector<V3> user_move_, anim_move_, append_move_;
	std::vector<Q> user_rotate_, anim_rotate_, ik_rotate_, append_rotate_;
	std::vector<char> ik_enabled_;
	std::vector<float> morph_weights_;

	void solve_bone(int i);
	void apply_bone_morphs();
	void collect_bone_morph(int index, float weight, std::vector<std::vector<std::pair<const BoneMorphOffset *, float>>> &out, int depth);
	void update_append(int i);
	void update_local(int i);
	void update_global(int i);
	void update_subtree(int i);
	void solve_ik(int ik_bone);
	void ccd_step(int ik_bone, int target, const std::vector<IkLink> &links, float limit_angle, int iteration, std::vector<double> &plane_angles);
	int single_axis(const IkLink &link) const;
	void solve_plane(int li, int target, const V3 &ik_pos, const IkLink &link, int axis_index, float limit_angle, int iteration, std::vector<double> &plane_angles);
	static Q limit_euler(const Q &q, const V3 &lower, const V3 &upper);
	static Q twist(const Q &q, const V3 &axis);
	static Q scale_rotation(const Q &q, float ratio);
};

} // namespace vx::mmd
