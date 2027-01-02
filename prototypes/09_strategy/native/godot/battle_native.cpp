// 戦闘の計算（C++、native/core）と Godot（GDScript）のつなぎ役：全体。
// ここは値の形を変えて渡すだけで、計算はしない。計算は native/core/battle_*.cpp。
// ここにあるもの：GDScript から呼べる関数の一覧（_bind_methods）・準備・1刻み（Lua の呼び出しつき）・命令・照合値・途中保存。
// ほかの部分は次のファイル：battle_native_terrain.cpp（地図・地形）・battle_native_types.cpp（兵種のデータを渡す）・
//   battle_native_skills.cpp（効果・対象選び・召喚）・battle_native_classic.cpp（原作式の技）・battle_native_read.cpp（表示のために読む）。
// 新しい関数を GDScript から呼べるようにするとき：battle_native.h に宣言 → 役割の合うファイルに本体 → ここの _bind_methods に1行。
// 全体の地図：docs/battle-code-map.md
#include "battle_native.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

void BattleNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_map", "w", "h", "heights", "walk", "move_cost", "terrain_effects"), &BattleNative::set_map);
	ClassDB::bind_method(D_METHOD("set_terrain_layers", "ground", "cover", "cells"), &BattleNative::set_terrain_layers);
	ClassDB::bind_method(D_METHOD("add_zone_circle", "cx", "cy", "r", "effect_bit"), &BattleNative::add_zone_circle);
	ClassDB::bind_method(D_METHOD("add_zone_rect", "x0", "y0", "x1", "y1", "effect_bit"), &BattleNative::add_zone_rect);
	ClassDB::bind_method(D_METHOD("set_rules", "rules"), &BattleNative::set_rules);
	ClassDB::bind_method(D_METHOD("add_effect_def", "def"), &BattleNative::add_effect_def);
	ClassDB::bind_method(D_METHOD("add_terrain_kind", "applies", "tags"), &BattleNative::add_terrain_kind);
	ClassDB::bind_method(D_METHOD("set_cell_kinds", "kinds"), &BattleNative::set_cell_kinds);
	ClassDB::bind_method(D_METHOD("set_cell_kinds_at", "cells", "kinds"), &BattleNative::set_cell_kinds_at);
	ClassDB::bind_method(D_METHOD("add_zone_effect_circle", "cx", "cy", "r", "def", "stacks"), &BattleNative::add_zone_effect_circle);
	ClassDB::bind_method(D_METHOD("add_zone_effect_rect", "x0", "y0", "x1", "y1", "def", "stacks"), &BattleNative::add_zone_effect_rect);
	ClassDB::bind_method(D_METHOD("set_unit_type_resist", "type", "resist"), &BattleNative::set_unit_type_resist);
	ClassDB::bind_method(D_METHOD("set_unit_type_vt", "type", "def"), &BattleNative::set_unit_type_vt);
	ClassDB::bind_method(D_METHOD("set_vt_rules", "rules"), &BattleNative::set_vt_rules);
	ClassDB::bind_method(D_METHOD("add_unit_type_tag_effect", "type", "tag", "def", "stacks"), &BattleNative::add_unit_type_tag_effect);
	ClassDB::bind_method(D_METHOD("set_unit_type_on_hit_effect", "type", "def"), &BattleNative::set_unit_type_on_hit_effect);
	ClassDB::bind_method(D_METHOD("set_unit_type_impact_field_effect", "type", "def"), &BattleNative::set_unit_type_impact_field_effect);
	ClassDB::bind_method(D_METHOD("supports_range_end_followup"), &BattleNative::supports_range_end_followup);
	ClassDB::bind_method(D_METHOD("supports_classic_skill"), &BattleNative::supports_classic_skill);
	ClassDB::bind_method(D_METHOD("add_classic_part", "part"), &BattleNative::add_classic_part);
	ClassDB::bind_method(D_METHOD("set_classic_part_next", "part", "list", "next"), &BattleNative::set_classic_part_next);
	ClassDB::bind_method(D_METHOD("add_classic_skill", "entry_part"), &BattleNative::add_classic_skill);
	ClassDB::bind_method(D_METHOD("set_unit_type_classic_skill", "type", "skill", "range_min_px", "check_px"),
			&BattleNative::set_unit_type_classic_skill);
	ClassDB::bind_method(D_METHOD("set_unit_type_classic_alternates", "type", "profiles"),
			&BattleNative::set_unit_type_classic_alternates);
	ClassDB::bind_method(D_METHOD("set_unit_type_skill_alternates", "type", "profiles"),
			&BattleNative::set_unit_type_skill_alternates);
	ClassDB::bind_method(D_METHOD("set_unit_type_classic_charge", "type", "profile", "consti"),
			&BattleNative::set_unit_type_classic_charge);
	ClassDB::bind_method(D_METHOD("set_unit_type_classic_gun_delay", "type", "key", "delay"),
			&BattleNative::set_unit_type_classic_gun_delay);
	ClassDB::bind_method(D_METHOD("get_classic_visual_frame"), &BattleNative::get_classic_visual_frame);
	ClassDB::bind_method(D_METHOD("get_classic_shots"), &BattleNative::get_classic_shots);
	ClassDB::bind_method(D_METHOD("get_classic_hitbox_axes"), &BattleNative::get_classic_hitbox_axes);
	ClassDB::bind_method(D_METHOD("get_classic_visual_frames", "parts"), &BattleNative::get_classic_visual_frames);
	ClassDB::bind_method(D_METHOD("get_classic_shot_looks"), &BattleNative::get_classic_shot_looks);
	ClassDB::bind_method(D_METHOD("get_classic_shot_ids"), &BattleNative::get_classic_shot_ids);
	ClassDB::bind_method(D_METHOD("get_classic_shot_activity"), &BattleNative::get_classic_shot_activity);
	ClassDB::bind_method(D_METHOD("get_classic_shot_rays"), &BattleNative::get_classic_shot_rays);
	ClassDB::bind_method(D_METHOD("add_classic_lua_graph", "key", "parts", "links"), &BattleNative::add_classic_lua_graph);
	ClassDB::bind_method(D_METHOD("fire_classic_part", "part", "owner", "target", "at_unit", "dead_ok", "death_skill"), &BattleNative::fire_classic_part, DEFVAL(false), DEFVAL(false));
	ClassDB::bind_method(D_METHOD("get_classic_part_count"), &BattleNative::get_classic_part_count);
	ClassDB::bind_method(D_METHOD("set_unit_type_range_end_field_effect", "type", "def"), &BattleNative::set_unit_type_range_end_field_effect);
	ClassDB::bind_method(D_METHOD("get_ground_field_range_ends"), &BattleNative::get_ground_field_range_ends);
	ClassDB::bind_method(D_METHOD("get_ground_field_slots"), &BattleNative::get_ground_field_slots);
	ClassDB::bind_method(D_METHOD("set_unit_type_field_option_effect", "type", "channel", "slot", "def"),
			&BattleNative::set_unit_type_field_option_effect);
	ClassDB::bind_method(D_METHOD("get_ground_field_channels"), &BattleNative::get_ground_field_channels);
	ClassDB::bind_method(D_METHOD("set_unit_type_flight_field_effect", "type", "def"), &BattleNative::set_unit_type_flight_field_effect);
	ClassDB::bind_method(D_METHOD("apply_effect", "unit", "def", "stacks", "permanent"), &BattleNative::apply_effect, DEFVAL(false));
	ClassDB::bind_method(D_METHOD("set_unit_type_notify_cast", "type", "on"), &BattleNative::set_unit_type_notify_cast);
	ClassDB::bind_method(D_METHOD("set_effect_def_endure", "def", "on"), &BattleNative::set_effect_def_endure);
	ClassDB::bind_method(D_METHOD("set_effect_def_untargetable", "def", "on"), &BattleNative::set_effect_def_untargetable);
	ClassDB::bind_method(D_METHOD("summon_units", "source", "types", "center", "join", "team"), &BattleNative::summon_units);
	ClassDB::bind_method(D_METHOD("dismiss_unit", "unit"), &BattleNative::dismiss_unit);
	ClassDB::bind_method(D_METHOD("set_unit_origin", "unit", "origin"), &BattleNative::set_unit_origin);
	ClassDB::bind_method(D_METHOD("set_squad_leash", "squad", "unit", "radius"), &BattleNative::set_squad_leash);
	ClassDB::bind_method(D_METHOD("set_squad_cpu_always", "squad", "on"), &BattleNative::set_squad_cpu_always);
	// 動き方の型（#1813）
	ClassDB::bind_method(D_METHOD("set_squad_move_style", "squad", "style", "keep_form"), &BattleNative::set_squad_move_style);
	ClassDB::bind_method(D_METHOD("get_squad_move_style", "squad"), &BattleNative::get_squad_move_style);
	ClassDB::bind_method(D_METHOD("get_unit_move_state", "unit"), &BattleNative::get_unit_move_state);
	ClassDB::bind_method(D_METHOD("move_style_count"), &BattleNative::move_style_count);
	ClassDB::bind_method(D_METHOD("rng_index", "count"), &BattleNative::rng_index);
	ClassDB::bind_method(D_METHOD("remove_effect", "unit", "def"), &BattleNative::remove_effect);
	ClassDB::bind_method(D_METHOD("set_unit_skill_sealed", "unit", "sealed"), &BattleNative::set_unit_skill_sealed);
	ClassDB::bind_method(D_METHOD("adjust_unit_hp", "unit", "delta"), &BattleNative::adjust_unit_hp);
	ClassDB::bind_method(D_METHOD("get_unit_effects", "unit"), &BattleNative::get_unit_effects);
	ClassDB::bind_method(D_METHOD("get_unit_mods", "unit"), &BattleNative::get_unit_mods);
	ClassDB::bind_method(D_METHOD("get_vt_gauges"), &BattleNative::get_vt_gauges);
	ClassDB::bind_method(D_METHOD("get_vt_mp"), &BattleNative::get_vt_mp);
	ClassDB::bind_method(D_METHOD("get_vt_status"), &BattleNative::get_vt_status);
	ClassDB::bind_method(D_METHOD("get_unit_stats"), &BattleNative::get_unit_stats);
	ClassDB::bind_method(D_METHOD("add_unit_type", "def"), &BattleNative::add_unit_type);
	ClassDB::bind_method(D_METHOD("set_area_burst_repeat", "type", "count", "interval"), &BattleNative::set_area_burst_repeat);
	ClassDB::bind_method(D_METHOD("begin", "seed"), &BattleNative::begin);
	ClassDB::bind_method(D_METHOD("deploy_reserve", "team", "leader", "pos", "facing", "troops", "form", "hold"), &BattleNative::deploy_reserve);
	ClassDB::bind_method(D_METHOD("add_squad", "team", "leader_type", "pos", "facing"), &BattleNative::add_squad);
	ClassDB::bind_method(D_METHOD("transform_unit", "unit", "type"), &BattleNative::transform_unit);
	ClassDB::bind_method(D_METHOD("switch_skill_profile", "unit", "type"), &BattleNative::switch_skill_profile);
	ClassDB::bind_method(D_METHOD("set_unit_growth", "unit", "hp", "atk", "def", "speed"), &BattleNative::set_unit_growth);
	ClassDB::bind_method(D_METHOD("add_fixed_structure", "team", "type", "pos", "auto_target"), &BattleNative::add_fixed_structure);
	ClassDB::bind_method(D_METHOD("retire_fixed_structures", "unit_ids"), &BattleNative::retire_fixed_structures);
	ClassDB::bind_method(D_METHOD("add_troops", "squad", "types"), &BattleNative::add_troops);
	ClassDB::bind_method(D_METHOD("finish_setup"), &BattleNative::finish_setup);
	ClassDB::bind_method(D_METHOD("step"), &BattleNative::step);
	ClassDB::bind_method(D_METHOD("step_effect_pulses", "enabled", "evaluate"), &BattleNative::step_effect_pulses);
	ClassDB::bind_method(D_METHOD("step_author_lua", "effect_mask", "effect_eval", "cast_mask", "cast_eval", "pick_mask", "pick_eval"),
			&BattleNative::step_author_lua, DEFVAL(PackedByteArray()), DEFVAL(Callable()));
	ClassDB::bind_method(D_METHOD("add_target_mark", "shape", "a", "b"), &BattleNative::add_target_mark);
	ClassDB::bind_method(D_METHOD("set_unit_type_target", "type", "spec"), &BattleNative::set_unit_type_target);
	ClassDB::bind_method(D_METHOD("set_unit_type_ally_buff", "type", "effect", "stacks", "cast_when_missing", "first_delay"),
			&BattleNative::set_unit_type_ally_buff);
	ClassDB::bind_method(D_METHOD("set_unit_person", "unit", "person"), &BattleNative::set_unit_person);
	ClassDB::bind_method(D_METHOD("select_units", "caster", "spec"), &BattleNative::select_units);
	ClassDB::bind_method(D_METHOD("get_buff_events"), &BattleNative::get_buff_events);
	ClassDB::bind_method(D_METHOD("set_squad_formation", "squad", "kind"), &BattleNative::set_squad_formation);
	ClassDB::bind_method(D_METHOD("set_squad_hold", "squad", "on"), &BattleNative::set_squad_hold);
	ClassDB::bind_method(D_METHOD("release_squad", "squad"), &BattleNative::release_squad);
	ClassDB::bind_method(D_METHOD("object_grid_candidates", "objects"), &BattleNative::object_grid_candidates);
	ClassDB::bind_method(D_METHOD("set_gate_cells", "cells", "teams"), &BattleNative::set_gate_cells);
	ClassDB::bind_method(D_METHOD("set_shot_grid", "block", "cover"), &BattleNative::set_shot_grid);
	ClassDB::bind_method(D_METHOD("set_shot_owners", "owners"), &BattleNative::set_shot_owners);
	ClassDB::bind_method(D_METHOD("set_rubble", "unit", "hp", "armor"), &BattleNative::set_rubble);
	ClassDB::bind_method(D_METHOD("rubble_left", "unit"), &BattleNative::rubble_left);
	ClassDB::bind_method(D_METHOD("blast_reaches_point", "center", "point"), &BattleNative::blast_reaches_point);
	ClassDB::bind_method(D_METHOD("set_under_grid", "cells", "heights", "nm", "walk", "cost", "speed"), &BattleNative::set_under_grid);
	ClassDB::bind_method(D_METHOD("get_under_count"), &BattleNative::get_under_count);
	ClassDB::bind_method(D_METHOD("get_shots_blocked"), &BattleNative::get_shots_blocked);
	ClassDB::bind_method(D_METHOD("get_unit_layers"), &BattleNative::get_unit_layers);
	ClassDB::bind_method(D_METHOD("set_unit_flags", "id", "fixed", "auto_target"), &BattleNative::set_unit_flags);
	ClassDB::bind_method(D_METHOD("set_cells", "cells", "heights", "walk", "move_cost", "terrain_effects"), &BattleNative::set_cells);
	ClassDB::bind_method(D_METHOD("add_hazard", "hazard"), &BattleNative::add_hazard);
	ClassDB::bind_method(D_METHOD("switch_map", "w", "h", "heights", "walk", "move_cost", "terrain_effects", "positions"), &BattleNative::switch_map);
	ClassDB::bind_method(D_METHOD("order_move", "squad", "p"), &BattleNative::order_move);
	ClassDB::bind_method(D_METHOD("order_move_facing", "squad", "p", "facing"), &BattleNative::order_move_facing);
	ClassDB::bind_method(D_METHOD("order_follow", "person", "target"), &BattleNative::order_follow);
	ClassDB::bind_method(D_METHOD("stop_follow", "person"), &BattleNative::stop_follow);
	ClassDB::bind_method(D_METHOD("get_following_squads"), &BattleNative::get_following_squads);
	ClassDB::bind_method(D_METHOD("order_attack", "squad", "target"), &BattleNative::order_attack);
	ClassDB::bind_method(D_METHOD("set_auto_team", "team", "on"), &BattleNative::set_auto_team);
	ClassDB::bind_method(D_METHOD("enable_defeated_skills"), &BattleNative::enable_defeated_skills);
	ClassDB::bind_method(D_METHOD("queue_defeated_skill", "caster", "target", "point", "profile"), &BattleNative::queue_defeated_skill);
	ClassDB::bind_method(D_METHOD("queue_person_skill_at", "caster", "point", "profile"), &BattleNative::queue_person_skill_at, DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("queue_person_skill", "caster", "target", "profile"), &BattleNative::queue_person_skill, DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("change_deadline", "seconds"), &BattleNative::change_deadline);
	ClassDB::bind_method(D_METHOD("resolve_battle", "team"), &BattleNative::resolve_battle);
	ClassDB::bind_method(D_METHOD("withdraw_squad", "squad"), &BattleNative::withdraw_squad);
	ClassDB::bind_method(D_METHOD("get_squad_withdrawal", "squad"), &BattleNative::get_squad_withdrawal);
	ClassDB::bind_method(D_METHOD("get_deadline_ticks"), &BattleNative::get_deadline_ticks);
	ClassDB::bind_method(D_METHOD("get_tick"), &BattleNative::get_tick);
	ClassDB::bind_method(D_METHOD("get_winner"), &BattleNative::get_winner);
	ClassDB::bind_method(D_METHOD("alive_count", "team"), &BattleNative::alive_count);
	ClassDB::bind_method(D_METHOD("checksum"), &BattleNative::checksum);
	ClassDB::bind_method(D_METHOD("capture_checkpoint"), &BattleNative::capture_checkpoint);
	ClassDB::bind_method(D_METHOD("restore_checkpoint", "data"), &BattleNative::restore_checkpoint);
	ClassDB::bind_method(D_METHOD("adopt_registered_from", "other"), &BattleNative::adopt_registered_from);
	ClassDB::bind_method(D_METHOD("unit_count"), &BattleNative::unit_count);
	ClassDB::bind_method(D_METHOD("squad_count"), &BattleNative::squad_count);
	ClassDB::bind_method(D_METHOD("get_positions"), &BattleNative::get_positions);
	ClassDB::bind_method(D_METHOD("get_fixed_strikes"), &BattleNative::get_fixed_strikes);
	ClassDB::bind_method(D_METHOD("supports_lunge_strike"), &BattleNative::supports_lunge_strike);
	ClassDB::bind_method(D_METHOD("get_homing_shots"), &BattleNative::get_homing_shots);
	ClassDB::bind_method(D_METHOD("get_homing_shot_children"), &BattleNative::get_homing_shot_children);
	ClassDB::bind_method(D_METHOD("get_homing_child_slots"), &BattleNative::get_homing_child_slots);
	ClassDB::bind_method(D_METHOD("supports_ground_expiry_followup"), &BattleNative::supports_ground_expiry_followup);
	ClassDB::bind_method(D_METHOD("supports_homing_chain"), &BattleNative::supports_homing_chain);
	ClassDB::bind_method(D_METHOD("set_unit_type_chain_effect", "type", "slot", "def"), &BattleNative::set_unit_type_chain_effect);
	ClassDB::bind_method(D_METHOD("get_homing_chain_slots"), &BattleNative::get_homing_chain_slots);
	ClassDB::bind_method(D_METHOD("get_ground_field_chain_slots"), &BattleNative::get_ground_field_chain_slots);
	ClassDB::bind_method(D_METHOD("supports_mixed_homing"), &BattleNative::supports_mixed_homing);
	ClassDB::bind_method(D_METHOD("supports_terminal_homing_children"), &BattleNative::supports_terminal_homing_children);
	ClassDB::bind_method(D_METHOD("set_unit_type_homing_child_slot_effect", "type", "slot", "def"),
			&BattleNative::set_unit_type_homing_child_slot_effect);
	ClassDB::bind_method(D_METHOD("set_unit_type_homing_child_effect", "type", "def"), &BattleNative::set_unit_type_homing_child_effect);
	ClassDB::bind_method(D_METHOD("get_homing_impact_splashes"), &BattleNative::get_homing_impact_splashes);
	ClassDB::bind_method(D_METHOD("get_piercing_shots"), &BattleNative::get_piercing_shots);
	ClassDB::bind_method(D_METHOD("supports_piercing_rehit"), &BattleNative::supports_piercing_rehit);
	ClassDB::bind_method(D_METHOD("get_instant_beams"), &BattleNative::get_instant_beams);
	ClassDB::bind_method(D_METHOD("preview_beam_hits", "origin", "end", "width", "targets", "target_radius"),
			&BattleNative::preview_beam_hits);
	ClassDB::bind_method(D_METHOD("get_ricochet_shots"), &BattleNative::get_ricochet_shots);
	ClassDB::bind_method(D_METHOD("get_chain_shots"), &BattleNative::get_chain_shots);
	ClassDB::bind_method(D_METHOD("get_projectile_volleys"), &BattleNative::get_projectile_volleys);
	ClassDB::bind_method(D_METHOD("get_projectile_launches"), &BattleNative::get_projectile_launches);
	ClassDB::bind_method(D_METHOD("supports_projectile_particle_launches"), &BattleNative::supports_projectile_particle_launches);
	ClassDB::bind_method(D_METHOD("get_heal_events"), &BattleNative::get_heal_events);
	ClassDB::bind_method(D_METHOD("get_area_bursts"), &BattleNative::get_area_bursts);
	ClassDB::bind_method(D_METHOD("get_arc_shots"), &BattleNative::get_arc_shots);
	ClassDB::bind_method(D_METHOD("supports_arc_drop"), &BattleNative::supports_arc_drop);
	ClassDB::bind_method(D_METHOD("get_area_impacts"), &BattleNative::get_area_impacts);
	ClassDB::bind_method(D_METHOD("get_area_burst_pulses"), &BattleNative::get_area_burst_pulses);
	ClassDB::bind_method(D_METHOD("get_ground_fields"), &BattleNative::get_ground_fields);
	ClassDB::bind_method(D_METHOD("supports_orbiting_field"), &BattleNative::supports_orbiting_field);
	ClassDB::bind_method(D_METHOD("get_summon_sources"), &BattleNative::get_summon_sources);
	ClassDB::bind_method(D_METHOD("get_classic_summon_levels"), &BattleNative::get_classic_summon_levels);
	ClassDB::bind_method(D_METHOD("get_summon_casts"), &BattleNative::get_summon_casts);
	ClassDB::bind_method(D_METHOD("get_facings"), &BattleNative::get_facings);
	ClassDB::bind_method(D_METHOD("get_hp"), &BattleNative::get_hp);
	ClassDB::bind_method(D_METHOD("get_alive"), &BattleNative::get_alive);
	ClassDB::bind_method(D_METHOD("get_fixed_units"), &BattleNative::get_fixed_units);
	ClassDB::bind_method(D_METHOD("get_effects"), &BattleNative::get_effects);
	ClassDB::bind_method(D_METHOD("get_unit_info"), &BattleNative::get_unit_info);
	ClassDB::bind_method(D_METHOD("get_regions", "mt"), &BattleNative::get_regions, DEFVAL(0));
	ClassDB::bind_method(D_METHOD("set_traversal","borders","up","down"), &BattleNative::set_traversal);
	ClassDB::bind_method(D_METHOD("set_move_layer", "mt", "max_step", "walk", "cost", "speed"), &BattleNative::set_move_layer);
	ClassDB::bind_method(D_METHOD("set_layer_group", "cells", "layers"), &BattleNative::set_layer_group);
	ClassDB::bind_method(D_METHOD("set_layer_samples", "cells", "layers", "groups"), &BattleNative::set_layer_samples);
	ClassDB::bind_method(D_METHOD("set_layer_cells", "mt", "cells", "walk", "cost", "speed"), &BattleNative::set_layer_cells);
	ClassDB::bind_method(D_METHOD("set_unit_type_move", "type", "mt"), &BattleNative::set_unit_type_move);
	ClassDB::bind_method(D_METHOD("get_targets"), &BattleNative::get_targets);
	ClassDB::bind_method(D_METHOD("get_max_hp"), &BattleNative::get_max_hp);
	ClassDB::bind_method(D_METHOD("get_squad_state"), &BattleNative::get_squad_state);
	ClassDB::bind_method(D_METHOD("get_squad_goals"), &BattleNative::get_squad_goals);
	ClassDB::bind_method(D_METHOD("get_squad_members", "squad"), &BattleNative::get_squad_members);
	ClassDB::bind_method(D_METHOD("get_event_cast_profiles"), &BattleNative::get_event_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_projectile_launch_cast_profiles"), &BattleNative::get_projectile_launch_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_projectile_volley_cast_profiles"), &BattleNative::get_projectile_volley_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_ground_field_cast_profiles"), &BattleNative::get_ground_field_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_instant_beam_cast_profiles"), &BattleNative::get_instant_beam_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_area_burst_cast_profiles"), &BattleNative::get_area_burst_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_area_burst_pulse_cast_profiles"), &BattleNative::get_area_burst_pulse_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_fixed_strike_cast_profiles"), &BattleNative::get_fixed_strike_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_summon_cast_profiles"), &BattleNative::get_summon_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_summon_source_cast_profiles"), &BattleNative::get_summon_source_cast_profiles);
	ClassDB::bind_method(D_METHOD("get_events"), &BattleNative::get_events);
	ClassDB::bind_method(D_METHOD("get_profile"), &BattleNative::get_profile);
	ClassDB::bind_method(D_METHOD("find_path", "start", "goal", "fly"), &BattleNative::find_path);
}

