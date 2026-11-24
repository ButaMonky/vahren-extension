// Godot とのつなぎ役。GDScript から BattleNative.new() で作り、battle_core の Battle を操作する。
// ここには計算を書かない（計算は native/core/ に書く）。
#pragma once

#include "../core/battle_core.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/vector2.hpp>

namespace godot {

class BattleNative : public RefCounted {
	GDCLASS(BattleNative, RefCounted)

	vx::Battle battle;

protected:
	static void _bind_methods();

public:
	// C++ の中から計算の状態を直接読む（表示の部品 SpriteBatcher が使う）
	const vx::Battle &core() const { return battle; }

	// 準備
	void set_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
			const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects);
	void add_zone_circle(float cx, float cy, float r, int effect_bit);
	void add_zone_rect(int x0, int y0, int x1, int y1, int effect_bit);
	// 時間つきの当たり判定。h = {"shape":"circle"/"rect", "center","radius" / "rect"(Rect2i: 両端を含む),
	//   "t0","t1"（刻み）, "dps", "push"(Vector2 マス/秒), "hit_fly"}
	void add_hazard(const Dictionary &h);
	void set_rules(const Dictionary &r);
	int add_unit_type(const Dictionary &t);
	void begin(int64_t seed);
	int add_squad(int team, int leader_type, Vector2 pos, Vector2 facing);
	void add_troops(int squad, const PackedInt32Array &types);
	void finish_setup();

	// 進める・命令
	void step();
	void set_squad_formation(int squad, int kind) { battle.set_squad_formation(squad, kind); }
	void set_squad_hold(int squad, bool on) { battle.set_squad_hold(squad, on); }
	void set_unit_flags(int id, bool fixed, bool auto_target) { battle.set_unit_flags(id, fixed, auto_target); }
	void switch_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
			const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects, const PackedVector2Array &positions);
	void set_cells(const PackedInt32Array &cells, const PackedInt32Array &heights, const PackedByteArray &walk,
			const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects);
	void order_move(int squad, Vector2 p);
	void order_attack(int squad, int target);
	void set_auto_team(int team, bool on);

	// 状態を読む（毎刻みの後に GDScript がまとめて受け取る）
	int get_tick() const { return battle.tick; }
	int get_winner() const { return battle.winner; }
	int alive_count(int team) const { return battle.alive_count(team); }
	String checksum() const;
	int unit_count() const { return (int)battle.units.size(); }
	int squad_count() const { return (int)battle.squads.size(); }
	PackedVector2Array get_positions() const;
	PackedVector2Array get_facings() const;
	PackedFloat32Array get_hp() const;
	PackedByteArray get_alive() const;
	PackedInt32Array get_effects() const;
	PackedInt32Array get_unit_info() const;        // ユニットごとに [陣営, 兵種, 部隊] の3つずつ（変わらない）
	PackedInt32Array get_regions() const;          // マスの番号順に歩行区域を読み出す
	PackedInt32Array get_targets() const;          // ユニットの番号順に現在の狙いを読み出す（対象なしは -1）
	PackedFloat32Array get_max_hp() const;
	PackedInt32Array get_squad_state() const;      // 部隊ごとに [生きているか, 隊長, 命令, 陣営] の4つずつ
	PackedVector2Array get_squad_goals() const;
	PackedInt32Array get_squad_members(int squad) const;
	PackedFloat32Array get_events() const;         // 出来事ごとに [種類, a, b, flags, value] の5つずつ
	PackedFloat32Array get_profile() const;        // 測定用：グリッド・部隊・ユニット・押し合いの合計（ms）
	PackedVector2Array find_path(Vector2i start, Vector2i goal, bool fly);
};

} // namespace godot
