// 能力の計算の型「原作式」（rules.combat = "vt"）：原作の能力の名前・ダメージの式・行動のゲージ。説明は battle_combat.h。
//   仕様：docs/codex/tasks/BATTLE-VT-COMBAT.md。式の細部（vt_damage・vt_strength・vt_apply_status など）は今は battle_damage.cpp。
//   行動：行動のゲージ2本（1本目＝行動の回、2本目＝技）に毎刻み speed×(1秒のコマ数÷tick_rate) を足し、境目に届いたら行動する（§2）。
//   1秒のコマ数は rules.vt.frames_per_sec（#2129。原作の普段は 25、既定 100）。
//   乱数：ユニットが入るとき（召喚・建物は除く）にゲージの初めを2回、行動の回ごとにゲージ1の戻り先を1回引く。
// 全体の地図：docs/battle-code-map.md
#include "battle_combat.h"

#include <algorithm>

namespace vx {

struct CombatModelVt final : CombatModel {
	const char *name() const override { return "vt"; }

	void on_unit_added(Battle &b, Unit &u, const UnitType &t, bool rolls) const override {
		// 行動のゲージの初め（§2）。召喚・建物は既存の乱数の列を進めない。
		if (rolls) {
			u.vt_action_gauge = b.rng.range(b.rules.vt.action_reset_min, b.rules.vt.action_reset_max);
			u.vt_skill_gauge = b.rng.range(0.0f, b.rules.vt.action_border);
		}
		// 通常戦闘の生成処理 0x5708B6 / 0x571821 は両方を閾値から始める。
		// 明示した素早さ0は、最初の機会を消費すると通常の加算では再発動しない。
		// 歩行の move、速度省略時の cooldown 換算、他の兵の乱数列には触れない。
		if (!u.fixed && t.vt.action_speed == 0.0f) {
			u.vt_action_gauge = b.rules.vt.action_border;
			u.vt_skill_gauge = b.rules.vt.action_border;
		}
		// 戦闘開始時（召喚も）の魔力は最大（§4）。乱数は引かない。
		u.vt_mp = std::max(0.0f, t.vt.mp);
		// 状態異常の値は満タンから（§5、段階④）。乱数は引かない。
		u.vt_status.fill(b.rules.vt.status_hp);
	}

	void on_unit_transformed(Battle &b, Unit &u, const UnitType &t) const override {
		// 変身の直後もすぐ狙いを決め、技を使える（旧方式の cooldown 0・すぐ探すと同じ扱い）。
		u.vt_action_gauge = b.rules.vt.action_border;
		u.vt_skill_gauge = b.rules.vt.action_border;
		u.vt_mp = std::min(u.vt_mp, std::max(0.0f, t.vt.mp));   // 魔力は今のまま、次の姿の最大で頭打ち
	}

	float hit_damage(Battle &b, const Unit &u, const Unit &o, const UnitType &t, float atk_factor, float high) const override {
		// BATTLE-VT-COMBAT.md §3・§3.2：原作の式の後に、Ex の高い所の補正を掛ける。
		return b.vt_damage(u, o, t, atk_factor) * high;
	}

	void after_hit(Battle &b, Unit &u, Unit &o, const UnitType &t, int extra_flags) const override {
		// 技の add（状態異常・吸血・魔吸・即死）を掛ける（§5、段階④）。
		if (!t.vt.add_kind.empty() && (extra_flags & HIT_SECONDARY) == 0 && o.alive && !o.fixed && o.team != u.team) {
			b.vt_apply_status(u, o, t);
		}
	}

	float heal_amount(const Battle &b, const Unit &caster, const UnitType &t) const override {
		// str を書いた回復の技は A × pct ÷ 100（守りは引かない）。それ以外は Ex と同じ量。
		return t.vt.str_type != VT_STR_NONE ? b.vt_strength(caster, t) : t.ally_heal_amount;
	}

	void charge_action(Battle &b, Unit &u, const UnitType &t) const override {
		if (u.fixed) return;
		// 0x57C1A4 は候補を決める前に技ゲージを消費。Ex では同じ刻みの後半に
		// 支援技を探すため、素早さ0の最初の機会が過ぎた時点で未使用分を落とす。
		if (t.vt.action_speed == 0.0f && !b.vt_border_reached(u.vt_action_gauge) &&
				b.vt_border_reached(u.vt_skill_gauge) && b.unit_stat(u, t, STAT_SPEED) == 0.0f) {
			u.vt_skill_gauge = 0.0f;
		}
		// 行動のゲージ2本に speed×(1秒のコマ数÷tick_rate) を足す。効果の cooldown_mul は足す量を割る。
		const float add = b.unit_stat(u, t, STAT_SPEED) * b.classic_frames_per_tick() / std::max(0.01f, u.m_cooldown);
		u.vt_action_gauge = std::min(b.rules.vt.action_border, u.vt_action_gauge + add);
		u.vt_skill_gauge = std::min(b.rules.vt.action_border, u.vt_skill_gauge + add);
	}

	bool begin_action_round(Battle &b, Unit &u) const override {
		// ゲージ1が境目に届いた刻みが「行動の回」。ゲージ1を乱数へ戻す。
		if (!b.vt_border_reached(u.vt_action_gauge)) return false;
		u.vt_action_gauge = b.rng.range(b.rules.vt.action_reset_min, b.rules.vt.action_reset_max);
		b.classic_gun_tick(u);   // gun_delay の残りを減らす（#1824、原作 §2 の +0x1E540）
		b.vt_regen(u);   // 自然回復（§3.2・§4）
		return true;
	}

	bool may_retarget(const Battle &b, const Unit &u, bool action_round) const override {
		return action_round;   // 狙いは行動の回にだけ決め直す
	}

	float walk_speed(const Battle &b, float spd) const override {
		return spd * b.rules.vt.move_scale;   // 歩く速さ move の換算（§2。既定 1 = そのまま）
	}

	void step_status(Battle &b) const override {
		b.vt_update_status();   // 状態異常の値を戻し、掛かっている間の効果を保つ（§5、段階④）
	}
};

const CombatModel &combat_model_vt() {
	static const CombatModelVt model;
	return model;
}

} // namespace vx