void BattleNative::begin(int64_t seed) { battle.begin((uint64_t)seed); }

bool BattleNative::switch_skill_profile(int unit, int type) {
	return battle.switch_skill_profile(unit, type);
}

bool BattleNative::transform_unit(int unit, int type) {
	return battle.transform_unit(unit, type);
}

bool BattleNative::set_unit_growth(int unit, double hp, double atk, double def, double speed) {
	return battle.set_unit_growth(unit, (float)hp, (float)atk, (float)def, (float)speed);
}

int BattleNative::deploy_reserve(int team, int leader, Vector2 pos, Vector2 facing,
		const PackedInt32Array &troops, int form, bool hold) {
	std::vector<int> types;
	types.reserve(troops.size());
	for (int i = 0; i < troops.size(); ++i) {
		types.push_back(troops[i]);
	}
	return battle.deploy_reserve(team, leader, vx::Vec2(pos.x, pos.y), vx::Vec2(facing.x, facing.y), types, form, hold);
}

int BattleNative::add_squad(int team, int leader_type, Vector2 pos, Vector2 facing) {
	return battle.add_squad(team, leader_type, vx::Vec2(pos.x, pos.y), vx::Vec2(facing.x, facing.y));
}

int BattleNative::add_fixed_structure(int team, int type, Vector2 pos, bool auto_target) {
	return battle.add_fixed_structure(team, type, vx::Vec2(pos.x, pos.y), auto_target);
}

