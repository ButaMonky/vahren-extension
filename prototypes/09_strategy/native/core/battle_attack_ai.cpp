// 通常戦闘の必殺技の判断。技の順番・残り回数・MP・待機は battle_classic.cpp が担当。
// 原作 0x57BC10、REF_BATTLE_AI_MORALE §U。軍の作戦番号と画面の「自動」は同義と断定できない。
// Ex の自動は作戦が非0の経路を近似し、慎重は従来の HP 制限を残す。
#include "battle_internal.h"

namespace vx {

bool Battle::special_allowed(const Unit &caster, const Unit *target, const UnitType &type,
		const ClassicPart &entry) const {
	if (entry.special <= 0 || entry.special >= 100 || entry.func == CLASSIC_SUMMON) return true;
	const AttackAI mode = caster.team >= 0 && caster.team < 2 ? rules.vt.attack_ai[caster.team] : AttackAI::Existing;
	const bool hurt = caster.hp < caster.max_hp * 0.5f;
	if (mode == AttackAI::Cautious) return hurt;

	// 演出付き召喚は入口が飛び道具でも、召喚として扱う。静止標的でも試せる移植用の判断。
	if (classic_book.skills[type.classic_skill].summon_chain) return true;
	// 未指定の戦場でも、後続召喚は直接召喚に合わせる。他の技は以前の判断を維持。
	if (mode == AttackAI::Existing) return hurt;
	if (entry.func == CLASSIC_HEAL || !target) return true;
	if (target->fixed || types[target->type].speed <= 0.0f) return false;

	const float distance = caster.pos.distance_to(target->pos) * CLASSIC_PX;
	// 原作の +188h には現在の兵種の攻撃距離を代用。check 未指定時は登録済みの射程。
	if (hurt && distance < types[caster.type].reach * CLASSIC_PX) return true;
	const float check = type.classic_check > 0.0f ? type.classic_check : type.reach * CLASSIC_PX;
	if (distance > check + 64.0f) return false;

	// 原作の対象下端中心の矩形と敵軍の管理数を、Ex の中心座標と生存兵数で近似。
	// 両軸 ±200px の内側に何割いるかを見る。ここでは乱数を消費しない。
	int total = 0, nearby = 0;
	for (const Unit &other : units) {
		if (!other.alive || other.fixed || other.team != target->team) continue;
		total++;
		const Vec2 offset = (other.pos - target->pos) * CLASSIC_PX;
		if (std::fabs(offset.x) <= 200.0f && std::fabs(offset.y) <= 200.0f) nearby++;
	}
	return total > 0 && 100 * nearby / std::min(total, 500) >= rules.vt.special_use_percent;
}

} // namespace vx
