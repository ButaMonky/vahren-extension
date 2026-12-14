// 能力の計算の型（combat model）：ステータスとダメージの式を、戦闘の本体から取り替えられるようにする差し込み口。
//
// 考え方：戦闘の本体（battle_*.cpp）は「この攻撃のダメージは？」「行動してよい回か？」「歩く速さは？」などを
//   その場で計算せず、いま選ばれている「型」に聞く。型ごとの答え方は別のファイルに書く。
//   ・CombatModelEx（battle_combat_ex.cpp）：今の Ex の式（攻撃−守り、待ち時間 cooldown で行動）。既定。
//   ・CombatModelVt（battle_combat_vt.cpp）：原作の式（rules.combat = "vt"、仕様 docs/codex/tasks/BATTLE-VT-COMBAT.md）。
//     中の細かい計算（vt_damage など）は今は battle_damage.cpp にあり、型はそれを呼ぶ。
// どの型を使うかは Battle::combat()（battle_combat.cpp）の1か所で決める（今は rules.vt.enabled。作品の rules.combat が "vt" のとき真になる）。
//
// 新しいステータスの型を足す手順：
//   1. CombatModel を受け継ぐ型を新しいファイル（例：battle_combat_xxx.cpp）に書く。答えたい関数だけ上書きすればよい
//      （上書きしない関数は、下の既定の答え＝Ex 式と同じ動きになる）。
//   2. battle_core.h の Battle の friend に1行足す（型が戦闘の中の値を読めるように）。
//   3. battle_combat.cpp の Battle::combat() で、どの作品の設定のときにその型を使うかを書く。
// 守ること：乱数は b.rng だけを使い、引く回数と順番は型の中で決まった形にする。ユニットは番号の順に処理する。
//   既存の型の答えを変えると照合値が変わる（今の作品の戦闘結果が変わる）ので、変えるときは Issue に書いてから。
//
// 能力（攻撃・防御・魔力・技術など）を読む所は stat()（battle_combat.cpp）の1か所にまとめてある（#2037）。
// まだ型に移していない所（今後の候補）：技を使えるか（skill_ready）・麻痺などで動けないか（vt_stunned）・
//   魔力（vt_mp）・原作式の技の中の状態異常と混乱（battle_classic.cpp）。今は rules.vt.enabled で直接分けている。
#pragma once

#include "battle_core.h"

namespace vx {

struct CombatModel {
	virtual ~CombatModel() = default;

	// 型の名前（記録・試験用）。
	virtual const char *name() const = 0;

	// ---- ユニットが戦闘に入るとき ----
	// 部隊に加わった直後（攻撃の待ち cooldown を決めた後）に呼ぶ。rolls が false（召喚・建物）のときは乱数を引かない。
	virtual void on_unit_added(Battle &b, Unit &u, const UnitType &t, bool rolls) const {}
	// 変身（兵種の付け替え）の直後に呼ぶ。
	virtual void on_unit_transformed(Battle &b, Unit &u, const UnitType &t) const {}

	// ---- 能力（#2037） ----
	// 能力の今の値＝ base_stat ＋ 戦闘中の足し分（Unit::stat_bonus）。能力を読む所はすべてここを通す。
	// 能力の作り直しのときは、この2つを上書きすればよい（既定の答えは battle_combat.cpp）。
	virtual float stat(const Battle &b, const Unit &u, const UnitType &t, int stat) const;
	// 戦闘の始めの値（兵種の値＋成長の加算）。上げ下げの上限・下限の元にもなる。
	virtual float base_stat(const Battle &b, const Unit &u, const UnitType &t, int stat) const;

	// ---- 攻撃と回復 ----
	// 1回の攻撃のダメージ。high は高い所からの補正（1 以上）。atk_factor は技の倍率。乱数を引いてよい。
	virtual float hit_damage(Battle &b, const Unit &u, const Unit &o, const UnitType &t, float atk_factor, float high) const = 0;
	// ダメージを与えた後（倒れたか・当たったときの効果を見た後）に呼ぶ。状態異常を掛けるなど。
	virtual void after_hit(Battle &b, Unit &u, Unit &o, const UnitType &t, int extra_flags) const {}
	// 回復の技で戻す量。
	virtual float heal_amount(const Battle &b, const Unit &caster, const UnitType &t) const { return t.ally_heal_amount; }

	// ---- 行動の順番と速さ ----
	// 1刻みごと、1体ずつ最初に呼ぶ（行動のゲージを貯めるなど）。
	virtual void charge_action(Battle &b, Unit &u, const UnitType &t) const {}
	// 「行動の回」（狙いと行き先を決め直す回）が来たかを見る。来たら回の始めの処理をして true を返す。
	virtual bool begin_action_round(Battle &b, Unit &u) const { return false; }
	// 敵を探し直してよいか。action_round は begin_action_round の答え。
	virtual bool may_retarget(const Battle &b, const Unit &u, bool action_round) const;
	// 歩く速さ（兵種・効果・技の補正を掛けた後の値）を、型の換算で直す。
	virtual float walk_speed(const Battle &b, float spd) const { return spd; }

	// ---- 1刻みに1回 ----
	// 押し合い・危ない場所の後、効果の時間を進める前に呼ぶ（状態異常の値を戻すなど）。
	virtual void step_status(Battle &b) const {}
};

} // namespace vx
