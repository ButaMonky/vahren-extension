// Godot とのつなぎ役。GDScript から BattleNative.new() で作り、battle_core の Battle を操作する。
// ここには計算を書かない（計算は native/core/ に書く）。
#pragma once

#include "../core/battle_core.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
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
	// 地面・覆いの番号をまとめて渡し、戦闘が採用した地形を受け取る。
	PackedInt32Array set_terrain_layers(const PackedInt32Array &ground, const PackedInt32Array &cover, const PackedInt32Array &cells);
	void add_zone_circle(float cx, float cy, float r, int effect_bit);
	void add_zone_rect(int x0, int y0, int x1, int y1, int effect_bit);
	// 時間つきの当たり判定。h = {"shape":"circle"/"rect", "center","radius" / "rect"(Rect2i: 両端を含む),
	//   "t0","t1"（刻み）, "dps", "push"(Vector2 マス/秒), "hit_fly"}
	void add_hazard(const Dictionary &h);
	void set_rules(const Dictionary &r);
	// 新方式の表（"combat" と "vt"）だけを入れ直す。途中保存を新しい計算へ戻した後に使う。
	void set_vt_rules(const Dictionary &r);
	// 効果（set_rules の後、begin の前に）。秒は刻みに直す
	int add_effect_def(const Dictionary &d);
	// 地形に立ったときの効果と、その地形の分類を登録する。
	int add_terrain_kind(const Array &applies, int tags);
	// 地図全体の地形の種類をマスの番号順に渡す。
	void set_cell_kinds(const PackedInt32Array &kinds);
	// 地形が変わったマスの番号と新しい種類を対で渡す。
	void set_cell_kinds_at(const PackedInt32Array &cells, const PackedInt32Array &kinds);
	// 中心と半径を指定して、効果をかける円を置く。
	void add_zone_effect_circle(float cx, float cy, float r, int def, int stacks);
	// 対角のマスを指定して、効果をかける長方形を置く。
	void add_zone_effect_rect(int x0, int y0, int x1, int y1, int def, int stacks);
	// 指定の兵種に耐性の番号順で強さを設定する。
	void set_unit_type_resist(int type, const PackedFloat32Array &resist);
	bool set_unit_type_vt(int type, const Dictionary &def);
	// 指定の兵種が地形の印から受ける効果を登録する。
	void add_unit_type_tag_effect(int type, int tag, int def, int stacks);
	// 技などから対象に一度だけ効果をかける。
	bool set_unit_type_on_hit_effect(int type, int def);
	// ---- 対象選び・補助の技（#1383 成長⑤） ----
	// 目印：shape 0 = 点（a）、1 = 四角（a と b が両端のマス）。番号を返す（不正なら -1）。
	int add_target_mark(int shape, Vector2 a, Vector2 b);
	// 対象選び（キーは仕様書 §1.2 と同じ名前。文字の名前の代わりに番号）。
	bool set_unit_type_target(int type, const Dictionary &spec);
	bool set_unit_type_ally_buff(int type, int effect, int stacks, bool cast_when_missing, double first_delay);
	bool set_unit_person(int unit, int person);
	// 刻みの外（命中時の Lua など）で対象を選ぶ。pick が lua なら空。
	PackedInt32Array select_units(int caster, const Dictionary &spec);
	// 補助をかけた通知：[術者, 相手, 重ね数, profile] の4つずつ。
	PackedFloat32Array get_buff_events() const;
	bool set_unit_type_impact_field_effect(int type, int def);
	bool supports_range_end_followup() const { return true; }
	// 原作式の技（#1493 段階2）。
	bool supports_classic_skill() const { return true; }
	int add_classic_part(const Dictionary &part);
	bool set_classic_part_next(int part, int list, const PackedInt32Array &next);
	int add_classic_skill(int entry_part);
	bool set_unit_type_classic_skill(int type, int skill, double range_min_px, double check_px);
	bool set_unit_type_classic_alternates(int type, PackedInt32Array profiles);
	bool set_unit_type_skill_alternates(int type, PackedInt32Array profiles);
	bool set_unit_type_classic_charge(int type, int profile, PackedInt32Array consti);
	bool set_unit_type_classic_gun_delay(int type, int key, int delay);
	Array get_classic_visual_frame() const;
	PackedFloat32Array get_classic_shots() const;
	Dictionary get_classic_hitbox_axes() const;
	Dictionary get_classic_visual_frames(const PackedInt32Array &parts) const;
	PackedFloat32Array get_classic_shot_looks() const;
	PackedInt32Array get_classic_shot_ids() const;
	PackedInt32Array get_classic_shot_activity() const;
	PackedFloat32Array get_classic_shot_rays() const;
	PackedFloat32Array get_classic_summon_levels() const;
	int add_classic_lua_graph(const String &key, const Array &parts, const Array &links);
	int fire_classic_part(int part, int owner, int target, int at_unit, bool dead_ok = false, bool death_skill = false);
	int get_classic_part_count() const;
	bool set_unit_type_range_end_field_effect(int type, int def);
	PackedByteArray get_ground_field_range_ends() const;
	PackedByteArray get_ground_field_channels() const;
	PackedInt32Array get_ground_field_slots() const;
	bool set_unit_type_field_option_effect(int type, int channel, int slot, int def);
	bool set_unit_type_flight_field_effect(int type, int def);
	// permanent（合図 HA）：時間で切れない。省略は false
	void apply_effect(int unit, int def, int stacks, bool permanent = false);
	// この型で技を始めたら出来事 7（技を使った）を出す（合図 HA）
	bool set_unit_type_notify_cast(int type, bool on);
	// 状態を「踏みとどまる」にする（合図 HA。空の戦闘に途中保存を読み込んだ後の登録し直し用）
	bool set_effect_def_endure(int def, bool on);
	bool set_effect_def_untargetable(int def, bool on);
	// 召喚 SA（BATTLE-SUMMON-SKILLS.md §7）
	Dictionary summon_units(int source, const PackedInt32Array &types, Vector2 center, bool join, int team);
	bool dismiss_unit(int unit);
	bool set_unit_origin(int unit, int origin);
	bool set_squad_leash(int squad, int unit, double radius);
	bool set_squad_cpu_always(int squad, bool on);
	// 動き方の型（#1813）
	bool set_squad_move_style(int squad, int style, bool keep_form);
	int get_squad_move_style(int squad) const;
	PackedInt32Array get_unit_move_state(int unit) const;
	int move_style_count() const { return vx::MOVE_STYLE_COUNT; }
	int rng_index(int count);
	bool remove_effect(int unit, int def);
	// 技の封印の印（途中保存には入らない。復元のたびに GDScript が入れ直す）。範囲外は false
	bool set_unit_skill_sealed(int unit, bool sealed);
	// 刻みの外で体力を増減する（勝敗の後・範囲外・倒れた人は 0）。実際に変わった量を返す
	double adjust_unit_hp(int unit, double delta);
	// 効果の番号・重なり・残りの刻みを効果ごとに返す。
	PackedInt32Array get_unit_effects(int unit) const;
	// 速さ・攻撃・攻撃間隔・守り・射程の補正をこの順で返す。
	PackedFloat32Array get_unit_mods(int unit) const;
	PackedFloat32Array get_vt_gauges() const;
	PackedFloat32Array get_vt_mp() const;
	// 新方式の状態異常の値（§5、段階④）：ユニットの番号の順に、毒・麻痺・沈黙・混乱・幻覚・石化・恐怖の7つ。
	PackedFloat32Array get_vt_status() const;
	PackedFloat32Array get_unit_stats() const;
	// 動き方（2 以降を追加。set_rules の後、add_squad の前に）
	void set_traversal(const PackedByteArray &borders, const PackedInt32Array &up, const PackedInt32Array &down);
	void set_move_layer(int mt, int max_step, const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed);
	bool set_layer_group(const PackedInt32Array &cells, const Array &layers);
	bool set_layer_samples(const PackedInt32Array &cells, const Array &layers, const PackedInt32Array &groups);
	void set_layer_cells(int mt, const PackedInt32Array &cells, const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed);
	void set_unit_type_move(int type, int mt);
	int add_unit_type(const Dictionary &t);
	bool set_area_burst_repeat(int type, int count, double interval);
	void begin(int64_t seed);
	int deploy_reserve(int team, int leader, Vector2 pos, Vector2 facing,
			const PackedInt32Array &troops, int form, bool hold);
	int add_squad(int team, int leader_type, Vector2 pos, Vector2 facing);
	bool transform_unit(int unit, int type);
	bool switch_skill_profile(int unit, int type);
	// 個別の能力の加算（レベルの成長）を置き換える。成功したら true
	bool set_unit_growth(int unit, double hp, double atk, double def, double speed);
	int add_fixed_structure(int team, int type, Vector2 pos, bool auto_target);
	bool retire_fixed_structures(const PackedInt32Array &unit_ids);
	void add_troops(int squad, const PackedInt32Array &types);
	void finish_setup();

	// 進める・命令
	void step();
	void step_effect_pulses(const PackedByteArray &enabled, const Callable &evaluate);
	void step_author_lua(const PackedByteArray &effect_mask, const Callable &effect_eval,
			const PackedByteArray &cast_mask, const Callable &cast_eval,
			const PackedByteArray &pick_mask = PackedByteArray(), const Callable &pick_eval = Callable());
	PackedByteArray capture_checkpoint() const;
	bool restore_checkpoint(const PackedByteArray &data);
	bool adopt_registered_from(Object *other);
	void set_squad_formation(int squad, int kind) { battle.set_squad_formation(squad, kind); }
	void set_squad_hold(int squad, bool on) { battle.set_squad_hold(squad, on); }
	void release_squad(int squad) { battle.release_squad(squad); }
	// 物が弾を止める・守るマス（#3117・#3118、scripts/object_shots.gd が作る）。空の配列なら「無し」。
	void set_shot_grid(const PackedByteArray &block, const PackedByteArray &cover) {
		std::vector<uint8_t> b(block.ptr(), block.ptr() + block.size());
		std::vector<uint8_t> c(cover.ptr(), cover.ptr() + cover.size());
		battle.set_shot_grid(b, c);
	}
	// 止められた弾が当たる物（#3117 の続き、scripts/object_shots.gd が作る）。マスごとの耐久物のユニットの番号（−1＝いない）。空なら「無し」。
	void set_shot_owners(const PackedInt32Array &owners) {
		battle.set_shot_owners(std::vector<int>(owners.ptr(), owners.ptr() + owners.size()));
	}
	// 瓦礫の体力（#3117 の続き）：壊れた物 unit の瓦礫が、止めた弾で削れる体力と守り。rubble_left は残り（−1＝瓦礫でない、0＝削れきった）。
	void set_rubble(int unit, double hp, double armor) { battle.set_rubble(unit, (float)hp, (float)armor); }
	double rubble_left(int unit) const { return battle.rubble_left(unit); }
	// 物の爆発（break_blast）が中心から地面の点（景観物の足元）へ壁を越えずに届くか（#3117 の続き、scripts/scenery.gd が使う）
	bool blast_reaches_point(Vector2 center, Vector2 point) const {
		return battle.blast_reaches_point(vx::Vec2(center.x, center.y), vx::Vec2(point.x, point.y));
	}
	// 橋の上と下の足場（#49、scripts/object_under.gd が作る）。cells が空なら「無し」。並びは battle_core.h の set_under_grid。
	void set_under_grid(const PackedInt32Array &cells, const PackedInt32Array &heights, int nm,
			const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed) {
		std::vector<int> c(cells.ptr(), cells.ptr() + cells.size());
		std::vector<int> h(heights.ptr(), heights.ptr() + heights.size());
		std::vector<uint8_t> w(walk.ptr(), walk.ptr() + walk.size());
		std::vector<int> k(cost.ptr(), cost.ptr() + cost.size());
		std::vector<float> s(speed.ptr(), speed.ptr() + speed.size());
		battle.set_under_grid(c, h, nm, w, k, s);
	}
	int get_under_count() const { return battle.under_count(); }
	// 物・橋の板に止められた弾の数（試験・測定用。数えるだけ）
	int get_shots_blocked() const { return battle.shots_blocked_count(); }
	// ユニットごとの lv（0 = ふつう、1 = 下を通れる橋の上、2 = 橋の下。#49）
	PackedByteArray get_unit_layers() const {
		PackedByteArray a;
		a.resize(battle.units.size());
		uint8_t *w = a.ptrw();
		for (size_t i = 0; i < battle.units.size(); i++) w[i] = battle.units[i].lv;
		return a;
	}
	Array object_grid_candidates(const Array &objects) const;
	void set_gate_cells(const PackedInt32Array &cells, const PackedInt32Array &teams) {
		std::vector<int> c(cells.size()), t(teams.size());
		for (int i = 0; i < cells.size(); i++) c[i] = cells[i];
		for (int i = 0; i < teams.size(); i++) t[i] = teams[i];
		battle.set_gate_cells(c, t);
	}
	void set_unit_flags(int id, bool fixed, bool auto_target) { battle.set_unit_flags(id, fixed, auto_target); }
	void switch_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
			const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects, const PackedVector2Array &positions);
	void set_cells(const PackedInt32Array &cells, const PackedInt32Array &heights, const PackedByteArray &walk,
			const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects);
	void order_move(int squad, Vector2 p);
	void order_move_facing(int squad, Vector2 p, Vector2 facing);
	void order_follow(int person, int target) { battle.order_follow(person, target); }
	void stop_follow(int person) { battle.stop_follow(person); }
	PackedInt32Array get_following_squads() const;
	void order_attack(int squad, int target);
	void set_auto_team(int team, bool on);

	// 状態を読む（毎刻みの後に GDScript がまとめて受け取る）
	void enable_defeated_skills() { battle.enable_defeated_skills(); }
	void queue_defeated_skill(int caster, int target, Vector2 point, int profile) {
		battle.queue_defeated_skill(caster, target, {point.x, point.y}, profile);
	}
	void queue_person_skill_at(int caster, Vector2 point, int profile) { battle.queue_person_skill_at(caster, {point.x, point.y}, profile); }
	void queue_person_skill(int caster, int target, int profile) { battle.queue_person_skill(caster, target, profile); }
	int get_deadline_ticks() const { return battle.deadline_ticks(); }
	void change_deadline(int seconds) { battle.change_deadline(seconds); }
	void resolve_battle(int team) { battle.resolve_battle(team); }
	bool withdraw_squad(int squad) { return battle.withdraw_squad(squad); }
	PackedInt32Array get_squad_withdrawal(int squad) const;
	int get_tick() const { return battle.tick; }
	int get_winner() const { return battle.winner; }
	int alive_count(int team) const { return battle.alive_count(team); }
	String checksum() const;
	int unit_count() const { return (int)battle.units.size(); }
	int squad_count() const { return (int)battle.squads.size(); }
	PackedVector2Array get_positions() const;
	PackedFloat32Array get_fixed_strikes() const;
	bool supports_lunge_strike() const { return true; }
	PackedVector2Array get_homing_shots() const;
	PackedByteArray get_homing_shot_children() const;
	PackedInt32Array get_homing_child_slots() const;
	bool supports_terminal_homing_children() const { return true; }
	bool supports_mixed_homing() const { return true; }
	bool supports_homing_chain() const { return true; }
	bool supports_ground_expiry_followup() const { return true; }
	bool set_unit_type_chain_effect(int type, int slot, int def);
	PackedInt32Array get_homing_chain_slots() const;
	PackedInt32Array get_ground_field_chain_slots() const;
	bool set_unit_type_homing_child_slot_effect(int type, int slot, int def);
	bool set_unit_type_homing_child_effect(int type, int def);
	PackedFloat32Array get_homing_impact_splashes() const;
	PackedFloat32Array get_piercing_shots() const;
	bool supports_piercing_rehit() const { return true; }
	PackedFloat32Array get_instant_beams() const;
	PackedInt32Array preview_beam_hits(Vector2 origin, Vector2 end, float width,
			const PackedVector2Array &targets, float target_radius) const;
	PackedFloat32Array get_ricochet_shots() const;
	PackedFloat32Array get_chain_shots() const;
	PackedInt32Array get_projectile_volleys() const;
	PackedFloat32Array get_projectile_launches() const;
	// 骨を指定しない発射粒子の通知にも対応している。
	bool supports_projectile_particle_launches() const { return true; }
	PackedFloat32Array get_heal_events() const;
	PackedFloat32Array get_area_bursts() const;
	PackedVector3Array get_arc_shots() const;
	bool supports_arc_drop() const { return true; }
	PackedFloat32Array get_area_impacts() const;
	PackedFloat32Array get_area_burst_pulses() const;
	PackedFloat32Array get_ground_fields() const;
	bool supports_orbiting_field() const { return true; }
	PackedInt32Array get_summon_sources() const;
	PackedFloat32Array get_summon_casts() const;
	PackedVector2Array get_facings() const;
	PackedFloat32Array get_hp() const;
	PackedByteArray get_alive() const;
	PackedByteArray get_fixed_units() const;
	PackedInt32Array get_effects() const;
	PackedInt32Array get_unit_info() const;        // ユニットごとに [陣営, 兵種, 部隊] の3つずつ（変わらない）
	PackedInt32Array get_regions(int mt = 0) const;          // マスの番号順に歩行区域を読み出す
	PackedInt32Array get_targets() const;          // ユニットの番号順に現在の狙いを読み出す（対象なしは -1）
	PackedFloat32Array get_max_hp() const;
	PackedInt32Array get_squad_state() const;      // 部隊ごとに [生きているか, 隊長, 命令, 陣営] の4つずつ
	PackedVector2Array get_squad_goals() const;
	PackedInt32Array get_squad_members(int squad) const;
	PackedInt32Array get_event_cast_profiles() const;
	PackedInt32Array get_projectile_launch_cast_profiles() const;
	PackedInt32Array get_projectile_volley_cast_profiles() const;
	PackedInt32Array get_ground_field_cast_profiles() const;
	PackedInt32Array get_instant_beam_cast_profiles() const;
	PackedInt32Array get_area_burst_cast_profiles() const;
	PackedInt32Array get_area_burst_pulse_cast_profiles() const;
	PackedInt32Array get_fixed_strike_cast_profiles() const;
	PackedInt32Array get_summon_cast_profiles() const;
	PackedInt32Array get_summon_source_cast_profiles() const;
	PackedFloat32Array get_events() const;         // 出来事ごとに [種類, a, b, flags, value] の5つずつ
	PackedFloat32Array get_profile() const;        // 測定用：グリッド・部隊・ユニット・押し合いの合計（ms）
	PackedVector2Array find_path(Vector2i start, Vector2i goal, bool fly);
};

} // namespace godot
