// CPU の思考の型（squad tactics）の選び方。説明は battle_tactics.h。
// 全体の地図：docs/battle-code-map.md
#include "battle_tactics.h"

namespace vx {

const SquadTactics &squad_tactics_ex();
const SquadTactics &squad_tactics_classic();

// 部隊の動き方の型（mv.style）から、CPU の思考の型を選ぶ。新しい型を足したら、ここに1行足す。
const SquadTactics &Battle::tactics(const Squad &sq) const {
	switch (sq.mv.style) {
	case MOVE_STYLE_CLASSIC:
		return squad_tactics_classic();
	default:
		return squad_tactics_ex();
	}
}

} // namespace vx
