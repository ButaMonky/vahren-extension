// 骨の計算（BoneSolver）と物理（MmdPhysics）の間で姿勢を受け渡す。Godot に頼らない普通の C++。
// mmd_physics.gd の target・step・write_bones と同じ式。
#pragma once

#include "mmd_physics_core.h"
#include "mmd_solver_core.h"
#include <vector>

namespace vx::mmd {

struct RigBinding {
	std::vector<int> bones;   // 剛体 → 骨（-1 は骨なし）
	std::vector<int> kinds;   // 0 骨追従・1 物理・2 物理＋骨位置合わせ
	std::vector<X> offsets;   // 骨の全体の姿勢 → 剛体の姿勢
	std::vector<X> inverse_offsets;
	std::vector<X> rest;      // 骨なしの剛体の姿勢
	std::vector<int> driven;  // 物理で動かす骨（重なりなし、見つけた順）
};

// 物理の前の骨まで計算した solver に合わせて剛体を動かし、dt 秒すすめ、物理で動く骨を solver へ戻す。
void step_rig(MmdPhysics &physics, BoneSolver &solver, const RigBinding &rig, float dt, bool reset);

} // namespace vx::mmd
