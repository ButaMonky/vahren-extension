// 能力の計算の型（combat model）の選び方と、型どうしで同じ既定の答え。説明は battle_combat.h。
// 全体の地図：docs/battle-code-map.md
#include "battle_combat.h"

#include <algorithm>
#include <cmath>

namespace vx {

const CombatModel &combat_model_ex();
const CombatModel &combat_model_vt();

// どの型を使うか（今は rules.vt.enabled＝作品の rules.combat が "vt" のとき原作式）。新しい型を足したら、ここで選ぶ条件を書く。
const CombatModel &Battle::combat() const {
	return rules.vt.enabled ? combat_model_vt() : combat_model_ex();
}

// 既定の能力（#2037）：兵種の値＋成長の加算。hp は最大体力、mp は最大魔力。move は Ex の歩く速さ（マス／秒）。
float CombatModel::base_stat(const Battle &b, const Unit &u, const UnitType &t, int stat) const {
	switch (stat) {
		case STAT_HP: return t.hp + u.add_hp;
		case STAT_MP: return t.vt.mp;
		case STAT_ATTACK: return t.atk + u.add_atk;
		case STAT_DEFENSE: return t.def + u.add_def;
		case STAT_MAGIC: return t.vt.magic;
		case STAT_MAGDEF: return t.vt.magdef;
		case STAT_SPEED: return b.vt_action_speed(t);
		case STAT_DEXT: return t.vt.dext;
		case STAT_MOVE: return u.add_speed != 0.0f ? std::max(0.0f, t.speed + u.add_speed) : t.speed;
		case STAT_HPREC: return t.vt.hprec;
		case STAT_MPREC: return t.vt.mprec;
		default: return 0.0f;
	}
}

// 既定の今の値：始めの値＋戦闘中の足し分（足し分が 0 なら始めの値そのもの。照合値を変えない）。
float CombatModel::stat(const Battle &b, const Unit &u, const UnitType &t, int stat) const {
	const float base = base_stat(b, u, t, stat);
	const float bonus = stat >= 0 && stat < STAT_COUNT ? u.stat_bonus[stat] : 0.0f;
	return bonus != 0.0f ? base + bonus : base;
}

float Battle::unit_stat(const Unit &u, const UnitType &t, int stat) const { return combat().stat(*this, u, t, stat); }

float Battle::unit_stat_at(int unit, int stat) const {
	if (unit < 0 || unit >= (int)units.size() || stat < 0 || stat >= STAT_COUNT) return 0.0f;
	return unit_stat(units[unit], types[units[unit].type], stat);
}

// 戦闘中の足し分を変える（#2037、原作 0x551490）。上限＝round(始めの値 × stat_max_pct ÷ 100)、
// 下限＝max(0, 始めの値×2 − 上限)（原作 0x574780〜0x574CCE）。stat_max_pct が 0 以下なら変えない。
// hp・mp は回復の量として別に扱うのでここでは変えない。変わった量を返す。乱数は引かない。
float Battle::add_stat_bonus(Unit &u, int stat, float amount) {
	if (stat < STAT_ATTACK || stat >= STAT_COUNT || amount == 0.0f || !std::isfinite(amount)) return 0.0f;
	const UnitType &t = types[u.type];
	const int pct = t.vt.stat_max_pct[stat];
	if (pct <= 0) return 0.0f;
	const float base = combat().base_stat(*this, u, t, stat);
	// 移動は戦場全体の倍率とは別に、兵種ごとの移植時の換算を戻す。
	// 例：1.5マス/秒を移動力100として上限150を丸め、固定値−30は−0.45マス/秒。
	const float scale = stat == STAT_MOVE ? t.vt.classic_move_scale : 1.0f;
	const double points = stat == STAT_MOVE ? std::round((double)base / scale) : (double)base;
	const float high = (float)std::floor(points * pct * 0.01 + 0.5) * scale;
	amount *= scale;
	const float low = std::max(0.0f, base * 2.0f - high);
	float &bonus = u.stat_bonus[stat];
	const float before = bonus;
	bonus = std::clamp(base + bonus + amount, std::min(low, base), std::max(high, base)) - base;
	return bonus - before;
}

// 既定：待ち時間ごとに敵を探し直す（Ex 式）。
bool CombatModel::may_retarget(const Battle &b, const Unit &u, bool action_round) const {
	return b.tick >= u.next_search;
}

} // namespace vx
