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
	ClassDB::bind_method(D_METHOD("set_unit_type_classic_charge", "type", "profile", "consti"),
			&BattleNative::set_unit_type_classic_charge);
	ClassDB::bind_method(D_METHOD("set_unit_type_classic_gun_delay", "type", "key", "delay"),
			&BattleNative::set_unit_type_classic_gun_delay);
	ClassDB::bind_method(D_METHOD("get_classic_shots"), &BattleNative::get_classic_shots);
	ClassDB::bind_method(D_METHOD("get_classic_shot_looks"), &BattleNative::get_classic_shot_looks);
	ClassDB::bind_method(D_METHOD("get_classic_shot_ids"), &BattleNative::get_classic_shot_ids);
	ClassDB::bind_method(D_METHOD("get_classic_shot_rays"), &BattleNative::get_classic_shot_rays);
	ClassDB::bind_method(D_METHOD("add_classic_lua_graph", "key", "parts", "links"), &BattleNative::add_classic_lua_graph);
	ClassDB::bind_method(D_METHOD("fire_classic_part", "part", "owner", "target", "at_unit"), &BattleNative::fire_classic_part);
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
	ClassDB::bind_method(D_METHOD("add_unit_type", "def"), &BattleNative::add_unit_type);
	ClassDB::bind_method(D_METHOD("set_area_burst_repeat", "type", "count", "interval"), &BattleNative::set_area_burst_repeat);
	ClassDB::bind_method(D_METHOD("begin", "seed"), &BattleNative::begin);
	ClassDB::bind_method(D_METHOD("deploy_reserve", "team", "leader", "pos", "facing", "troops", "form", "hold"), &BattleNative::deploy_reserve);
	ClassDB::bind_method(D_METHOD("add_squad", "team", "leader_type", "pos", "facing"), &BattleNative::add_squad);
	ClassDB::bind_method(D_METHOD("transform_unit", "unit", "type"), &BattleNative::transform_unit);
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
	ClassDB::bind_method(D_METHOD("set_gate_cells", "cells", "teams"), &BattleNative::set_gate_cells);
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

void BattleNative::set_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
		const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects) {
	int n = w * h;
	std::vector<int> hs(n), mc(n);
	std::vector<uint8_t> wk(n);
	std::vector<uint32_t> fx(n);
	for (int i = 0; i < n; i++) {
		hs[i] = heights[i];
		mc[i] = move_cost[i];
		wk[i] = walk[i];
		fx[i] = (uint32_t)terrain_effects[i];
	}
	battle.set_map(w, h, hs, wk, mc, fx);
}

PackedInt32Array BattleNative::set_terrain_layers(const PackedInt32Array &ground, const PackedInt32Array &cover, const PackedInt32Array &cells) {
	auto numbers = [](const PackedInt32Array &a) {
		return a.is_empty() ? std::vector<int>() : std::vector<int>(a.ptr(), a.ptr() + a.size());
	};
	const auto selected = battle.set_terrain_layers(numbers(ground), numbers(cover), numbers(cells));
	PackedInt32Array result;
	result.resize(selected.size());
	if (!selected.empty()) std::copy(selected.begin(), selected.end(), result.ptrw());
	return result;
}

void BattleNative::add_zone_circle(float cx, float cy, float r, int effect_bit) {
	vx::Zone z;
	z.shape = 0;
	z.cx = cx;
	z.cy = cy;
	z.r = r;
	z.effect_bit = (uint32_t)effect_bit;
	battle.add_zone(z);
}

void BattleNative::add_zone_rect(int x0, int y0, int x1, int y1, int effect_bit) {
	vx::Zone z;
	z.shape = 1;
	z.x0 = x0;
	z.y0 = y0;
	z.x1 = x1;
	z.y1 = y1;
	z.effect_bit = (uint32_t)effect_bit;
	battle.add_zone(z);
}

void BattleNative::add_hazard(const Dictionary &h) {
	vx::Hazard z;
	const String shape = h.get("shape", "rect");
	z.shape = shape == "circle" ? vx::HAZARD_CIRCLE : (shape == "flow" ? vx::HAZARD_FLOW : vx::HAZARD_RECT);
	Vector2 c = h.get("center", Vector2());
	z.cx = c.x;
	z.cy = c.y;
	z.r = (float)(double)h.get("radius", 0.0);
	Rect2i r = h.get("rect", Rect2i());
	z.x0 = r.position.x;
	z.y0 = r.position.y;
	z.x1 = r.position.x + r.size.x - 1;
	z.y1 = r.position.y + r.size.y - 1;
	z.t0 = (int)h.get("t0", 0);
	z.t1 = (int)h.get("t1", 0);
	z.dps = (float)(double)h.get("dps", 0.0);
	Vector2 p = h.get("push", Vector2());
	z.push = vx::Vec2(p.x, p.y);
	z.hit_fly = (bool)h.get("hit_fly", false);
	// 流されている間の歩き（#818）："none"（既定）・"weaken"（walk_scale 倍に弱まる）・"carry"（自分で歩けない）。
	const String sweep = h.get("sweep", "none");
	z.sweep = sweep == "carry" ? vx::SWEEP_CARRY : (sweep == "weaken" ? vx::SWEEP_WEAKEN : vx::SWEEP_NONE);
	const float walk_scale = (float)(double)h.get("walk_scale", 0.3);
	z.walk_scale = std::isfinite(walk_scale) ? std::clamp(walk_scale, 0.0f, 1.0f) : 0.3f;
	// 流れ（#817）：道筋（マス単位の点）・前線の速さ（マス/秒）・幅（マス）・押す強さ（マス/秒）・前線が通った後に当たる秒数。
	if (z.shape == vx::HAZARD_FLOW) {
		const PackedVector2Array path = h.get("path", PackedVector2Array());
		for (int i = 0; i < path.size(); i++) {
			if (std::isfinite(path[i].x) && std::isfinite(path[i].y)) z.path.push_back(vx::Vec2(path[i].x, path[i].y));
		}
		const auto finite = [](float v) { return std::isfinite(v) ? v : 0.0f; };
		z.front_speed = finite((float)(double)h.get("front_speed", 0.0));
		z.width = std::max(0.0f, finite((float)(double)h.get("width", 1.0)));
		z.strength = finite((float)(double)h.get("strength", 0.0));
		z.tail = std::max(0.0f, finite((float)(double)h.get("tail", 0.0)));
	}
	battle.add_hazard(z);
}

void BattleNative::switch_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
		const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects, const PackedVector2Array &positions) {
	int n = w * h;
	std::vector<int> hs(n), mc(n);
	std::vector<uint8_t> wk(n);
	std::vector<uint32_t> fx(n);
	for (int i = 0; i < n; i++) {
		hs[i] = heights[i];
		mc[i] = move_cost[i];
		wk[i] = walk[i];
		fx[i] = (uint32_t)terrain_effects[i];
	}
	std::vector<vx::Vec2> ps(positions.size());
	for (int i = 0; i < positions.size(); i++) {
		ps[i] = vx::Vec2(positions[i].x, positions[i].y);
	}
	battle.switch_map(w, h, hs, wk, mc, fx, ps);
}

void BattleNative::set_cells(const PackedInt32Array &cells, const PackedInt32Array &heights, const PackedByteArray &walk,
		const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects) {
	int n = cells.size();
	std::vector<int> cs(n), hs(n), mc(n);
	std::vector<uint8_t> wk(n);
	std::vector<uint32_t> fx(n);
	for (int i = 0; i < n; i++) {
		cs[i] = cells[i];
		hs[i] = heights[i];
		mc[i] = move_cost[i];
		wk[i] = walk[i];
		fx[i] = (uint32_t)terrain_effects[i];
	}
	battle.set_cells(cs, hs, wk, mc, fx);
}

// 新方式（BATTLE-VT-COMBAT.md §3・§6）："combat": "vt" と表 "vt"。無ければ旧方式（今の式）。
static vx::Rules::Vt read_vt_rules(const Dictionary &r) {
	vx::Rules::Vt v;
	v.enabled = String(r.get("combat", "")) == "vt";
	const Variant vt_value = r.get("vt", Variant());
	if (vt_value.get_type() != Variant::DICTIONARY) return v;
	const Dictionary vt = vt_value;
	const Variant rate_value = vt.get("consti_rate", Variant());
	if (rate_value.get_type() == Variant::ARRAY) {
		const Array rate = rate_value;
		// 段階 0（致死）と 10（無効）は別に扱うので、1〜9 の数だけ読む。
		for (int k = 1; k < (int)v.consti_rate.size() - 1 && k < rate.size(); k++) {
			const Variant value = rate[k];
			if (value.get_type() == Variant::INT || value.get_type() == Variant::FLOAT) v.consti_rate[k] = std::max(0.0f, (float)value);
		}
	}
	v.damage_min = (float)vt.get("damage_min", v.damage_min);
	v.damage_max = std::max(v.damage_min, (float)vt.get("damage_max", v.damage_max));
	v.lethal_damage = (float)vt.get("lethal_damage", v.lethal_damage);
	v.btl_min_damage = (float)vt.get("btl_min_damage", v.btl_min_damage);
	// 行動のゲージ（§2、段階②b）。境目は 1 以上、戻す範囲は min ≦ max、歩く速さの換算は 0 以上。
	const float border = (float)vt.get("action_border", v.action_border);
	if (std::isfinite(border)) v.action_border = std::max(1.0f, border);
	const float reset_min = (float)vt.get("action_reset_min", v.action_reset_min);
	const float reset_max = (float)vt.get("action_reset_max", v.action_reset_max);
	if (std::isfinite(reset_min) && std::isfinite(reset_max)) {
		v.action_reset_min = std::min(reset_min, reset_max);
		v.action_reset_max = std::max(reset_min, reset_max);
	}
	const float move_scale = (float)vt.get("move_scale", v.move_scale);
	if (std::isfinite(move_scale)) v.move_scale = std::max(0.0f, move_scale);
	// 状態異常（§5、段階④）。数でない値は既定のまま。満タンは 1 以上、下限は 0 以下、戻りは 0 以上、範囲は min ≦ max。
	const auto number = [&vt](const char *key, float fallback) {
		const Variant value = vt.get(key, Variant());
		const bool ok = value.get_type() == Variant::INT || value.get_type() == Variant::FLOAT;
		return ok && std::isfinite((float)value) ? (float)value : fallback;
	};
	v.status_hp = std::max(1.0f, number("status_hp", v.status_hp));
	v.status_floor = std::min(0.0f, number("status_floor", v.status_floor));
	v.status_recover = std::max(0.0f, number("status_recover", v.status_recover));
	const float s_min = number("damage_min2", v.status_min), s_max = number("damage_max2", v.status_max);
	v.status_min = std::min(s_min, s_max);
	v.status_max = std::max(s_min, s_max);
	const float g_min = number("status_guard_min", v.status_guard_min), g_max = number("status_guard_max", v.status_guard_max);
	v.status_guard_min = std::min(g_min, g_max);
	v.status_guard_max = std::max(g_min, g_max);
	v.death_threshold = number("death_threshold", v.death_threshold);
	// 原作式の技の状態異常（#1894）：行動の回ごとの戻り、幻覚・混乱の確率%。
	v.status_recover_action = std::max(0.0f, number("status_recover_action", v.status_recover_action));
	v.illusion_miss = (int)std::clamp(number("illusion_miss", (float)v.illusion_miss), 0.0f, 100.0f);
	v.confusion_miss = (int)std::clamp(number("confusion_miss", (float)v.confusion_miss), 0.0f, 100.0f);
	v.poison_per = std::clamp(number("poison_per", v.poison_per), 0.0f, 100.0f);
	const Variant status_rate_value = vt.get("status_rate", Variant());
	if (status_rate_value.get_type() == Variant::ARRAY) {
		const Array rate = status_rate_value;
		// 段階 10（無効）は掛からないので、0〜9 の数だけ読む。
		for (int k = 0; k < (int)v.status_rate.size() - 1 && k < rate.size(); k++) {
			const Variant value = rate[k];
			if (value.get_type() == Variant::INT || value.get_type() == Variant::FLOAT) v.status_rate[k] = std::max(0.0f, (float)value);
		}
	}
	// 状態 → 効果の番号。GDScript が効果の ID を番号にしてから "_status_effect_index" に入れる（-1 = 印だけ）。
	const Variant effect_value = vt.get("_status_effect_index", Variant());
	if (effect_value.get_type() == Variant::ARRAY || effect_value.get_type() == Variant::PACKED_INT32_ARRAY) {
		const Array index = effect_value;
		for (int k = 0; k < vx::VT_STATUS_COUNT && k < index.size(); k++) {
			const Variant value = index[k];
			if (value.get_type() == Variant::INT) v.status_effect[k] = std::max(-1, (int)value);
		}
	}
	return v;
}