bool BattleNative::retire_fixed_structures(const PackedInt32Array &unit_ids) {
	std::vector<int> ids(unit_ids.size());
	for (int i = 0; i < unit_ids.size(); i++) ids[i] = unit_ids[i];
	return battle.retire_fixed_structures(ids);
}

void BattleNative::add_troops(int squad, const PackedInt32Array &types) {
	std::vector<int> t(types.size());
	for (int i = 0; i < types.size(); i++) {
		t[i] = types[i];
	}
	battle.add_troops(squad, t);
}

void BattleNative::finish_setup() { battle.finish_setup(); }

void BattleNative::step() { battle.step(); }

// Godot側の戻り値を検査してから、戦闘の計算へ渡す。
static float effect_pulse_delta(const Callable &evaluate, const vx::EffectPulse &pulse) {
	const Variant value = evaluate.call(pulse.effect, pulse.unit, pulse.tick, pulse.stacks, pulse.hp, pulse.max_hp);
	if (value.get_type() != Variant::FLOAT && value.get_type() != Variant::INT) {
		return 0;
	}
	const double delta = (double)value;
	return std::isfinite(delta) && std::abs(delta) <= 9999.0 ? (float)delta : 0.0f;
}

void BattleNative::step_effect_pulses(const PackedByteArray &enabled, const Callable &evaluate) {
	step_author_lua(enabled, evaluate, PackedByteArray(), Callable());
}

