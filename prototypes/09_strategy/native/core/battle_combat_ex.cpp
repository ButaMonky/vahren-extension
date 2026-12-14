// 能力の計算の型「Ex 式」（既定）：今の Ex のステータスとダメージの式。説明は battle_combat.h。
//   ダメージ：max(1, (攻撃＋加算)×効果の倍率×技の倍率 − (守り＋加算＋効果の守り)) × 高い所の補正 × (1 ± damage_random)
//   行動：攻撃の待ち時間（cooldown）が明けたら攻撃でき、retarget_interval_ticks ごとに敵を探し直す。
//   乱数：ダメージ1回につき1回だけ引く。ここを変えると今の作品の戦闘結果（照合値）が変わる。
// 全体の地図：docs/battle-code-map.md
#include "battle_combat.h"

#include <algorithm>

namespace vx {

struct CombatModelEx final : CombatModel {
	const char *name() const override { return "ex"; }

	float hit_damage(Battle &b, const Unit &u, const Unit &o, const UnitType &t, float atk_factor, float high) const override {
		const UnitType &ot = b.types[o.type];
		float base = std::max(1.0f, b.unit_stat(u, t, STAT_ATTACK) * u.m_atk * atk_factor - (b.unit_stat(o, ot, STAT_DEFENSE) + o.m_def));
		float r = b.rules.damage_random;
		return base * high * (1.0f + b.rng.range(-r, r));
	}
};

const CombatModel &combat_model_ex() {
	static const CombatModelEx model;
	return model;
}

} // namespace vx