void BattleNative::set_rules(const Dictionary &r) {
	vx::Rules x;
	x.tick_rate = (int)r.get("tick_rate", 30);
	x.max_step = (int)r.get("max_step", 6);
	x.uphill_cost = (int)r.get("uphill_cost", 2);
	x.uphill_speed = (float)r.get("uphill_speed", 0.7);
	x.downhill_speed = (float)r.get("downhill_speed", 1.1);
	x.melee_max_height_diff = (int)r.get("melee_max_height_diff", 16);
	x.high_ground_damage_per_step = (float)r.get("high_ground_damage_per_step", 0.012);
	x.high_ground_damage_max_steps = (int)r.get("high_ground_damage_max_steps", 25);
	x.ranged_range_per_step = (float)r.get("ranged_range_per_step", 0.06);
	x.damage_random = (float)r.get("damage_random", 0.1);
	x.retarget_interval_ticks = (int)r.get("retarget_interval_ticks", 10);
	x.engage_radius = (float)r.get("engage_radius", 5.0);
	x.time_limit_ticks = (int)((double)r.get("time_limit_sec", 300) * (double)x.tick_rate);
	x.vt = read_vt_rules(r);
	battle.set_rules(x);
}

void BattleNative::set_vt_rules(const Dictionary &r) {
	battle.set_vt_rules(read_vt_rules(r));
}