// 周期効果と技の条件を、同じ一刻みの決まった位置で呼ぶ。
void BattleNative::step_author_lua(const PackedByteArray &effect_mask, const Callable &effect_eval,
		const PackedByteArray &cast_mask, const Callable &cast_eval,
		const PackedByteArray &pick_mask, const Callable &pick_eval) {
	vx::EffectPulseHandler period;
	if (!effect_mask.is_empty() && effect_eval.is_valid()) {
		period = [&effect_eval](const vx::EffectPulse &pulse) { return effect_pulse_delta(effect_eval, pulse); };
	}
	vx::SkillCastGate casts;
	if (!cast_mask.is_empty()) {
		casts.enabled = cast_mask.ptr();
		casts.count = (size_t)cast_mask.size();
		if (cast_eval.is_valid()) {
			// 召喚 SA：7引数の Callable にだけ使い手の番号を渡す（6引数の今の呼び元はそのまま）。
			const bool with_caster = cast_eval.get_argument_count() >= 7;
			casts.evaluate = [&cast_eval, with_caster](const vx::Unit &caster, const vx::Unit *target, int tick, int profile) {
				const Variant hp = target ? Variant(target->hp) : Variant();
				const Variant max_hp = target ? Variant(target->max_hp) : Variant();
				const Variant value = with_caster
						? cast_eval.call(profile, tick, caster.hp, caster.max_hp, hp, max_hp, caster.id)
						: cast_eval.call(profile, tick, caster.hp, caster.max_hp, hp, max_hp);
				return value.get_type() == Variant::BOOL && (bool)value;
			};
		}
	}
	// 「Luaで選ぶ」：印のある型だけ Callable を呼ぶ。返り値は番号の配列（それ以外は誰も選ばない）。
	vx::TargetPickHandler picks;
	if (!pick_mask.is_empty() && pick_eval.is_valid()) {
		picks = [&pick_mask, &pick_eval](const vx::Unit &caster, int profile, const std::vector<vx::TargetPickRow> &rows) {
			std::vector<int> chosen;
			if (profile < 0 || profile >= pick_mask.size() || pick_mask[profile] == 0) return chosen;
			Array table;
			for (const vx::TargetPickRow &row : rows) {
				PackedFloat32Array item;
				item.append((float)row.unit);
				item.append(row.hp);
				item.append(row.max_hp);
				item.append(row.distance);
				item.append(row.leader ? 1.0f : 0.0f);
				item.append((float)row.person);
				item.append((float)row.type);
				table.append(item);
			}
			const Variant value = pick_eval.call(profile, caster.id, table);
			if (value.get_type() == Variant::PACKED_INT32_ARRAY) {
				const PackedInt32Array ids = value;
				for (int64_t i = 0; i < ids.size() && i < vx::TARGET_LUA_CANDIDATES_MAX; i++) chosen.push_back(ids[i]);
			} else if (value.get_type() == Variant::ARRAY) {
				const Array ids = value;
				for (int64_t i = 0; i < ids.size() && i < vx::TARGET_LUA_CANDIDATES_MAX; i++) {
					if (ids[i].get_type() == Variant::INT) chosen.push_back((int)(int64_t)ids[i]);
				}
			}
			return chosen;
		};
	}
	battle.step(period ? effect_mask.ptr() : nullptr, period ? (size_t)effect_mask.size() : 0, period, casts, picks);
}

