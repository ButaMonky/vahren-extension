// CPU の思考の型「原作の動き」（move_style "classic"、#1813）。説明は battle_tactics.h。
//   原作（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22。静的解析だけで実機の照合はまだ）の部隊と兵の動きを、この戦闘に写したもの。
//   部隊：update_squad_classic（狙った敵の所へ隊形のまま進む）。
//   兵　：戦場全体でいちばん近い敵を狙い（距離の上限なし）、追う・下がるを決め直す（classic_decide）。
//         技を使わなかった刻みも、隣に敵がいなければ歩き続ける。
//   細かい計算は battle_move_style.cpp にある。
// 全体の地図：docs/battle-code-map.md
#include "battle_tactics.h"

namespace vx {

struct SquadTacticsClassic final : SquadTactics {
	const char *name() const override { return "classic"; }

	bool plan_squad(Battle &b, Squad &sq, const Unit &leader) const override {
		return b.update_squad_classic(sq, leader);   // 命令を出したら true（本体の道引きは行わない）
	}

	int choose_target(Battle &b, Unit &u, Squad &sq, const UnitType &t, float lunge) const override {
		// 戦場全体でいちばん近い敵（距離の上限なし、§22.3・§3.2）。追う・下がるも決め直す。
		if (b.move_params.classic.search_ticks > 0) u.next_search = b.tick + b.move_params.classic.search_ticks;
		const int tgt = b.nearest_enemy_field(u);
		u.target = tgt;
		b.classic_decide(u, sq, tgt);
		return tgt;
	}

	void move(Battle &b, Unit &u, Squad &sq, int tgt) const override {
		b.move_classic(u, sq, tgt);
	}

	bool walks_while_engaged(const Battle &b, const Unit &u, const Unit &o, bool acted) const override {
		// §22.3：技を使わなかった刻みは、隣に敵がいなければ歩き続ける（隊列・追う・下がる）。
		return !acted && !b.classic_latched(u, o);
	}
};

const SquadTactics &squad_tactics_classic() {
	static const SquadTacticsClassic tactics;
	return tactics;
}

} // namespace vx