int BattleNative::add_unit_type(const Dictionary &t) {
	vx::UnitType u;
	u.hp = (float)t.get("hp", 1);
	u.atk = (float)t.get("atk", 1);
	u.def = (float)t.get("def", 0);
	u.reach = (float)t.get("range", 0.3);
	u.cooldown = (float)t.get("cooldown", 1);
	u.speed = (float)t.get("speed", 1);
	u.radius = (float)t.get("radius", 0.5);
	// 押し合いの半径（#1990、原作 radius_press）。0.05〜4 マスの数だけ使う。無ければ 0（radius を使う）。
	const Variant press_value = t.get("radius_press", Variant());
	if (press_value.get_type() == Variant::FLOAT || press_value.get_type() == Variant::INT) {
		const double press = press_value;
		if (std::isfinite(press) && press >= 0.05 && press <= 4.0) u.press_radius = (float)press;
	}
	// HP が減ると逃げる（#1992、原作 brave）。retreat_hp_pct は 1〜90（%）、retreat_speed は 0.1〜10 倍（既定 2）。
	const Variant retreat_value = t.get("retreat_hp_pct", Variant());
	if (retreat_value.get_type() == Variant::FLOAT || retreat_value.get_type() == Variant::INT) {
		const double pct = retreat_value;
		if (std::isfinite(pct) && pct >= 1.0 && pct <= 90.0) u.retreat_at = (float)(pct / 100.0);
	}
	const Variant retreat_speed_value = t.get("retreat_speed", Variant());
	if (retreat_speed_value.get_type() == Variant::FLOAT || retreat_speed_value.get_type() == Variant::INT) {
		const double speed = retreat_speed_value;
		if (std::isfinite(speed) && speed >= 0.1 && speed <= 10.0) u.retreat_speed = (float)speed;
	}
	u.ranged = (bool)t.get("ranged", false);
	u.friendly_fire = std::clamp((int)t.get("friendly_fire", 0), 0, 2);   // 0=味方に当たらない 1=味方の建物だけ 2=兵も建物も
	u.fly = String(t.get("move", "foot")) == "fly";
	const int summon_max = (int)t.get("summon_max", 0);   // 0・書いていない＝既定の 12（兵種の欄の決まり）
	// 動き方の欄（#1813、原作の def と同じ名前、px）。数でなければ書いていない扱い（型の既定）。classic の部隊だけが使う。
	const auto move_px = [&t](const char *key, float fallback) {
		const Variant value = t.get(key, Variant());
		if (value.get_type() != Variant::INT && value.get_type() != Variant::FLOAT) return fallback;
		const double px = (double)value;
		return std::isfinite(px) ? (float)std::clamp(px, 0.0, 100000.0) : fallback;
	};
	u.move_tuning.attack_range = move_px("attack_range", -1.0f);
	u.move_tuning.escape_range = move_px("escape_range", -1.0f);
	u.move_tuning.escape_run = move_px("escape_run", -1.0f);
	u.move_tuning.wake_range = move_px("wake_range", 0.0f);
	u.classic_summon_max = summon_max > 0 ? std::min(summon_max, 1000) : 12;
	const Variant strike_value = t.get("fixed_strike", Variant());
	if (strike_value.get_type() == Variant::DICTIONARY) {
		const Dictionary strike = strike_value;
		const float duration = (float)strike.get("duration", 0);
		const float start = (float)strike.get("hit_start", 0);
		const float end = (float)strike.get("hit_end", 0);
		const float radius = (float)strike.get("radius", 0.3);
		if (duration > 0 && duration <= 60 && start >= 0 && start <= end && end <= duration &&
				std::isfinite(radius) && radius > 0) {
			u.fixed_strike = { duration, start, end, radius };
			const Variant lunge_value = strike.get("lunge", Variant());
			if (!u.ranged && !u.fly && lunge_value.get_type() == Variant::DICTIONARY) {
				const Dictionary lunge = lunge_value;
				const double distance = lunge.get("distance", -1.0);
				const double move_start = lunge.get("start", -1.0);
				const double move_end = lunge.get("end", -1.0);
				const double hit_start = strike.get("hit_start", 0.0);
				if (distance > 0.0 && distance <= 3.0 && move_start >= 0.0 &&
						move_end > move_start && move_end <= hit_start) {
					u.fixed_strike.lunge_distance = (float)distance;
					u.fixed_strike.lunge_start = move_start;
					u.fixed_strike.lunge_end = move_end;
					u.fixed_strike.lunge_hit_start = hit_start;
					u.fixed_strike.lunge_hit_end = (double)strike.get("hit_end", 0.0);
				}
			}
		}
	}
	const Variant homing_value = t.get("homing_shot", Variant());
	if (u.ranged && homing_value.get_type() == Variant::DICTIONARY) {
		const Dictionary homing = homing_value;
		const float speed = (float)homing.get("speed", 0);
		const float distance = (float)homing.get("distance", 0);
		if (speed >= 0.1f && speed <= 120.0f && distance >= 0.1f && distance <= 120.0f) {
			u.homing = { speed, distance };
			const Variant splash_value = t.get("impact_splash", Variant());
			if (splash_value.get_type() == Variant::DICTIONARY) {
				const Dictionary splash = splash_value;
				const Variant radius_value = splash.get("radius", Variant());
				const Variant factor_value = splash.get("factor", Variant());
				if ((radius_value.get_type() == Variant::FLOAT || radius_value.get_type() == Variant::INT) &&
						(factor_value.get_type() == Variant::FLOAT || factor_value.get_type() == Variant::INT)) {
					const float radius = (float)radius_value, factor = (float)factor_value;
					if (radius >= 0.05f && radius <= 8.0f && factor >= 0.01f && factor <= 2.0f) {
						u.homing.impact_radius = radius;
						u.homing.impact_factor = factor;
					}
				}
			}
		}
	}
	const Variant child_value = t.get("homing_child", Variant());
	if (u.homing.speed > 0 && child_value.get_type() == Variant::DICTIONARY) {
		const Dictionary child = child_value;
		const float speed = (float)child.get("speed", 0);
		const float distance = (float)child.get("distance", 0);
		const float power = (float)child.get("power", 0);
		const double interval = (double)child.get("interval", 0);
		if (speed >= 0.1f && speed <= 120.0f && distance >= 0.1f && distance <= 120.0f
				&& power >= 0.05f && power <= 2.0f && interval >= 0.1 && interval <= 10.0) {
			u.homing_child = {speed, distance};
			u.homing_child_next_profile = (int)child.get("next_profile", -1);
			u.homing_child_power = power;
			u.homing_child_interval = interval;
			const float radius = (float)child.get("splash_radius", 0);
			const float factor = (float)child.get("splash_factor", 0);
			if (radius >= 0.05f && radius <= 8.0f && factor >= 0.01f && factor <= 2.0f) {
				u.homing_child.impact_radius = radius;
				u.homing_child.impact_factor = factor;
			}
		}
	}
	const auto read_children = [](const Dictionary &config) -> vx::TerminalHomingChildren {
		const Variant value = config.get("projectiles", Variant());
		const String mode = config.get("mode", "ordered");
		const float power = (float)config.get("power", 0);
		if (value.get_type() != Variant::ARRAY || !(power >= 0.05f && power <= 2.0f)
				|| (mode != "ordered" && mode != "random" && mode != "together")) return {};
		const Array projectiles = value;
		if (projectiles.is_empty() || projectiles.size() > vx::HOMING_CHILD_OPTIONS) return {};
		vx::TerminalHomingChildren group;
		group.power = power;
		group.mode = mode == "random" ? vx::CHILD_RANDOM : (mode == "together" ? vx::CHILD_TOGETHER : vx::CHILD_ORDERED);
		for (int slot = 0; slot < projectiles.size(); ++slot) {
			if (projectiles[slot].get_type() != Variant::DICTIONARY) return {};
			const Dictionary entry = projectiles[slot];
			const float speed = (float)entry.get("speed", 0);
			const float distance = (float)entry.get("distance", 0);
			if (!(speed >= 0.1f && speed <= 120.0f && distance >= 0.1f && distance <= 120.0f)) return {};
			vx::HomingDef homing{speed, distance};
			const float radius = (float)entry.get("splash_radius", 0);
			const float factor = (float)entry.get("splash_factor", 0);
			if (radius >= 0.05f && radius <= 8.0f && factor >= 0.01f && factor <= 2.0f) {
				homing.impact_radius = radius;
				homing.impact_factor = factor;
			}
			group.options.push_back({homing, -1, (int)entry.get("next_profile", -1)});
		}
		return group;
	};
	const Variant flight_value = t.get("homing_children", Variant());
	if (u.homing.speed > 0 && flight_value.get_type() == Variant::DICTIONARY) {
		const Dictionary config = flight_value;
		const double interval = (double)config.get("interval", 0.0);
		if (interval >= 0.1 && interval <= 10) {
			auto group = read_children(config);
			if (!group.options.empty()) {
				u.homing_child_options = std::move(group.options);
				u.homing_child_interval = interval;
				u.homing_child_power = group.power;
				u.homing_child_mode = group.mode;
			}
		}
	}
	const Variant terminal_value = t.get("homing_terminal_children", Variant());
	if (u.homing.speed > 0 && terminal_value.get_type() == Variant::DICTIONARY) {
		const Dictionary groups = terminal_value;
		const char *keys[] = {"impact", "range_end"};
		for (int channel = 0; channel < 2; ++channel) {
			const Variant config = groups.get(keys[channel], Variant());
			if (config.get_type() == Variant::DICTIONARY) u.terminal_children[channel] = read_children(config);
		}
	}
	const Variant piercing_value = t.get("piercing_shot", Variant());
	if (u.ranged && piercing_value.get_type() == Variant::DICTIONARY) {
		const Dictionary piercing = piercing_value;
		const float speed = (float)piercing.get("speed", 0);
		const float distance = (float)piercing.get("distance", 0);
		const Variant limit = piercing.get("max_hits", 3);
		if (limit.get_type() == Variant::INT || limit.get_type() == Variant::FLOAT) {
			const double max_hits = (double)limit;
			if (speed >= 0.1f && speed <= 120.0f && distance >= 0.1f && distance <= 120.0f &&
					max_hits >= 1 && max_hits <= vx::PIERCING_SHOT_MAX_HITS && max_hits == std::floor(max_hits)) {
				u.piercing = {speed, distance, (int)max_hits};
				const Variant rehit = piercing.get("rehit_distance", 0.0);
				if ((rehit.get_type() == Variant::INT || rehit.get_type() == Variant::FLOAT) &&
						(double)rehit >= 0.05 && (double)rehit <= 20.0) {
					u.piercing.rehit_distance = (double)rehit;
				}
			}
		}
	}
	const Variant beam_value = t.get("instant_beam", Variant());
	if (u.ranged && beam_value.get_type() == Variant::DICTIONARY && u.reach >= 0.05f && u.reach <= 20.0f) {
		const Dictionary beam = beam_value;
		const float width = (float)beam.get("width", 0);
		const float forward = (float)beam.get("forward", 0);
		const float side = (float)beam.get("side", 0);
		if (width >= 0.05f && width <= 8.0f && std::abs(forward) <= 4.0f && std::abs(side) <= 4.0f) {
			u.instant_beam = {width, forward, side};
		}
	}
	const Variant ricochet_value = t.get("ricochet_shot", Variant());
	if (u.ranged && ricochet_value.get_type() == Variant::DICTIONARY) {
		const Dictionary ricochet = ricochet_value;
		const float speed = (float)ricochet.get("speed", 0);
		const float distance = (float)ricochet.get("distance", 0);
		const Variant limit = ricochet.get("max_bounces", 2);
		if (limit.get_type() == Variant::INT || limit.get_type() == Variant::FLOAT) {
			const double bounces = (double)limit;
			if (speed >= 0.1f && speed <= 120.0f && distance >= 0.1f && distance <= 120.0f &&
					bounces >= 0 && bounces <= vx::RICOCHET_SHOT_MAX_BOUNCES && bounces == std::floor(bounces)) {
				u.ricochet = {speed, distance, (int)bounces};
			}
		}
	}
	const Variant chain_value = t.get("chain_shot", Variant());
	if (u.ranged && chain_value.get_type() == Variant::DICTIONARY) {
		const Dictionary chain = chain_value;
		const float speed = (float)chain.get("speed", 0);
		const float distance = (float)chain.get("distance", 0);
		const float hop_range = (float)chain.get("hop_range", 0);
		const Variant limit = chain.get("max_hops", 2);
		if (limit.get_type() == Variant::INT || limit.get_type() == Variant::FLOAT) {
			const double hops = (double)limit;
			if (speed >= 0.1f && speed <= 120.0f && distance >= 0.1f && distance <= 120.0f &&
					hop_range >= 0.05f && hop_range <= 20.0f && hop_range <= distance &&
					hops >= 0 && hops <= vx::CHAIN_SHOT_MAX_HOPS && hops == std::floor(hops)) {
				u.chain = {speed, distance, hop_range, (int)hops};
			}
		}
	}
	const bool has_projectile = u.homing.speed > 0 || u.piercing.speed > 0 || u.ricochet.speed > 0 || u.chain.speed > 0;
	const Variant launch_particles = t.get("record_projectile_launch", Variant());
	u.record_projectile_launch = has_projectile && launch_particles.get_type() == Variant::BOOL && (bool)launch_particles;
	const Variant muzzle_value = t.get("projectile_muzzle", Variant());
	if (has_projectile && muzzle_value.get_type() == Variant::DICTIONARY) {
		const Dictionary muzzle = muzzle_value;
		const Variant bone = muzzle.get("bone", Variant());
		const auto finite_number = [](const Variant &value) {
			return (value.get_type() == Variant::INT || value.get_type() == Variant::FLOAT)
					&& std::isfinite((double)value);
		};
		u.projectile_muzzle = bone.get_type() == Variant::STRING && !String(bone).strip_edges().is_empty()
				&& finite_number(muzzle.get("offset_x", Variant())) && finite_number(muzzle.get("offset_y", Variant()));
	}
	const Variant volley_value = t.get("projectile_volley", Variant());
	if (has_projectile && volley_value.get_type() == Variant::DICTIONARY) {
		const Dictionary volley = volley_value;
		const double windup = (double)volley.get("windup", 0.0);
		const Variant interval_value = volley.get("shot_interval", 0.1);
		const double interval = (interval_value.get_type() == Variant::INT || interval_value.get_type() == Variant::FLOAT)
				? (double)interval_value : -1;
		const double recovery = (double)volley.get("recovery", 0.0);
		const Variant count = volley.get("shot_count", 1);
		if (count.get_type() == Variant::INT || count.get_type() == Variant::FLOAT) {
			const double shots = (double)count;
			if (windup >= 0 && windup <= 10 && interval >= 0 && interval <= 5 &&
					recovery >= 0 && recovery <= 10 && shots >= 1 && shots <= vx::PROJECTILE_VOLLEY_MAX_SHOTS &&
					shots == std::floor(shots)) {
				const Variant fan = volley.get("fan_degrees", 0.0);
				const bool supports_fan = u.homing.speed <= 0 && (u.piercing.speed > 0 || u.ricochet.speed > 0);
				double degrees = 0;
				if (supports_fan && (fan.get_type() == Variant::INT || fan.get_type() == Variant::FLOAT) &&
						(double)fan >= 0 && (double)fan <= vx::PROJECTILE_VOLLEY_MAX_FAN_DEGREES) {
					degrees = (double)fan;
				}
				const Variant random = volley.get("fan_random", false);
				const bool random_fan = degrees > 0 && random.get_type() == Variant::BOOL && (bool)random;
				auto move_rate = [&volley](const char *key, float fallback) {
					const Variant move = volley.get(key, fallback);
					if ((move.get_type() == Variant::INT || move.get_type() == Variant::FLOAT) &&
							(double)move >= 0 && (double)move <= 100) {
						return (float)move;
					}
					return fallback;
				};
				const Variant step = volley.get("launch_step", 0.0);
				float launch_step = 0;
				if ((step.get_type() == Variant::INT || step.get_type() == Variant::FLOAT) &&
						(double)step >= -vx::PROJECTILE_VOLLEY_MAX_LAUNCH_STEP &&
						(double)step <= vx::PROJECTILE_VOLLEY_MAX_LAUNCH_STEP) {
					launch_step = (float)step;
				}
				u.projectile_volley = {windup, interval, recovery, (int)shots, degrees, random_fan,
					move_rate("move_percent", 0.0f), launch_step,
					move_rate("windup_move_percent", -1.0f), move_rate("recovery_move_percent", -1.0f)};
			}
		}
	}
	const Variant area_value = t.get("area_burst", Variant());
	if (u.ranged && area_value.get_type() == Variant::DICTIONARY) {
		const Dictionary area = area_value;
		const float radius = (float)area.get("radius", 0);
		const double windup = (double)area.get("windup", 0);
		if (radius > 0 && radius <= 8 && windup > 0 && windup <= 10) {
			u.area_burst = { radius, windup };
			const Variant arc = area.get("arc_height", 0.0);
			if ((arc.get_type() == Variant::INT || arc.get_type() == Variant::FLOAT) &&
					(double)arc >= 1.0 && (double)arc <= 64.0) {
				u.area_burst.arc_height = (float)arc;
				const Variant drop = area.get("arc_drop", false);
				u.area_burst.arc_drop = drop.get_type() == Variant::BOOL && (bool)drop;
			}
		}
	}
	const auto read_field = [](const Variant &value) -> vx::GroundFieldDef {
		if (value.get_type() != Variant::DICTIONARY) return {};
		const Dictionary field = value;
		const float radius = (float)field.get("radius", 0);
		const double duration = (double)field.get("duration", 0);
		const double interval = (double)field.get("interval", 0);
		const float atk_factor = (float)field.get("atk_factor", 1.0);
		if (radius >= 0.25f && radius <= 8.0f && duration >= 0.1 && duration <= 20.0 &&
				interval >= 0.1 && interval <= 5.0 && interval <= duration && atk_factor >= 0.05f && atk_factor <= 10.0f) {
			return {radius, duration, interval, atk_factor, (int)field.get("next_profile", -1)};
		}
		return {};
	};
	if (u.ranged) {
		const Variant raw_field = t.get("ground_field", Variant());
		u.ground_field = read_field(raw_field);
		if (u.ground_field.duration > 0) {
			const Dictionary field = raw_field;
			const Variant orbit_radius = field.get("orbit_radius", 0);
			const Variant orbit_period = field.get("orbit_period", 0);
			if ((orbit_radius.get_type() == Variant::INT || orbit_radius.get_type() == Variant::FLOAT) &&
					(orbit_period.get_type() == Variant::INT || orbit_period.get_type() == Variant::FLOAT) &&
					(double)orbit_radius >= 0.5 && (double)orbit_radius <= 12 &&
					(double)orbit_period >= 0.2 && (double)orbit_period <= 10) {
				u.ground_field.orbit_radius = (float)orbit_radius;
				u.ground_field.orbit_period = (double)orbit_period;
			}
		}
	}
	const double impact_delay = (double)t.get("impact_field_delay", 0);
	if (u.homing.speed > 0 && impact_delay >= 0 && impact_delay <= 10) {
		u.impact_field = read_field(t.get("impact_field", Variant()));
		u.impact_field_delay = impact_delay;
		u.impact_field_on_range_end = String(t.get("impact_field_trigger", "hit")) == "range_end";
	}
	const double range_end_delay = (double)t.get("range_end_field_delay", 0);
	if (u.homing.speed > 0 && range_end_delay >= 0 && range_end_delay <= 10) {
		u.range_end_field = read_field(t.get("range_end_field", Variant()));
		u.range_end_field_delay = range_end_delay;
	}
	const double flight_interval = (double)t.get("flight_field_interval", 0);
	if (u.homing.speed > 0 && flight_interval >= 0.1 && flight_interval <= 10) {
		u.flight_field = read_field(t.get("flight_field", Variant()));
		u.flight_field_interval = flight_interval;
	}
	const Variant field_options_value = t.get("field_options", Variant());
	if (u.homing.speed > 0 && field_options_value.get_type() == Variant::DICTIONARY) {
		const Dictionary groups = field_options_value;
		const char *keys[] = {"impact", "range_end", "flight"};
		for (int channel = 0; channel < 3; ++channel) {
			const Variant value = groups.get(keys[channel], Variant());
			if (value.get_type() != Variant::DICTIONARY) continue;
			const Dictionary config = value;
			const Variant fields = config.get("fields", Variant());
			const double time = config.get("time", -1.0);
			const String mode = config.get("mode", "ordered");
			if (fields.get_type() != Variant::ARRAY || !(time >= (channel == 2 ? 0.1 : 0) && time <= 10)
					|| (mode != "ordered" && mode != "random" && mode != "together")) continue;
			const Array list = fields;
			if (list.is_empty() || list.size() > vx::HOMING_CHILD_OPTIONS) continue;
			vx::GroundFieldGroup group;
			group.time = time;
			group.mode = mode == "random" ? vx::CHILD_RANDOM : (mode == "together" ? vx::CHILD_TOGETHER : vx::CHILD_ORDERED);
			for (int slot = 0; slot < list.size(); ++slot) {
				const vx::GroundFieldDef def = read_field(list[slot]);
				if (def.radius <= 0) break;
				group.options.push_back({def});
			}
			if ((int)group.options.size() == list.size()) u.field_groups[channel] = std::move(group);
		}
	}
	const Variant mixed_value = t.get("homing_mixed", Variant());
	if (u.homing.speed > 0 && mixed_value.get_type() == Variant::DICTIONARY) {
		const Dictionary groups = mixed_value;
		const char *keys[] = {"impact", "range_end", "flight"};
		for (int channel = 0; channel < 3; ++channel) {
			const Variant value = groups.get(keys[channel], Variant());
			if (value.get_type() != Variant::DICTIONARY) continue;
			const Dictionary config = value;
			const Variant order_value = config.get("order", Variant());
			const String mode = config.get("mode", "ordered");
			if (order_value.get_type() != Variant::ARRAY ||
					(mode != "ordered" && mode != "random" && mode != "together")) continue;
			const Array order = order_value;
			if (order.is_empty() || order.size() > vx::HOMING_CHILD_OPTIONS) continue;
			vx::MixedHomingGroup &group = u.mixed_homing[channel];
			group.interval = (double)config.get("interval", 0.0);
			group.mode = mode == "random" ? vx::CHILD_RANDOM : (mode == "together" ? vx::CHILD_TOGETHER : vx::CHILD_ORDERED);
			for (int index = 0; index < order.size(); ++index) {
				if (order[index].get_type() != Variant::INT) break;
				const int64_t entry = order[index];
				if (entry == 0 || entry < -vx::HOMING_CHILD_OPTIONS || entry > vx::HOMING_CHILD_OPTIONS) break;
				group.order.push_back((int)entry);
			}
			if ((int)group.order.size() != order.size() || !u.valid_mixed_homing(channel)) group = {};
		}
	}
	const auto read_chain = [&](const Variant &value) {
		if (value.get_type() != Variant::ARRAY) return false;
		const Array profiles = value;
		if (profiles.is_empty() || profiles.size() > vx::HOMING_CHAIN_PROFILE_LIMIT) return false;
		const char *keys[] = {"impact", "range_end", "flight"};
		for (int index = 0; index < profiles.size(); ++index) {
			if (profiles[index].get_type() != Variant::DICTIONARY) return false;
			const Dictionary profile_def = profiles[index];
			vx::HomingChainProfile profile;
			for (int channel = 0; channel < 3; ++channel) {
				const Variant raw = profile_def.get(keys[channel], Variant());
				if (raw.get_type() == Variant::NIL) continue;
				if (raw.get_type() != Variant::ARRAY) return false;
				const Array groups = raw;
				if (groups.size() > 2) return false;
				for (int g = 0; g < groups.size(); ++g) {
					if (groups[g].get_type() != Variant::DICTIONARY) return false;
					const Dictionary config = groups[g];
					const String mode = config.get("mode", "ordered");
					if (mode != "ordered" && mode != "random" && mode != "together") return false;
					vx::HomingChainGroup group;
					group.mode = mode == "random" ? vx::CHILD_RANDOM : (mode == "together" ? vx::CHILD_TOGETHER : vx::CHILD_ORDERED);
					group.interval = (double)config.get("interval", 0.0);
					const Variant choices = config.get("options", Variant());
					if (choices.get_type() != Variant::ARRAY) return false;
					const Array options = choices;
					if (options.is_empty() || options.size() > vx::HOMING_CHILD_OPTIONS) return false;
					for (int o = 0; o < options.size(); ++o) {
						if (options[o].get_type() != Variant::DICTIONARY || u.chain_options.size() >= vx::HOMING_CHAIN_OPTION_LIMIT) return false;
						const Dictionary item = options[o];
						vx::HomingChainOption option;
						if (item.has("field")) {
							option.field = read_field(item.get("field", Variant()));
							option.delay = (double)item.get("delay", 0.0);
							if (option.field.radius <= 0) return false;
						} else {
							Dictionary one;
							Array projectiles;
							projectiles.push_back(item.get("projectile", Variant()));
							one["projectiles"] = projectiles;
							one["power"] = item.get("power", 0.5);
							const auto child = read_children(one);
							if (child.options.empty()) return false;
							option.homing = child.options[0].homing;
							option.next_profile = child.options[0].next_profile;
							option.power = child.power;
						}
						group.options.push_back((int)u.chain_options.size());
						u.chain_options.push_back(option);
					}
					profile.groups[channel].push_back(std::move(group));
				}
			}
			u.chain_profiles.push_back(std::move(profile));
		}
		return true;
	};
	if (!read_chain(t.get("homing_chain_profiles", Variant())) || !u.valid_homing_chain()) {
		u.chain_profiles.clear();
		u.chain_options.clear();
		u.homing_child_next_profile = -1;
		u.ground_field.next_profile = u.impact_field.next_profile = -1;
		u.range_end_field.next_profile = u.flight_field.next_profile = -1;
		for (auto &group : u.field_groups) {
			for (auto &option : group.options) option.def.next_profile = -1;
		}
		for (auto &option : u.homing_child_options) option.next_profile = -1;
		for (auto &group : u.terminal_children) {
			for (auto &option : group.options) option.next_profile = -1;
		}
	}
	const Variant heal_value = t.get("ally_heal", Variant());
	if (u.ranged && heal_value.get_type() == Variant::DICTIONARY) {
		const Dictionary heal = heal_value;
		const Variant amount = heal.get("amount", 0);
		if (amount.get_type() == Variant::INT || amount.get_type() == Variant::FLOAT) {
			const double hp = (double)amount;
			if (hp >= 1 && hp <= 10000) {
				u.ally_heal_amount = (float)hp;
			}
		}
	}
	const Variant summon_value = t.get("summon_wave", Variant());
	if (u.ranged && summon_value.get_type() == Variant::DICTIONARY) {
		const Dictionary summon = summon_value;
		const int child = (int)summon.get("unit_type", -1);
		const int count = (int)summon.get("count", 0);
		const int cap = (int)summon.get("alive_cap", 0);
		const double windup = (double)summon.get("windup", 0);
		if (child >= 0 && count >= 1 && count <= 12 && cap >= 1 && cap <= 24 && windup > 0 && windup <= 10) {
			u.summon_wave = { child, count, cap, windup };
			u.summon_wave.deferred = (bool)summon.get("deferred", false);   // 召喚 SA
		}
	}
	return battle.add_unit_type(u);
}