void BattleNative::order_move(int squad, Vector2 p) { battle.order_move(squad, vx::Vec2(p.x, p.y)); }

void BattleNative::order_move_facing(int squad, Vector2 p, Vector2 facing) { battle.order_move_facing(squad, vx::Vec2(p.x, p.y), vx::Vec2(facing.x, facing.y)); }

void BattleNative::order_attack(int squad, int target) { battle.order_attack(squad, target); }

void BattleNative::set_auto_team(int team, bool on) {
	if (team >= 0 && team < 3) {
		battle.auto_team[team] = on;
	}
}

String BattleNative::checksum() const { return String(battle.checksum().c_str()); }

PackedByteArray BattleNative::capture_checkpoint() const {
	const auto snapshot = battle.capture_checkpoint();
	PackedByteArray result;
	result.resize(snapshot.size());
	if (!snapshot.empty()) std::copy(snapshot.begin(), snapshot.end(), result.ptrw());
	return result;
}

bool BattleNative::restore_checkpoint(const PackedByteArray &data) {
	return battle.restore_checkpoint(data.ptr(), static_cast<size_t>(data.size()));
}

// 地図切替の後の途中保存を読むとき（#2817）：other（今の戦闘の BattleNative）が登録した、途中保存に入らない欄を写す。
bool BattleNative::adopt_registered_from(Object *other) {
	BattleNative *from = Object::cast_to<BattleNative>(other);
	if (from == nullptr || from == this) return false;
	battle.adopt_registered(from->battle);
	return true;
}

PackedVector2Array BattleNative::find_path(Vector2i start, Vector2i goal, bool fly) {
	PackedVector2Array a;
	for (const vx::Vec2 &p : battle.find_path(start.x, start.y, goal.x, goal.y, fly)) {
		a.push_back(Vector2(p.x, p.y));
	}
	return a;
}

bool BattleNative::set_squad_move_style(int squad, int style, bool keep_form) {
	return battle.set_squad_move_style(squad, style, keep_form);
}
