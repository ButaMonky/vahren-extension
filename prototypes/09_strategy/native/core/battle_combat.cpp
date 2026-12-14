// 能力の計算の型（combat model）の選び方と、型どうしで同じ既定の答え。説明は battle_combat.h。
// 全体の地図：docs/battle-code-map.md
#include "battle_combat.h"

namespace vx {

const CombatModel &combat_model_ex();
const CombatModel &combat_model_vt();

// どの型を使うか（今は rules.vt.enabled＝作品の rules.combat が "vt" のとき原作式）。新しい型を足したら、ここで選ぶ条件を書く。
const CombatModel &Battle::combat() const {
	return rules.vt.enabled ? combat_model_vt() : combat_model_ex();
}

// 既定：待ち時間ごとに敵を探し直す（Ex 式）。
bool CombatModel::may_retarget(const Battle &b, const Unit &u, bool action_round) const {
	return b.tick >= u.next_search;
}

} // namespace vx