bool BattleNative::set_area_burst_repeat(int type, int count, double interval) {
	return battle.set_area_burst_repeat(type, count, interval);
}

void BattleNative::begin(int64_t seed) { battle.begin((uint64_t)seed); }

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

// 辞書の値を整数の並びに直す（PackedInt32Array か整数の Array）。
static std::vector<int> dict_ints(const Variant &value) {
	std::vector<int> out;
	if (value.get_type() == Variant::PACKED_INT32_ARRAY) {
		const PackedInt32Array ids = value;
		for (int64_t i = 0; i < ids.size(); i++) out.push_back(ids[i]);
	} else if (value.get_type() == Variant::ARRAY) {
		const Array ids = value;
		for (int64_t i = 0; i < ids.size(); i++) {
			// 整数で、int に収まるものだけ受ける。それ以外は「誰も当てはまらない」印 -2 にする。
			const Variant &v = ids[i];
			const int64_t n = v.get_type() == Variant::INT ? (int64_t)v : INT64_MIN;
			out.push_back(n >= INT32_MIN && n <= INT32_MAX ? (int)n : -2);
		}
	}
	return out;
}

// GDScript が番号に直した対象選びの辞書を、C++ の形に読む。roles は印の和か役割の番号の配列。
static vx::TargetSpec target_spec_from(const Dictionary &d) {
	vx::TargetSpec spec;
	spec.base = (int)d.get("base", spec.base);
	spec.base_ref = (int)d.get("base_ref", d.get("base_person", d.get("base_mark", spec.base_ref)));
	spec.shape = (int)d.get("shape", spec.shape);
	spec.area = (int)d.get("area", spec.area);
	spec.radius = (float)(double)d.get("radius", spec.radius);
	spec.angle = (float)(double)d.get("angle", spec.angle);
	spec.length = (float)(double)d.get("length", spec.length);
	spec.width = (float)(double)d.get("width", spec.width);
	spec.side = (int)d.get("side", spec.side);
	if (d.has("roles")) {
		const Variant roles = d["roles"];
		if (roles.get_type() == Variant::INT) {
			spec.roles = (int)roles;
		} else {
			spec.roles = 0;
			for (int role : dict_ints(roles)) if (role > 0) spec.roles |= role;
		}
	}
	spec.include_self = (bool)d.get("include_self", spec.include_self);
	spec.skip_affected = (bool)d.get("skip_affected", spec.skip_affected);
	spec.persons = dict_ints(d.get("persons", Variant()));
	spec.types = dict_ints(d.get("unit_types", d.get("types", Variant())));
	spec.origins = dict_ints(d.get("origins", Variant()));
	spec.same_origin_of = (int)d.get("same_origin_of", spec.same_origin_of);
	spec.in_area = (int)d.get("in_area", spec.in_area);
	spec.with_status = (int)d.get("with_status", spec.with_status);
	spec.without_status = (int)d.get("without_status", spec.without_status);
	spec.hp_below = (float)(double)d.get("hp_below", spec.hp_below);
	spec.pick = (int)d.get("pick", spec.pick);
	spec.count = (int)d.get("count", spec.count);
	return spec;
}

int BattleNative::add_target_mark(int shape, Vector2 a, Vector2 b) {
	vx::TargetMark mark;
	mark.shape = shape;
	mark.point = vx::Vec2(a.x, a.y);
	if (!std::isfinite(a.x) || !std::isfinite(a.y) || !std::isfinite(b.x) || !std::isfinite(b.y)) return -1;
	if (std::fabs(a.x) > 1.0e6f || std::fabs(a.y) > 1.0e6f || std::fabs(b.x) > 1.0e6f || std::fabs(b.y) > 1.0e6f) return -1;
	if (shape == 1) {
		mark.x0 = (int)std::floor(a.x);
		mark.y0 = (int)std::floor(a.y);
		mark.x1 = (int)std::floor(b.x);
		mark.y1 = (int)std::floor(b.y);
	}
	return battle.add_target_mark(mark);
}

bool BattleNative::set_unit_type_target(int type, const Dictionary &spec) {
	return battle.set_unit_type_target(type, target_spec_from(spec));
}

bool BattleNative::set_unit_type_ally_buff(int type, int effect, int stacks, bool cast_when_missing, double first_delay) {
	vx::AllyBuffDef def;
	def.enabled = true;
	def.effect = effect;
	def.stacks = stacks;
	def.cast_when_missing = cast_when_missing;
	def.first_delay = (float)first_delay;
	return battle.set_unit_type_ally_buff(type, def);
}

bool BattleNative::set_unit_person(int unit, int person) {
	return battle.set_unit_person(unit, person);
}

PackedInt32Array BattleNative::select_units(int caster, const Dictionary &spec) {
	PackedInt32Array result;
	for (int id : battle.select_for_script(caster, target_spec_from(spec))) result.append(id);
	return result;
}

