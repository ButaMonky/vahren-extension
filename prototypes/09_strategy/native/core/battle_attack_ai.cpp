// 通常戦闘の必殺技の判断。残り回数・MP・待機は battle_classic.cpp が担当。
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
	// 編成テストで明示した標的だけ移動力の条件を免除。建物・密集度・距離は従来どおり。
	const auto &target_type = types[target->type];
	if (target->fixed || (target_type.speed <= 0.0f && !target_type.test_special_target)) return false;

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

// 先頭から使える技を探す（原作 0x57C180）。自動モードの例外は Ex の移植用判断。
// MP吸収などで通常の上限を超えても、先頭の無消費攻撃が常に届くと、
// 上限以上に貯める必要のある召喚を一度も使えない。表示順や手動指示は変更しない。
int Battle::pick_classic_profile(const Unit &u, const Unit &o, float lunge, AttackScan *scan) const {
	const auto &base = types[u.type];
	// 開幕動員を明示した技だけを最初の行動時に試す（移植用）。先頭が別の召喚や
	// 通常攻撃でも表示順は保つ。発動後は既存の gun_delay に戻し、手動指示は変えない。
	// 開幕動員は弾からの連鎖。直接召喚だけが制限される作品では上限0でも対象。
	if (rules.vt.enabled && u.classic_summons == 0 && u.classic_chain_summons == 0 && (!base.classic_summon_max_set || base.classic_summon_max > 0) &&
			(u.summon_source < 0 || u.classic_summon_level >= 0.0f)) {
		for (int alt : base.classic_alternates) {
			const auto &candidate = types[alt];
			if (!candidate.classic_opening_summon || candidate.classic_gun_key < 0 ||
					candidate.vt.skill_mp != 0 || candidate.classic_skill < 0 ||
					candidate.classic_skill >= (int)classic_book.skills.size()) continue;
			const auto &entry = classic_book.parts[classic_book.skills[candidate.classic_skill].entry];
			if (entry.func != CLASSIC_MISSILE || entry.has_str || !entry.next_last ||
					entry.next[CLASSIC_NEXT3].size() != 1) continue;
			const auto &child = classic_book.parts[entry.next[CLASSIC_NEXT3].front()];
			if (child.func == CLASSIC_SUMMON && (child.summon_type >= 0 || !child.summon_list.empty()) &&
					classic_choice_usable(u, o, alt, lunge, true, false, scan)) return alt;
		}
	}
	int chosen = classic_choice_usable(u, o, -1, lunge, true, false, scan) ? -1 : -2;
	for (int alt : base.classic_alternates) {
		if (chosen != -2) break;
		if (classic_choice_usable(u, o, alt, lunge, true, false, scan)) chosen = alt;
	}
	if (chosen == -2 || !rules.vt.enabled || u.team < 0 || u.team >= 2 ||
			rules.vt.attack_ai[u.team] != AttackAI::Auto || u.vt_mp <= base.vt.mp ||
			// 0x54DF15 の弾経由は直接召喚の枠を使わない。summon_child と同じ条件にする。
			(base.classic_summon_max_set && u.classic_summons >= base.classic_summon_max) ||
			classic_summon_room(u.team) <= 0 ||
			(u.summon_source >= 0 && u.classic_summon_level < 0.0f)) return chosen;
	const auto &first = types[chosen < 0 ? u.type : chosen];
	if (first.vt.skill_mp != 0 || first.classic_skill < 0 || first.classic_skill >= (int)classic_book.skills.size())
		return chosen;
	const auto &entry = classic_book.parts[classic_book.skills[first.classic_skill].entry];
	// 接敵中の無消費の近接技も、吸収で貯めたMPを使う機会を塞ぐ。
	// 通常攻撃だけを譲らせる。回復や必殺技の優先順位は変えない。
	if ((entry.func != CLASSIC_MISSILE && entry.func != CLASSIC_SWORD) || entry.special != 0) return chosen;

	// #2243 対象は攻撃を兼ねない有限回の連鎖召喚のみ。距離・残り回数・沈黙・待機・MPを再検査。
	for (int alt : base.classic_alternates) {
		const auto &candidate = types[alt];
		const int id = candidate.classic_skill;
		if (candidate.vt.skill_mp <= base.vt.mp || id < 0 || id >= (int)classic_book.skills.size()) continue;
		if (classic_book.skills[id].summon_chain && classic_choice_usable(u, o, alt, lunge, true, false, scan)) return alt;
	}
	return chosen;
}

} // namespace vx
