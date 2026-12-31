// CPU の思考の型（squad tactics）：部隊と兵の「どの敵を狙うか・どう動くか」を、戦闘の本体から取り替えられるようにする差し込み口。
//
// 考え方：戦闘の本体（battle_squad_ai.cpp の update_squad・battle_unit.cpp の update_unit）は、部隊の作戦・兵の狙い・兵の歩き方を
//   その場で決めず、部隊の「動き方の型」（Squad::mv.style、データでは move_style）に聞く。型ごとの考え方は別のファイルに書く。
//   ・SquadTacticsEx（battle_tactics_ex.cpp）：今の Ex の動き（"ex"、既定）。部隊はときどき一番近い敵の部隊を選び直し、
//     兵は近く（engage_radius）の敵だけを狙い、届く敵がいる間は立ち止まる。
//   ・SquadTacticsClassic（battle_tactics_classic.cpp）：原作の動き（"classic"）。細かい計算は battle_move_style.cpp。
// どの型を使うかは Battle::tactics()（battle_tactics.cpp）の1か所で、部隊の mv.style から決める。
//
// 新しい CPU の考え方を足す手順：
//   1. battle_core.h の MOVE_STYLE_* に番号を1つ足す（MOVE_STYLE_COUNT の前。番号は途中保存に入るので、既存の番号は変えない）。
//   2. SquadTactics を受け継ぐ型を新しいファイル（例：battle_tactics_xxx.cpp）に書く。答えたい関数だけ上書きすればよい。
//   3. battle_core.h の Battle の friend に1行、battle_tactics.cpp の Battle::tactics() に1行足す。
//   4. GDScript の scripts/move_styles.gd の表に名前を足す（作品のデータで "move_style": "名前" と書けるように）。
// 守ること：乱数は b.rng だけ・ユニットは番号の順。既存の型の答えを変えると照合値（今の作品の戦闘結果）が変わる。
//
// 型の外にあるもの（どの型でも同じ）：付いて行く（follow）・つないだ範囲（leash）・退く（retreat）・命令の道を引く（make_path）。
#pragma once

#include "battle_core.h"

namespace vx {

struct SquadTactics {
	virtual ~SquadTactics() = default;

	// 型の名前（記録・試験用）。
	virtual const char *name() const = 0;

	// ---- 部隊の作戦（1刻みに1回、部隊ごと。付いて行く・つないだ範囲の処理の後） ----
	// 部隊の命令（狙う部隊・行き先）を決める。true を返すと、その刻みの部隊の処理はここで終わる
	//   （false なら本体が、今の命令に沿って道を引き直す）。
	virtual bool plan_squad(Battle &b, Squad &sq, const Unit &leader) const { return false; }

	// ---- 兵の狙い（敵を探し直してよい刻みに、兵ごと） ----
	// 狙う敵の番号（いなければ −1）を返す。u.target・u.next_search を書き換えてよい。
	//   lunge は踏み込みの距離（近接の技で前に出る分）。
	virtual int choose_target(Battle &b, Unit &u, Squad &sq, const UnitType &t, float lunge) const = 0;

	// ---- 兵の歩き方 ----
	// 攻撃しなかった刻みの歩き方（隊形の位置へ・敵へ寄る・下がる など）。
	virtual void move(Battle &b, Unit &u, Squad &sq, int tgt) const = 0;
	// 届く敵がいるのに技を使わなかった刻みも歩き続けるか（Ex は立ち止まる）。
	//   acted は、この刻みに技を始めた・待ちが変わった・前進したか。
	virtual bool walks_while_engaged(const Battle &b, const Unit &u, const Unit &o, bool acted) const { return false; }
	// 倒れた物の瓦礫（体力の残るもの）を狙いにしてよいか（Ex だけ。battle_shot_block.cpp の「瓦礫そのものを狙う」）。
	virtual bool aims_at_rubble() const { return false; }
};

} // namespace vx