PackedFloat32Array BattleNative::get_buff_events() const {
	PackedFloat32Array result;
	for (const vx::Event &event : battle.events) {
		if (event.type == vx::EV_BUFF) {
			result.append((float)event.a);
			result.append((float)event.b);
			result.append(event.value);
			result.append((float)event.cast_profile);
		}
	}
	return result;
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

PackedFloat32Array BattleNative::get_fixed_strikes() const {
	PackedFloat32Array strikes;
	for (const vx::Unit &u : battle.units) {
		if (u.alive && u.strike.start_tick >= 0 && !u.strike.interrupted &&
				(!u.strike.lunge || battle.winner < 0)) {
			strikes.append((float)u.id);
			strikes.append(u.strike.point.x);
			strikes.append(u.strike.point.y);
			strikes.append((float)(battle.tick - u.strike.start_tick) / battle.tick_rate());
		}
	}
	return strikes;
}

PackedVector2Array BattleNative::get_homing_shots() const {
	const auto &shots = battle.homing_shots();
	PackedVector2Array positions;
	positions.resize(shots.size());
	Vector2 *out = positions.ptrw();
	for (size_t i = 0; i < shots.size(); i++) {
		out[i] = Vector2(shots[i].pos.x, shots[i].pos.y);
	}
	return positions;
}

PackedByteArray BattleNative::get_homing_shot_children() const {
	const auto &shots = battle.homing_shots();
	PackedByteArray children;
	children.resize(shots.size());
	uint8_t *out = children.ptrw();
	for (size_t i = 0; i < shots.size(); ++i) out[i] = shots[i].child_type >= 0;
	return children;
}

PackedInt32Array BattleNative::get_homing_child_slots() const {
	const auto &shots = battle.homing_shots();
	PackedInt32Array slots;
	slots.resize(shots.size());
	int32_t *out = slots.ptrw();
	for (size_t i = 0; i < shots.size(); ++i) out[i] = shots[i].child_slot;
	return slots;
}

PackedInt32Array BattleNative::get_homing_chain_slots() const {
	PackedInt32Array result;
	for (const vx::HomingShot &shot : battle.homing_shots()) result.push_back(shot.chain_option);
	return result;
}

bool BattleNative::set_unit_type_chain_effect(int type, int slot, int def) {
	return battle.set_unit_type_chain_effect(type, slot, def);
}

bool BattleNative::set_unit_type_homing_child_slot_effect(int type, int slot, int def) {
	return battle.set_unit_type_homing_child_slot_effect(type, slot, def);
}

bool BattleNative::set_unit_type_homing_child_effect(int type, int def) {
	return battle.set_unit_type_homing_child_effect(type, def);
}

// 現在位置と、発射時に固定した向きの4つで一件。
PackedFloat32Array BattleNative::get_piercing_shots() const {
	const auto &shots = battle.piercing_shots();
	PackedFloat32Array result;
	result.resize(shots.size() * 4);
	float *out = result.ptrw();
	for (const vx::PiercingShot &shot : shots) {
		const vx::Vec2 pos = shot.position();
		*out++ = pos.x;
		*out++ = pos.y;
		*out++ = shot.direction.x;
		*out++ = shot.direction.y;
	}
	return result;
}

// 使用者の番号、発射点と終点の各2座標、幅をひと組にして返す。
PackedFloat32Array BattleNative::get_instant_beams() const {
	const auto &beams = battle.instant_beams();
	PackedFloat32Array result;
	result.resize(beams.size() * 6);
	float *out = result.ptrw();
	for (const vx::InstantBeam &beam : beams) {
		const vx::Vec2 end = beam.origin + beam.direction * (float)beam.distance;
		*out++ = (float)beam.source;
		*out++ = beam.origin.x;
		*out++ = beam.origin.y;
		*out++ = end.x;
		*out++ = end.y;
		*out++ = beam.width;
	}
	return result;
}

// 編集画面の静止標的を戦闘と同じ接触式で確かめ、接触順に番号を返す。
PackedInt32Array BattleNative::preview_beam_hits(Vector2 origin, Vector2 end, float width,
		const PackedVector2Array &targets, float target_radius) const {
	PackedInt32Array result;
	const vx::Vec2 delta = {end.x - origin.x, end.y - origin.y};
	const double distance = std::sqrt(delta.length_sq());
	if (!std::isfinite(distance) || distance <= 0 || !std::isfinite(width) || width <= 0 ||
			!std::isfinite(target_radius) || target_radius < 0) {
		return result;
	}
	const vx::Vec2 direction = delta.normalized();
	const double radius = target_radius + width * 0.5;
	std::vector<std::pair<double, int>> contacts;
	for (int i = 0; i < targets.size(); i++) {
		const Vector2 point = targets[i];
		if (point.is_finite()) {
			const double contact = vx::projectile_contact(direction, origin.x, origin.y, 0, distance,
					{point.x, point.y}, radius);
			if (contact <= distance) {
				contacts.emplace_back(contact, i);
			}
		}
	}
	std::sort(contacts.begin(), contacts.end());
	for (const auto &entry : contacts) {
		result.append(entry.second);
	}
	return result;
}

// 現在位置と、外周で反転する現在の向きの4つで一件。
PackedFloat32Array BattleNative::get_ricochet_shots() const {
	const auto &shots = battle.ricochet_shots();
	PackedFloat32Array result;
	result.resize(shots.size() * 4);
	float *out = result.ptrw();
	for (const vx::RicochetShot &shot : shots) {
		*out++ = (float)shot.x;
		*out++ = (float)shot.y;
		*out++ = shot.direction.x;
		*out++ = shot.direction.y;
	}
	return result;
}

// 発射者、現在の対象、位置、連鎖の番号、現在の飛距離の残りで一件。
PackedFloat32Array BattleNative::get_chain_shots() const {
	const auto &shots = battle.chain_shots();
	PackedFloat32Array result;
	result.resize(shots.size() * 6);
	float *out = result.ptrw();
	for (const vx::ChainShot &shot : shots) {
		*out++ = (float)shot.source;
		*out++ = (float)shot.target;
		*out++ = shot.pos.x;
		*out++ = shot.pos.y;
		*out++ = (float)shot.hop_index;
		*out++ = shot.left;
	}
	return result;
}

// 発射者、固定した対象、開始刻み、次の発射、残弾、硬直の終わりで一件。
PackedInt32Array BattleNative::get_projectile_volleys() const {
	PackedInt32Array result;
	for (const vx::Unit &unit : battle.units) {
		const vx::ProjectileVolley &volley = unit.volley;
		if (!volley.active()) {
			continue;
		}
		result.append(unit.id);
		result.append(volley.target);
		result.append(volley.start_tick);
		result.append(volley.next_shot);
		result.append(volley.remaining);
		result.append(volley.recovery_end);
	}
	return result;
}

// 発射者、弾種、発射時の位置と向きの6つで一件。発射した順に返す。
PackedFloat32Array BattleNative::get_projectile_launches() const {
	const auto &launches = battle.projectile_launches();
	PackedFloat32Array result;
	result.resize(launches.size() * 6);
	float *out = result.ptrw();
	for (const vx::ProjectileLaunch &launch : launches) {
		*out++ = (float)launch.source;
		*out++ = (float)(int)launch.kind;
		*out++ = launch.position.x;
		*out++ = launch.position.y;
		*out++ = launch.facing.x;
		*out++ = launch.facing.y;
	}
	return result;
}

// 回復者、対象、上限を反映した実際の回復量の3つで一件。
PackedFloat32Array BattleNative::get_heal_events() const {
	PackedFloat32Array result;
	for (const vx::Event &event : battle.events) {
		if (event.type == vx::EV_HEAL) {
			result.append((float)event.a);
			result.append((float)event.b);
			result.append(event.value);
		}
	}
	return result;
}

// 発動者・地面に固定した中心・半径・経過秒の5つで一件。
PackedFloat32Array BattleNative::get_area_bursts() const {
	PackedFloat32Array circles;
	const int count = battle.area_burst_count();
	if (count == 0) {
		return circles;
	}
	circles.resize(count * 5);
	float *out = circles.ptrw();
	for (const vx::Unit &u : battle.units) {
		const vx::AreaBurstState &cast = u.area_burst;
		if (cast.start_tick >= 0) {
			*out++ = (float)u.id;
			*out++ = cast.center.x;
			*out++ = cast.center.y;
			*out++ = cast.radius;
			*out++ = (float)(battle.tick - cast.start_tick) / battle.tick_rate();
		}
	}
	return circles;
}

// 発射から着弾までのワールド座標。地面の高低を含めた弧を返す。
PackedVector3Array BattleNative::get_arc_shots() const {
	PackedVector3Array result;
	result.resize(battle.arc_shots().size());
	int i = 0;
	for (const vx::ArcShot &shot : battle.arc_shots()) {
		const float t = float(battle.tick - shot.start_tick) / float(shot.impact_tick - shot.start_tick);
		const vx::AreaBurstDef &arc = battle.arc_definition(shot);
		if (arc.arc_drop) {
			const float z = (float)shot.end_height + arc.arc_height * (1 - t);
			result.set(i++, Vector3(shot.landing.x, shot.landing.y, z));
			continue;
		}
		const vx::Vec2 pos = shot.origin + (shot.landing - shot.origin) * t;
		const float z = (float)shot.start_height * (1 - t) + (float)shot.end_height * t
				+ 4 * arc.arc_height * t * (1 - t);
		result.set(i++, Vector3(pos.x, pos.y, z));
	}
	return result;
}

// 固定した中心・半径・景観物へのダメージの4つで一件。
PackedFloat32Array BattleNative::get_area_impacts() const {
	const auto &impacts = battle.area_impacts();
	PackedFloat32Array result;
	result.resize(impacts.size() * 4);
	float *out = result.ptrw();
	for (const vx::AreaImpact &impact : impacts) {
		*out++ = impact.center.x;
		*out++ = impact.center.y;
		*out++ = impact.radius;
		*out++ = impact.damage;
	}
	return result;
}

// 追尾弾の着弾で出た円だけを、範囲の通知と同じ並びで返す。
PackedFloat32Array BattleNative::get_homing_impact_splashes() const {
	PackedFloat32Array result;
	for (const vx::AreaImpact &impact : battle.area_impacts()) {
		if (impact.homing_splash) {
			result.append(impact.center.x);
			result.append(impact.center.y);
			result.append(impact.radius);
			result.append(impact.damage);
		}
	}
	return result;
}

// 確定した範囲技だけを、術者・固定中心・半径の順で返す。
PackedFloat32Array BattleNative::get_area_burst_pulses() const {
	PackedFloat32Array result;
	for (const vx::AreaImpact &impact : battle.area_impacts()) {
		if (impact.area_caster < 0) {
			continue;
		}
		result.append((float)impact.area_caster);
		result.append(impact.center.x);
		result.append(impact.center.y);
		result.append(impact.radius);
	}
	return result;
}

// 設置者、現在の中心、半径、経過秒、設置時間、周期の7つで一件。
PackedFloat32Array BattleNative::get_ground_fields() const {
	const auto &fields = battle.ground_fields();
	PackedFloat32Array result;
	result.resize(fields.size() * 7);
	float *out = result.ptrw();
	int visible = 0;
	for (const vx::GroundField &field : fields) {
		if (!battle.ground_field_visible(field)) continue;
		++visible;
		*out++ = (float)field.source;
		*out++ = field.center.x;
		*out++ = field.center.y;
		*out++ = field.def.radius;
		*out++ = (float)(battle.tick - field.start_tick) / battle.tick_rate();
		*out++ = (float)field.def.duration;
		*out++ = (float)field.def.interval;
	}
	if (visible != (int)fields.size()) result.resize(visible * 7);
	return result;
}

// 番号ごとの呼び出し元。始めからいた兵は -1。
// 原作式の技で呼ばれたユニットの強さ（%、#1583）。ユニットの番号の順。原作式の召喚でないユニットは −1。
PackedFloat32Array BattleNative::get_classic_summon_levels() const {
	PackedFloat32Array result;
	result.resize(battle.units.size());
	float *out = result.ptrw();
	for (const vx::Unit &u : battle.units) *out++ = u.classic_summon_level;
	return result;
}

PackedInt32Array BattleNative::get_summon_sources() const {
	PackedInt32Array result;
	result.resize(battle.units.size());
	int32_t *out = result.ptrw();
	for (const vx::Unit &u : battle.units) {
		*out++ = u.summon_source;
	}
	return result;
}

// 呼び出す人材、現在の座標、溜め始めからの秒数を一件ずつ渡す。
PackedFloat32Array BattleNative::get_summon_casts() const {
	PackedFloat32Array result;
	const int count = battle.summon_cast_count();
	if (count == 0) {
		return result;
	}
	result.resize(count * 4);
	float *out = result.ptrw();
	for (const vx::Unit &u : battle.units) {
		if (u.summon_start >= 0) {
			*out++ = (float)u.id;
			*out++ = u.pos.x;
			*out++ = u.pos.y;
			*out++ = (float)(battle.tick - u.summon_start) / battle.tick_rate();
		}
	}
	return result;
}

PackedVector2Array BattleNative::get_positions() const {
	PackedVector2Array a;
	a.resize(battle.units.size());
	Vector2 *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i] = Vector2(battle.units[i].pos.x, battle.units[i].pos.y);
	}
	return a;
}

PackedVector2Array BattleNative::get_facings() const {
	PackedVector2Array a;
	a.resize(battle.units.size());
	Vector2 *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i] = Vector2(battle.units[i].facing.x, battle.units[i].facing.y);
	}
	return a;
}

PackedFloat32Array BattleNative::get_hp() const {
	PackedFloat32Array a;
	a.resize(battle.units.size());
	float *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i] = battle.units[i].hp;
	}
	return a;
}

PackedFloat32Array BattleNative::get_max_hp() const {
	PackedFloat32Array a;
	a.resize(battle.units.size());
	float *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i] = battle.units[i].max_hp;
	}
	return a;
}

PackedByteArray BattleNative::get_alive() const {
	PackedByteArray a;
	a.resize(battle.units.size());
	uint8_t *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i] = battle.units[i].alive ? 1 : 0;
	}
	return a;
}

PackedInt32Array BattleNative::get_effects() const {
	PackedInt32Array a;
	a.resize(battle.units.size());
	int32_t *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i] = (int32_t)battle.units[i].effects;
	}
	return a;
}

PackedByteArray BattleNative::get_fixed_units() const {
	PackedByteArray a;
	a.resize(battle.units.size());
	uint8_t *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) w[i] = battle.units[i].fixed ? 1 : 0;
	return a;
}

PackedInt32Array BattleNative::get_unit_info() const {
	PackedInt32Array a;
	a.resize(battle.units.size() * 3);
	int32_t *w = a.ptrw();
	for (size_t i = 0; i < battle.units.size(); i++) {
		w[i * 3] = battle.units[i].team;
		w[i * 3 + 1] = battle.units[i].type;
		w[i * 3 + 2] = battle.units[i].squad;
	}
	return a;
}

PackedInt32Array BattleNative::get_squad_state() const {
	PackedInt32Array a;
	a.resize(battle.squads.size() * 4);
	int32_t *w = a.ptrw();
	for (size_t i = 0; i < battle.squads.size(); i++) {
		const vx::Squad &s = battle.squads[i];
		w[i * 4] = s.alive ? 1 : 0;
		w[i * 4 + 1] = s.leader;
		w[i * 4 + 2] = s.order;
		w[i * 4 + 3] = s.team;
	}
	return a;
}

PackedVector2Array BattleNative::get_squad_goals() const {
	PackedVector2Array a;
	a.resize(battle.squads.size());
	Vector2 *w = a.ptrw();
	for (size_t i = 0; i < battle.squads.size(); i++) {
		w[i] = Vector2(battle.squads[i].goal.x, battle.squads[i].goal.y);
	}
	return a;
}

