// 通常戦闘の能力強化（研究 §37.6 / §53.2）。表示専用の軌道。
// 発射時の座標を固定し、到達点だけは毎コマ読み直す。衝突による二重適用はしない。
#pragma once
#include "battle_core.h"
#include <algorithm>
#include <cmath>
namespace vx {
inline bool support_arc(const ClassicPart &part) {
	return part.func == CLASSIC_HEAL && part.stat >= STAT_ATTACK && part.stat < STAT_COUNT &&
			part.stat != STAT_MOVE && part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed >= 1;
}

// 0x54E1CC。術者の向きに応じて振幅を反転。上下を向く場合は振幅の偶奇。
inline float support_amplitude(float height, Vec2 facing, float roll) {
	const int a = (int)height + 96 + std::min(63, (int)(64 * roll));
	const bool vertical = std::abs(facing.x) <= std::abs(facing.y) * 0.41421356f;
	return (float)((vertical ? (a & 1) != 0 : facing.x < 0) ? -a : a);
}

// 0x54E565。turn と radius はこの経路では進行角と符号付き振幅。
inline void advance_support_arc(ClassicShot &s, const ClassicPart &part, Vec2 end) {
	constexpr double rad = 3.141592653589793 / 180.0;
	s.turn += (int)part.speed;
	const Vec2 v = end - s.start;
	const double angle = ((int)((std::atan2((double)v.x, (double)v.y) + 180 * rad) / rad) % 360 + 90) * rad;
	const double p = std::floor(s.start.distance_to(end) / 2) * (1 - std::cos(s.turn * rad));
	const double q = s.radius * std::sin(s.turn * rad);
	s.pos = s.start + Vec2((float)std::trunc(p * std::cos(angle) - q * std::sin(angle)),
			(float)-std::trunc(p * std::sin(angle) + q * std::cos(angle)));
	s.z = std::trunc((90 - std::fabs(s.turn - 90)) * (1.0f + part.height * 0.02f) + 0.5f);
	++s.frame;
}
} // namespace vx