PackedInt32Array BattleNative::get_squad_members(int squad) const {
	PackedInt32Array a;
	if (squad < 0 || squad >= (int)battle.squads.size()) {
		return a;
	}
	const std::vector<int> &m = battle.squads[squad].members;
	a.resize(m.size());
	for (size_t i = 0; i < m.size(); i++) {
		a.set(i, m[i]);
	}
	return a;
}

// 攻城AIが写し替えない部隊番号をまとめて返す。
PackedInt32Array BattleNative::get_following_squads() const {
	PackedInt32Array result;
	for (const auto &sq : battle.squads) {
		if (sq.alive && sq.follow_target >= 0) result.append(sq.id);
	}
	return result;
}

// 元の隊長が生きて撤退したかと、生き残った兵数を返す。
PackedInt32Array BattleNative::get_squad_withdrawal(int squad) const {
	PackedInt32Array result;
	if (squad < 0 || squad >= (int)battle.squads.size()) return result;
	const auto &sq = battle.squads[squad];
	if (!sq.withdrawn || sq.members.empty()) return result;
	int troops = 0;
	for (size_t i = 1; i < sq.members.size(); i++) {
		if (battle.units[sq.members[i]].hp > 0) troops++;
	}
	result.append(battle.units[sq.members.front()].hp > 0 ? 1 : 0);
	result.append(troops);
	return result;
}

// get_events と同じ順・行数で、指定した技の型を返す。通常攻撃は -1。
PackedInt32Array BattleNative::get_event_cast_profiles() const {
	PackedInt32Array out;
	out.resize(battle.events.size());
	int32_t *data = out.ptrw();
	for (const auto &event : battle.events) *data++ = event.cast_profile;
	return out;
}

// 元の表示データと同じ順番・同じ行数で技の型を渡す。
PackedInt32Array BattleNative::get_projectile_launch_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.projectile_launches()) {
		out.append(entry.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_projectile_volley_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.units) {
		if (entry.volley.active()) out.append(entry.volley.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_ground_field_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.ground_fields()) {
		if (battle.ground_field_visible(entry)) out.append(entry.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_instant_beam_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.instant_beams()) {
		out.append(entry.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_area_burst_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.units) {
		if (entry.area_burst.start_tick >= 0) out.append(entry.area_burst.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_area_burst_pulse_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.area_impacts()) {
		if (entry.area_caster >= 0) out.append(entry.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_fixed_strike_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.units) {
		if (entry.alive && entry.strike.start_tick >= 0 && !entry.strike.interrupted && (!entry.strike.lunge || battle.winner < 0)) out.append(entry.strike.cast_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_summon_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.units) {
		if (entry.summon_start >= 0) out.append(entry.summon_profile);
	}
	return out;
}

PackedInt32Array BattleNative::get_summon_source_cast_profiles() const {
	PackedInt32Array out;
	for (const auto &entry : battle.units) {
		out.append(entry.summon_source_profile);
	}
	return out;
}

PackedFloat32Array BattleNative::get_events() const {
	PackedFloat32Array a;
	a.resize(battle.events.size() * 5);
	float *w = a.ptrw();
	for (size_t i = 0; i < battle.events.size(); i++) {
		const vx::Event &e = battle.events[i];
		w[i * 5] = (float)e.type;
		w[i * 5 + 1] = (float)e.a;
		w[i * 5 + 2] = (float)e.b;
		w[i * 5 + 3] = (float)e.flags;
		w[i * 5 + 4] = e.value;
	}
	return a;
}

PackedFloat32Array BattleNative::get_profile() const {
	PackedFloat32Array a;
	for (double p : battle.prof) {
		a.push_back((float)(p / 1000.0));
	}
	return a;
}

PackedVector2Array BattleNative::find_path(Vector2i start, Vector2i goal, bool fly) {
	PackedVector2Array a;
	for (const vx::Vec2 &p : battle.find_path(start.x, start.y, goal.x, goal.y, fly)) {
		a.push_back(Vector2(p.x, p.y));
	}
	return a;
}

PackedInt32Array BattleNative::get_regions(int mt) const {
	std::vector<int> r = battle.regions_of(mt);
	PackedInt32Array a;
	a.resize(r.size());
	for (size_t i = 0; i < r.size(); i++) a.set(i, r[i]);
	return a;
}

PackedInt32Array BattleNative::get_targets() const {
	PackedInt32Array a;
	a.resize(battle.units.size());
	for (size_t i = 0; i < battle.units.size(); i++) a.set(i, battle.units[i].target);
	return a;
}

// ---- 効果 ----
// 指定した秒数を最も近い戦闘の刻みに丸め、下限を守る。
static int sec_to_ticks(double sec, int rate, int lo) {
	int t = (int)std::llround(sec * (double)rate);
	return t < lo ? lo : t;
}

int BattleNative::add_effect_def(const Dictionary &d) {
	vx::EffectDef e;
	String st = d.get("stack", "refresh");
	e.stack = st == "add" ? 0 : (st == "max" ? 1 : 2);
	e.max_stacks = MAX(1, (int)d.get("max_stacks", 1));
	int rate = battle.tick_rate();
	double dur = (double)d.get("duration_sec", 0.0);
	e.duration_ticks = dur <= 0.0 ? 0 : sec_to_ticks(dur, rate, 1);
	e.period_ticks = sec_to_ticks((double)d.get("period_sec", 1.0), rate, 1);
	e.hp_per_period = (float)(double)d.get("hp_per_period", 0.0);
	e.speed_mul = (float)(double)d.get("speed_mul", 1.0);
	e.atk_mul = (float)(double)d.get("atk_mul", 1.0);
	e.cooldown_mul = (float)(double)d.get("cooldown_mul", 1.0);
	e.def_add = (float)(double)d.get("def_add", 0.0);
	e.range_add = (float)(double)d.get("range_add", 0.0);
	e.fly_immune = (bool)d.get("fly_immune", false);
	e.resist = (int)d.get("resist", -1);
	e.endure = (bool)d.get("endure", false);   // 踏みとどまる（合図 HA）
	e.untargetable = (bool)d.get("untargetable", false);   // 狙われない（召喚 SA）
	return battle.add_effect_def(e);
}

int BattleNative::add_terrain_kind(const Array &applies, int tags) {
	vx::TerrainKind k;
	for (int i = 0; i < applies.size(); i++) {
		Dictionary a = applies[i];
		vx::EffectApply ap;
		ap.def = (int)a.get("def", -1);
		ap.stacks = (int)a.get("stacks", 1);
		k.applies.push_back(ap);
	}
	k.tags = (uint32_t)tags;
	return battle.add_terrain_kind(k);
}

void BattleNative::set_cell_kinds(const PackedInt32Array &kinds) {
	std::vector<int> v(kinds.size());
	for (int i = 0; i < kinds.size(); i++) v[i] = kinds[i];
	battle.set_cell_kinds(v);
}

void BattleNative::set_cell_kinds_at(const PackedInt32Array &cells, const PackedInt32Array &kinds) {
	std::vector<int> c(cells.size()), k(kinds.size());
	for (int i = 0; i < cells.size(); i++) c[i] = cells[i];
	for (int i = 0; i < kinds.size(); i++) k[i] = kinds[i];
	battle.set_cell_kinds_at(c, k);
}

void BattleNative::add_zone_effect_circle(float cx, float cy, float r, int def, int stacks) {
	vx::Zone z;
	z.shape = 0;
	z.cx = cx;
	z.cy = cy;
	z.r = r;
	z.effect_def = def;
	z.stacks = stacks;
	battle.add_zone(z);
}

void BattleNative::add_zone_effect_rect(int x0, int y0, int x1, int y1, int def, int stacks) {
	vx::Zone z;
	z.shape = 1;
	z.x0 = x0;
	z.y0 = y0;
	z.x1 = x1;
	z.y1 = y1;
	z.effect_def = def;
	z.stacks = stacks;
	battle.add_zone(z);
}

void BattleNative::set_unit_type_resist(int type, const PackedFloat32Array &resist) {
	std::vector<float> r(resist.size());
	for (int i = 0; i < resist.size(); i++) r[i] = resist[i];
	battle.set_unit_type_resist(type, r);
}

// 原作式の技の部品（#1493）。数値は原作の単位（px・コマ）のまま。str・attr は GDScript が番号にしてから渡す。
// 数でない値・範囲の外は既定に戻す（読み込みの検査 classic_skill.gd を通った後なので、ここは守りだけ）。
static vx::ClassicPart classic_part_from(const Dictionary &d) {
	vx::ClassicPart p;
	const auto num = [&d](const char *key, float fallback, float lo, float hi) {
		const Variant v = d.get(key, fallback);
		const float f = (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) ? (float)v : fallback;
		return std::isfinite(f) ? std::clamp(f, lo, hi) : fallback;
	};
	const auto whole = [&](const char *key, int fallback, int lo, int hi) {
		return (int)std::lround(num(key, (float)fallback, (float)lo, (float)hi));
	};
	const auto flag = [&d](const char *key) { return (bool)d.get(key, false); };
	constexpr float BIG = 1000000.0f;
	p.func = whole("func", vx::CLASSIC_MISSILE, vx::CLASSIC_SWORD, vx::CLASSIC_CHARGE);
	p.has_str = d.has("str_type");
	p.vt.str_type = whole("str_type", vx::VT_STR_ATTACK, vx::VT_STR_ATTACK, vx::VT_STR_FIXED);
	p.vt.str_pct = num("str_pct", 100, -BIG, BIG);
	p.vt.str_ratio = num("str_ratio", -1, -1, 100);
	p.vt.attr = whole("attr", -1, -1, 255);
	p.damage = whole("damage", 0, -BIG, BIG);
	p.range = num("range", 0, 0, BIG);
	p.range_min = num("range_min", 0, 0, BIG);
	p.check = num("check", 0, 0, BIG);
	p.speed = num("speed", 0, -BIG, BIG);
	p.w = num("w", 32, 0, BIG);
	p.h = num("h", 32, 0, BIG);
	p.time = whole("time", -1, -1, BIG);
	p.homing = num("homing", 0, -180, 3610);   // 原作の on・fix・hold・origin は GDScript で数にする（#1915）
	p.bom = flag("bom");
	p.onehit = flag("onehit");
	p.allfunc = flag("allfunc");
	p.random_space_min = num("random_space_min", 0, 0, BIG);
	p.hard = whole("hard", 0, 0, BIG);
	p.wait_time = whole("wait_time", 0, 0, BIG);
	p.next_first = flag("next_first");
	p.next_last = flag("next_last");
	p.next_order = flag("next_order");
	p.send_target = flag("send_target");
	p.joint_skill = flag("joint_skill");
	p.center_end = flag("center_end");
	p.d360 = flag("d360");
	p.start_degree_turnunit = flag("start_degree_turnunit");
	p.send_image_degree = flag("send_image_degree");
	p.rotate = num("rotate", 0, -3600, 3600);   // 度／コマ（#1956）
	p.next_interval = whole("next_interval", 0, 0, BIG);
	p.rush = whole("rush", 1, 0, 1000);
	p.rush_interval = whole("rush_interval", 0, 0, BIG);
	p.rush_degree = num("rush_degree", 0, -360, 360);
	p.rush_random_degree = num("rush_random_degree", 0, 0, 360);
	p.start_degree = num("start_degree", 0, -360, 360);
	p.start_random_degree = num("start_random_degree", 0, 0, 360);
	p.mp = num("mp", 0, 0, BIG);
	p.delay = whole("delay", 0, 0, BIG);
	p.gun_delay = whole("gun_delay", 0, 0, BIG);
	// 技中移動力（#1877）。原作どおり 0 は既定（slow_per は 75、slow_time は 1）。
	p.slow_per = num("slow_per", 75, -100, 100000);
	if (p.slow_per == 0.0f) p.slow_per = 75;
	p.slow_time = whole("slow_time", 1, -1, BIG);
	if (p.slow_time == 0) p.slow_time = 1;
	// 吹き飛ばし・当たる相手（#1892）。knock_speed は px/コマ（GDScript が原作の数 × 0.01 にしてから渡す。0 は既定）。
	p.knock = whole("knock", 0, -100000, 100000);
	p.knock_speed = num("knock_speed", 0, 0, 100000);
	p.knock_power = whole("knock_power", 0, -1, 100000000);
	p.attack_us = whole("attack_us", 0, 0, 7);
	p.wait_time2 = whole("wait_time2", 0, -100000, 100000);       // 弾の出し方（#1902）
	p.start_degree_type = whole("start_degree_type", 0, 0, 7);
	p.random_space = num("random_space", 0, 0, BIG);
	// 当たったときの状態（#1894）。add_kind と add_attr は同じ長さ。種類の範囲外は捨てる。
	{
		const PackedInt32Array kinds = d.get("add_kind", PackedInt32Array());
		const PackedInt32Array attrs = d.get("add_attr", PackedInt32Array());
		for (int i = 0; i < kinds.size(); i++) {
			if (kinds[i] < 0 || kinds[i] > vx::VT_ADD_KIND_MAX) continue;
			p.add_kind.push_back(kinds[i]);
			p.add_attr.push_back(i < attrs.size() ? attrs[i] : -1);
		}
		p.add_pick = whole("add_pick", 0, 0, 1);
		p.add_per = whole("add_per", 100, 0, 100);
	}
	// 段階4：動きの型と変化（#1495）
	p.movetype = whole("movetype", vx::CLASSIC_MOVE_STRAIGHT, vx::CLASSIC_MOVE_STRAIGHT, vx::CLASSIC_MOVE_CIRCLE);
	p.height = num("height", 0, -BIG, BIG);
	p.drop_degree = num("drop_degree", 0, -360, 360);
	p.drop_degree2 = num("drop_degree2", 0, -360, 360);
	p.homing2 = num("homing2", 0, 0, 180);
	p.start_degree_fix = (int)num("start_degree_fix", 0, 0, 100000);
	p.circle_radius = num("circle_radius", 32, 0, BIG);
	p.circle_spin = whole("circle_spin", 0, 0, 2);
	p.throw_max = num("throw_max", 160, 0, BIG);
	p.alpha = num("a", 255, 0, 255);
	p.resize_interval = whole("resize_interval", 0, 0, BIG);
	p.resize_start = whole("resize_start", 0, 0, BIG);
	p.resize_reverse = whole("resize_reverse", 0, 0, BIG);
	const auto resize = [&](const char *name, vx::ClassicResize &r) {
		const String base = String("resize_") + name;
		const auto get = [&](const String &key, float fallback, float lo, float hi) {
			const Variant v = d.get(key, fallback);
			const float f = (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) ? (float)v : fallback;
			return std::isfinite(f) ? std::clamp(f, lo, hi) : fallback;
		};
		r.step = get(base, 0, -BIG, BIG);
		r.start = (int)std::lround(get(base + String("_start"), -1, -1, BIG));
		r.min = get(base + String("_min"), -1, -1, BIG);
		r.max = get(base + String("_max"), -1, -1, BIG);
	};
	resize("w", p.resize_w);
	resize("h", p.resize_h);
	resize("a", p.resize_a);
	resize("s", p.resize_s);
	// 段階4c：撃ち手の動きと相殺（#1690）。相殺の印は GDScript が属性・武器の名前を番号にしてから渡す。
	p.slide = num("slide", 0, -BIG, BIG);
	p.slide_speed = num("slide_speed", 4, 0, BIG);
	p.slide_delay = whole("slide_delay", 0, 0, BIG);
	p.slide_stamp = flag("slide_stamp");
	p.follow = flag("follow");
	p.follow_gap = num("follow_gap", 0, 0, BIG);
	p.forward = flag("forward");
	p.offset_mode = whole("offset_mode", 0, 0, 2);
	const PackedInt32Array tags = d.get("offset_tags", PackedInt32Array());
	for (int i = 0; i < tags.size() && i < 64; i++) p.offset_tags.push_back(tags[i]);
	p.weapon_tag = whole("weapon_tag", -1, -1, 2147483000);
	p.hard2 = whole("hard2", 0, 0, 1000);
	p.afterdeath_kind = whole("afterdeath_kind", 0, 0, 3);
	p.summon_type = whole("summon_type", -1, -1, 1 << 20);
	p.special = whole("special", 0, -1000000, 1000000);
	// 段階6：wave（#1588）。GDScript が原作の wave の文字列を読んでから渡す。角度は度。
	p.wave_mode = whole("wave_mode", 0, 0, 2);
	p.wave_rate = num("wave_rate", 0, -3600, 3600);
	p.wave_hold = whole("wave_hold", 0, -1000, 1000);
	p.wave_interval = whole("wave_interval", 0, 0, 1000000);
	p.wave_oneside = whole("wave_oneside", 0, -1000, 1000);
	p.wave_fix = whole("wave_fix", 0, -1000000, 1000000);
	p.wave_min = num("wave_min", 0, -3600, 3600);
	p.wave_max = num("wave_max", 0, -3600, 3600);
	p.wave_rotate = flag("wave_rotate");
	// 段階6：ray（#1589）。GDScript が原作の「α,R,G,B」を1つの数にしてから渡す。
	p.ray_color = (uint32_t)std::clamp((int64_t)d.get("ray_color", 0), (int64_t)0, (int64_t)0xFFFFFFFFLL);
	p.force_ray = flag("force_ray");
	p.sound = whole("sound", -1, -1, 65535);   // 効果音の番号（#1776）
	p.msg = whole("msg", -1, -1, 65535);       // 台詞の番号（#1805）
	p.cutin = whole("cutin", -1, -1, 65535);   // カットインの番号（#1923）
	p.flash_hit = flag("flash_hit");
	p.exp_per = whole("exp_per", -1, -1, 10000);   // 当てたときの経験値の倍率 %（#1985）   // 当たった相手の所の光（#1983）
	p.summon_level = (float)std::clamp((double)d.get("summon_level", 0.0), 0.0, 100000.0);
	if (d.has("summon_list")) {
		const PackedInt32Array list = d["summon_list"];
		for (int i = 0; i < list.size() && i < 64; i++) {
			if (list[i] >= 0) p.summon_list.push_back(list[i]);
		}
	}
	return p;
}

int BattleNative::add_classic_part(const Dictionary &d) {
	return battle.add_classic_part(classic_part_from(d));
}

// Lua の shot{...} で作った部品の組（#1496）。parts は add_classic_part と同じ形の辞書、
// links は [部品, つなぎの一覧の番号, PackedInt32Array 先] の並び（先の 0 以上＝この組の中、負＝登録した部品 −n−1）。
int BattleNative::add_classic_lua_graph(const String &key, const Array &parts, const Array &links) {
	if (parts.is_empty() || parts.size() > 256) return -1;
	std::vector<vx::ClassicPart> list;
	list.reserve(parts.size());
	for (int i = 0; i < parts.size(); i++) {
		if (parts[i].get_type() != Variant::DICTIONARY) return -1;
		list.push_back(classic_part_from(parts[i]));
	}
	for (int i = 0; i < links.size(); i++) {
		if (links[i].get_type() != Variant::ARRAY) return -1;
		const Array link = links[i];
		if (link.size() != 3) return -1;
		const int part = link[0], kind = link[1];
		if (part < 0 || part >= (int)list.size() || kind < 0 || kind >= vx::CLASSIC_PART_LISTS) return -1;
		const PackedInt32Array to = link[2];
		std::vector<int> &next = list[part].list(kind);
		next.clear();
		for (int k = 0; k < to.size(); k++) next.push_back(to[k]);
	}
	const CharString utf8 = key.utf8();
	const std::vector<uint8_t> bytes(utf8.get_data(), utf8.get_data() + utf8.length());
	return battle.add_classic_lua_graph(bytes, std::move(list));
}

int BattleNative::fire_classic_part(int part, int owner, int target, int at_unit) {
	return battle.fire_classic_part(part, owner, target, at_unit);
}

int BattleNative::get_classic_part_count() const {
	return (int)battle.classic_parts().parts.size();
}

bool BattleNative::set_classic_part_next(int part, int list, const PackedInt32Array &next) {
	std::vector<int> n(next.size());
	for (int i = 0; i < next.size(); i++) n[i] = next[i];
	return battle.set_classic_part_next(part, list, n);
}

int BattleNative::add_classic_skill(int entry_part) { return battle.add_classic_skill(entry_part); }

bool BattleNative::set_unit_type_classic_skill(int type, int skill, double range_min_px, double check_px) {
	return battle.set_unit_type_classic_skill(type, skill, (float)range_min_px, (float)check_px);
}

// 1人に複数の技（#1797）：ほかの原作式の技の型の番号を、使う順に並べて渡す（8 個まで）。
bool BattleNative::set_unit_type_classic_gun_delay(int type, int key, int delay) {
	return battle.set_unit_type_classic_gun_delay(type, key, delay);
}

bool BattleNative::set_unit_type_classic_alternates(int type, PackedInt32Array profiles) {
	std::vector<int> list;
	for (int64_t i = 0; i < profiles.size(); i++) list.push_back(profiles[i]);
	return battle.set_unit_type_classic_alternates(type, list);
}

// 突撃（#1929）：突撃の技の型の番号と、地形の番号ごとの地形の値（原作 movetype の consti）。
bool BattleNative::set_unit_type_classic_charge(int type, int profile, PackedInt32Array consti) {
	std::vector<int> list;
	for (int64_t i = 0; i < consti.size(); i++) list.push_back(consti[i]);
	return battle.set_unit_type_classic_charge(type, profile, list);
}

// 動いている原作式の弾を、部品の番号・位置（マス）・向き・幅・高さ（px）・撃った人の番号の 8 つ組で返す。
// 待ちの残っている弾（まだ出ていない rush の弾など）は返さない。
// 原作式の弾の見た目の値（#1495）。get_classic_shots と同じ順で、1つの弾に4つ：
// [地面からの高さ px, 不透明度 0〜255, 部品の動きの型, drop の傾き（度）]。
PackedFloat32Array BattleNative::get_classic_shot_looks() const {
	const auto &shots = battle.classic_shots();
	const auto &parts = battle.classic_parts().parts;
	PackedFloat32Array result;
	for (const vx::ClassicShot &s : shots) {
		if (s.done || s.wait > 0) continue;
		const vx::ClassicPart &p = parts[s.part];
		const float row[4] = {s.z, s.alpha, (float)p.movetype, s.drop_degree};
		for (float v : row) result.push_back(v);
	}
	return result;
}

// 原作式の弾の射線（ray、#1589）。get_classic_shots と同じ順で、1つの弾に8つ：
// [射線があるか 0/1, 出た所 x・y（マス）, α, R, G, B（0〜255）, force_ray 0/1]。
// 原作は色が 0 でなく、force_ray か撃った人が人の操作する側のときに、出た所から弾まで線を引く（どちらの側かは描く側が決める）。
PackedFloat32Array BattleNative::get_classic_shot_rays() const {
	const auto &shots = battle.classic_shots();
	const auto &parts = battle.classic_parts().parts;
	PackedFloat32Array result;
	for (const vx::ClassicShot &s : shots) {
		if (s.done || s.wait > 0) continue;
		const vx::ClassicPart &p = parts[s.part];
		const uint32_t c = p.ray_color;
		const float row[8] = {c != 0 ? 1.0f : 0.0f, s.start.x / 32.0f, s.start.y / 32.0f, (float)((c >> 24) & 255),
				(float)((c >> 16) & 255), (float)((c >> 8) & 255), (float)(c & 255), p.force_ray ? 1.0f : 0.0f};
		for (float v : row) result.push_back(v);
	}
	return result;
}

PackedFloat32Array BattleNative::get_classic_shots() const {
	const auto &shots = battle.classic_shots();
	PackedFloat32Array result;
	for (const vx::ClassicShot &s : shots) {
		if (s.done || s.wait > 0) continue;
		const float row[8] = {(float)s.part, s.pos.x / 32.0f, s.pos.y / 32.0f, s.dir.x, s.dir.y, s.w, s.h, (float)s.owner};
		for (float v : row) result.push_back(v);
	}
	return result;
}

// 原作式の弾の番号（#1883）。get_classic_shots と同じ順。弾が作られた順の番号で、同じ弾なら刻みが進んでも変わらない。
// 表示が前の刻みの弾と今の弾を突き合わせるのに使う（位置で探すより軽い）。
PackedInt32Array BattleNative::get_classic_shot_ids() const {
	PackedInt32Array result;
	for (const vx::ClassicShot &s : battle.classic_shots()) {
		if (s.done || s.wait > 0) continue;
		result.push_back(s.id);
	}
	return result;
}

// 新方式の能力・技の欄。属性は GDScript が名前を番号にしてから渡す（consti は番号ごとの段階）。
bool BattleNative::set_unit_type_vt(int type, const Dictionary &d) {
	vx::VtStats v;
	v.magic = (float)d.get("magic", 0);
	v.magdef = (float)d.get("magdef", 0);
	v.dext = (float)d.get("dext", 0);
	const PackedInt32Array consti = d.get("consti", PackedInt32Array());
	v.consti.resize(consti.size());
	for (int i = 0; i < consti.size(); i++) v.consti[i] = (int8_t)std::clamp((int)consti[i], 0, vx::VT_CONSTI_MAX);
	v.str_type = std::clamp((int)d.get("str_type", -1), (int)vx::VT_STR_NONE, (int)vx::VT_STR_FIXED);
	v.str_pct = (float)d.get("str_pct", 100);
	v.str_ratio = (float)d.get("str_ratio", -1);
	v.attr = (int)d.get("attr", -1);
	v.range_adjust = std::max(0.0f, (float)d.get("range_adjust", 0));
	// 行動の速さ（§2）。負・書いていない = 今の cooldown と同じ間隔。
	const float action_speed = (float)d.get("action_speed", -1);
	v.action_speed = std::isfinite(action_speed) && action_speed >= 0.0f ? action_speed : -1.0f;
	// 魔力と回復（§4、段階③）。数でない・負は 0（技の消費の -1 も 0 = 消費なし）。
	const auto non_negative = [&d](const char *key) {
		const float value = (float)d.get(key, 0);
		return std::isfinite(value) ? std::max(0.0f, value) : 0.0f;
	};
	v.mp = non_negative("mp");
	v.hprec = non_negative("hprec");
	v.mprec = non_negative("mprec");
	v.skill_mp = non_negative("skill_mp");
	// 状態異常の掛け方（§5、段階④）。add_kind と add_attr は同じ長さ。種類の範囲外は捨てる。
	const PackedInt32Array add_kind = d.get("add_kind", PackedInt32Array());
	const PackedInt32Array add_attr = d.get("add_attr", PackedInt32Array());
	for (int i = 0; i < add_kind.size(); i++) {
		if (add_kind[i] < 0 || add_kind[i] > vx::VT_ADD_KIND_MAX) continue;
		v.add_kind.push_back((int8_t)add_kind[i]);
		v.add_attr.push_back(i < add_attr.size() ? add_attr[i] : -1);
	}
	const float add_per = (float)d.get("add_per", 100);
	v.add_per = std::isfinite(add_per) ? std::clamp(add_per, 0.0f, 100.0f) : 100.0f;
	// 吹き飛ばしの耐性（#1892）。on は GDScript が 1000000 にしてから渡す。
	v.no_knock = (int)std::clamp((double)d.get("no_knock", 0), -1000000.0, 1000000.0);
	// 吸血で戻せる体力の上限 %（#1894、原作 heal_max）。0 は最大体力、負は戻らない。
	const float heal_max = (float)d.get("heal_max", 0);
	v.heal_max = std::isfinite(heal_max) ? std::clamp(heal_max, -1000000.0f, 1000000.0f) : 0.0f;
	return battle.set_unit_type_vt(type, v);
}

void BattleNative::add_unit_type_tag_effect(int type, int tag, int def, int stacks) {
	vx::EffectApply ap;
	ap.def = def;
	ap.stacks = stacks;
	battle.add_unit_type_tag_apply(type, tag, ap);
}

bool BattleNative::set_unit_type_on_hit_effect(int type, int def) {
	return battle.set_unit_type_on_hit_effect(type, def);
}

PackedByteArray BattleNative::get_ground_field_range_ends() const {
	PackedByteArray result;
	for (const vx::GroundField &field : battle.ground_fields()) {
		if (battle.ground_field_visible(field)) result.push_back(field.range_end);
	}
	return result;
}

PackedByteArray BattleNative::get_ground_field_channels() const {
	PackedByteArray result;
	for (const vx::GroundField &field : battle.ground_fields()) {
		if (battle.ground_field_visible(field)) result.push_back(field.in_flight ? 2 : int(field.range_end));
	}
	return result;
}

PackedInt32Array BattleNative::get_ground_field_chain_slots() const {
	PackedInt32Array result;
	for (const vx::GroundField &field : battle.ground_fields()) {
		if (battle.ground_field_visible(field)) result.push_back(field.chain_option);
	}
	return result;
}

PackedInt32Array BattleNative::get_ground_field_slots() const {
	PackedInt32Array result;
	for (const vx::GroundField &field : battle.ground_fields()) {
		if (battle.ground_field_visible(field)) result.push_back(field.option_slot);
	}
	return result;
}

bool BattleNative::set_unit_type_field_option_effect(int type, int channel, int slot, int def) {
	return battle.set_unit_type_field_option_effect(type, channel, slot, def);
}

bool BattleNative::set_unit_type_range_end_field_effect(int type, int def) {
	return battle.set_unit_type_impact_field_effect(type, def, 1);
}

bool BattleNative::set_unit_type_flight_field_effect(int type, int def) {
	return battle.set_unit_type_impact_field_effect(type, def, 2);
}

bool BattleNative::set_unit_type_impact_field_effect(int type, int def) {
	return battle.set_unit_type_impact_field_effect(type, def);
}

void BattleNative::apply_effect(int unit, int def, int stacks, bool permanent) {
	battle.apply_effect(unit, def, stacks, permanent);
}

bool BattleNative::set_unit_type_notify_cast(int type, bool on) {
	return battle.set_unit_type_notify_cast(type, on);
}

bool BattleNative::set_effect_def_endure(int def, bool on) {
	return battle.set_effect_def_endure(def, on);
}

bool BattleNative::set_effect_def_untargetable(int def, bool on) {
	return battle.set_effect_def_untargetable(def, on);
}

// 召喚 SA：{ "squad": 部隊番号（失敗 -1）, "units": 出た番号 }
Dictionary BattleNative::summon_units(int source, const PackedInt32Array &types, Vector2 center, bool join, int team) {
	std::vector<int> list;
	list.reserve(types.size());
	for (int i = 0; i < types.size(); i++) list.push_back(types[i]);
	std::vector<int> out;
	const int squad = battle.summon_units(source, list, vx::Vec2(center.x, center.y), join, team, out);
	PackedInt32Array ids;
	for (int id : out) ids.append(id);
	Dictionary result;
	result["squad"] = squad;
	result["units"] = ids;
	return result;
}

bool BattleNative::dismiss_unit(int unit) { return battle.dismiss_unit(unit); }
bool BattleNative::set_unit_origin(int unit, int origin) { return battle.set_unit_origin(unit, origin); }
bool BattleNative::set_squad_leash(int squad, int unit, double radius) { return battle.set_squad_leash(squad, unit, (float)radius); }
bool BattleNative::set_squad_cpu_always(int squad, bool on) { return battle.set_squad_cpu_always(squad, on); }
bool BattleNative::set_squad_move_style(int squad, int style, bool keep_form) {
	return battle.set_squad_move_style(squad, style, keep_form);
}
int BattleNative::get_squad_move_style(int squad) const { return battle.squad_move_style(squad); }
// [追っている, 下がっている, wake_range を越えた]（試験・表示の確かめ用）。範囲外は空。
PackedInt32Array BattleNative::get_unit_move_state(int unit) const {
	PackedInt32Array out;
	if (unit < 0 || unit >= (int)battle.units.size()) return out;
	const vx::UnitMoveState &m = battle.units[unit].mv;
	out.push_back(m.chase ? 1 : 0);
	out.push_back(m.escape ? 1 : 0);
	out.push_back(m.woke ? 1 : 0);
	return out;
}
int BattleNative::rng_index(int count) { return battle.rng_index(count); }

bool BattleNative::remove_effect(int unit, int def) {
	return battle.remove_effect(unit, def);
}

bool BattleNative::set_unit_skill_sealed(int unit, bool sealed) {
	return battle.set_unit_skill_sealed(unit, sealed);
}

double BattleNative::adjust_unit_hp(int unit, double delta) {
	// float に収まらない量は変換せずに捨てる（非有限も同じ）。
	if (!std::isfinite(delta) || std::abs(delta) > (double)std::numeric_limits<float>::max()) return 0.0;
	return battle.adjust_hp(unit, (float)delta);
}

PackedInt32Array BattleNative::get_unit_effects(int unit) const {
	PackedInt32Array a;
	if (unit < 0 || unit >= (int)battle.units.size()) return a;
	for (const vx::ActiveEffect &e : battle.units[unit].active) {
		a.append(e.def);
		a.append(e.stacks);
		a.append(e.expire_tick - battle.tick);
	}
	return a;
}

PackedFloat32Array BattleNative::get_unit_mods(int unit) const {
	PackedFloat32Array a;
	if (unit < 0 || unit >= (int)battle.units.size()) return a;
	const vx::Unit &u = battle.units[unit];
	a.append(u.m_speed);
	a.append(u.m_atk);
	a.append(u.m_cooldown);
	a.append(u.m_def);
	a.append(u.m_range);
	return a;
}

// 新方式の行動のゲージ（§2）：ユニットの番号の順に [ゲージ1（行動の回）, ゲージ2（技）] を並べる。旧方式では 0。
PackedFloat32Array BattleNative::get_vt_gauges() const {
	PackedFloat32Array a;
	a.resize((int64_t)battle.units.size() * 2);
	for (size_t i = 0; i < battle.units.size(); i++) {
		a.set((int64_t)i * 2, battle.units[i].vt_action_gauge);
		a.set((int64_t)i * 2 + 1, battle.units[i].vt_skill_gauge);
	}
	return a;
}

// 新方式の魔力（§4）：ユニットの番号の順に [今の魔力, 最大] を並べる。旧方式では 0。
PackedFloat32Array BattleNative::get_vt_mp() const {
	PackedFloat32Array a;
	a.resize((int64_t)battle.units.size() * 2);
	for (size_t i = 0; i < battle.units.size(); i++) {
		a.set((int64_t)i * 2, battle.units[i].vt_mp);
		a.set((int64_t)i * 2 + 1, battle.vt_mp_max((int)i));
	}
	return a;
}

// 新方式の状態異常の値（§5、段階④）：ユニットの番号の順に7つずつ（負 = 掛かっている）。旧方式では 0。
PackedFloat32Array BattleNative::get_vt_status() const {
	PackedFloat32Array a;
	a.resize((int64_t)battle.units.size() * vx::VT_STATUS_COUNT);
	for (size_t i = 0; i < battle.units.size(); i++) {
		for (int k = 0; k < vx::VT_STATUS_COUNT; k++) a.set((int64_t)i * vx::VT_STATUS_COUNT + k, battle.units[i].vt_status[k]);
	}
	return a;
}

// ---- 追加した動き方 ----
void BattleNative::set_traversal(const PackedByteArray &flags, const PackedInt32Array &up, const PackedInt32Array &down) {
	if (up.size() != down.size()) return;
	std::vector<uint8_t> bytes(flags.size());
	for (int i=0; i<flags.size(); ++i) bytes[i]=flags[i];
	std::vector<int> rise(up.size()), drop(up.size());
	for (int i=0; i<up.size(); ++i) { rise[i]=up[i]; drop[i]=down[i]; }
	battle.set_traversal(bytes,rise,drop);
}

void BattleNative::set_move_layer(int mt, int max_step, const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed) {
	std::vector<uint8_t> w(walk.size());
	std::vector<int> c(cost.size());
	std::vector<float> sp(speed.size());
	for (int i = 0; i < walk.size(); i++) w[i] = walk[i];
	for (int i = 0; i < cost.size(); i++) c[i] = cost[i];
	for (int i = 0; i < speed.size(); i++) sp[i] = speed[i];
	battle.set_move_layer(mt, max_step, w, c, sp);
}

void BattleNative::set_layer_cells(int mt, const PackedInt32Array &cells, const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed) {
	std::vector<int> cl(cells.size()), c(cost.size());
	std::vector<uint8_t> w(walk.size());
	std::vector<float> sp(speed.size());
	for (int i = 0; i < cells.size(); i++) cl[i] = cells[i];
	for (int i = 0; i < walk.size(); i++) w[i] = walk[i];
	for (int i = 0; i < cost.size(); i++) c[i] = cost[i];
	for (int i = 0; i < speed.size(); i++) sp[i] = speed[i];
	battle.set_layer_cells(mt, cl, w, c, sp);
}

void BattleNative::set_unit_type_move(int type, int mt) {
	battle.set_unit_type_move(type, mt);
}
