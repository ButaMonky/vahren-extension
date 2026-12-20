// つなぎ役：兵種のデータ（能力・攻撃の技・当たったときの効果・原作式の能力 vt）と規則（rules）を C++ へ渡す。
// 兵種の欄を足すときは add_unit_type（辞書から読む所）に読み取りを足す。
// 全体の地図：docs/battle-code-map.md
#include "battle_native.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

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
	// 原作 context の値。イベントで使われる 9999 までを含み、異常値の大量生成は抑える。
	v.btl_unitmax = (int)std::clamp(number("btl_unitmax", (float)v.btl_unitmax), 0.0f, 10000.0f);
	// 原作の 1 秒のコマの数（#2129）。1〜1000 に収める。
	v.frames_per_sec = std::clamp(number("frames_per_sec", v.frames_per_sec), 1.0f, 1000.0f);
	// 全軍の撤退（rules.vt.army_retreat。既定は切る）。coe は原作 btl_retreat_coe の3つ、kosen は 0〜100。
	// 自動指揮の on/off とは別に各陣営の攻撃判断を指定できる。不明な指定は既存動作。
	const Variant ai_value = vt.get("attack_ai", Variant());
	if (ai_value.get_type() == Variant::ARRAY) {
		const Array modes = ai_value;
		for (int team = 0; team < 2 && team < modes.size(); team++) {
			if (modes[team].get_type() != Variant::STRING) continue;
			const String mode = modes[team];
			if (mode == "auto") v.attack_ai[team] = vx::AttackAI::Auto;
			if (mode == "cautious") v.attack_ai[team] = vx::AttackAI::Cautious;
		}
	}
	v.special_use_percent = (int)std::clamp(number("unit_specialuse_per", 80), 0.0f, 100.0f);
	const Variant army_value = vt.get("army_retreat", Variant());
	if (army_value.get_type() == Variant::BOOL) v.army_retreat = (bool)army_value;
	const Variant destinations = vt.get("retreat_destinations", Variant());
	if (destinations.get_type() == Variant::ARRAY) {
		const Array flags = destinations;
		if (flags.size() == 2 && flags[0].get_type() == Variant::BOOL && flags[1].get_type() == Variant::BOOL) {
			v.has_retreat_destinations = true;
			v.retreat_destinations = {(bool)flags[0], (bool)flags[1], false, false};
		}
	}
	const Variant coe_value = vt.get("army_retreat_coe", Variant());
	if (coe_value.get_type() == Variant::ARRAY) {
		const Array coe = coe_value;
		for (int i = 0; i < 3 && i < coe.size(); i++) {
			const double c = coe[i];
			if (std::isfinite(c)) v.army_retreat_coe[i] = (float)std::clamp(c, 0.0, 100000.0);
		}
	}
	v.army_kosen = std::clamp(number("army_kosen", v.army_kosen), 0.0f, 100.0f);
	v.army_review_frames = std::clamp(number("army_review_frames", v.army_review_frames), 1.0f, 100000.0f);
	// 軍の作戦（battle_army_tactics.cpp）。名前は原作の context と同じ（btl_ を army_ に）。既定は切る。
	const Variant tactics_value = vt.get("army_tactics", Variant());
	if (tactics_value.get_type() == Variant::BOOL) v.army_tactics = (bool)tactics_value;
	// 接敵したての先制（#2425、battle_classic.cpp）。既定は使う（新方式の原作式の技の兵だけ）。
	const Variant first_value = vt.get("first_strike", Variant());
	if (first_value.get_type() == Variant::BOOL) v.first_strike = (bool)first_value;
	// 騎兵などの距離を保つ動き（#2425、battle_move_style.cpp）。既定は使う（兵種に cavalry_range を書いた CPU の兵だけ）。
	const Variant cavalry_value = vt.get("cavalry_range", Variant());
	if (cavalry_value.get_type() == Variant::BOOL) v.cavalry_range = (bool)cavalry_value;
	// 回復役の相手の選び方（#2425 ⑥、battle_classic.cpp）。既定は使う（動き方 classic の CPU の兵だけ）。
	const Variant support_value = vt.get("classic_support_ai", Variant());
	if (support_value.get_type() == Variant::BOOL) v.classic_support_ai = (bool)support_value;
	// 突撃の駆け込み（#2425 ⑦、battle_classic.cpp）。既定は使う（切ると突撃の技そのものを rush 回撃つ）。
	const Variant dash_value = vt.get("charge_dash", Variant());
	if (dash_value.get_type() == Variant::BOOL) v.charge_dash = (bool)dash_value;
	v.army_battlemode = std::clamp(number("army_battlemode", v.army_battlemode), -100000.0f, 100000.0f);
	v.army_mode_coe = std::clamp(number("army_mode_coe", v.army_mode_coe), -100000.0f, 100000.0f);
	v.army_chargemode = std::clamp(number("army_chargemode", v.army_chargemode), -100000.0f, 100000.0f);
	v.army_attackmode = std::clamp(number("army_attackmode", v.army_attackmode), -100000.0f, 100000.0f);
	v.army_raidback = std::clamp(number("army_raidback", v.army_raidback), 0.0f, 100.0f);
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
	const Variant test_target = t.get("test_special_target", false);
	u.test_special_target = test_target.get_type() == Variant::BOOL && (bool)test_target;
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
	const Variant strength_value = t.get("strength", Variant());   // 全軍の撤退で比べる戦力（原作 0x587CC0）
	if (strength_value.get_type() == Variant::FLOAT || strength_value.get_type() == Variant::INT) {
		const double strength = strength_value;
		if (std::isfinite(strength) && strength > 0.0) u.army_strength = (float)std::min(strength, 1.0e9);
	}
	const Variant retreat_speed_value = t.get("retreat_speed", Variant());
	if (retreat_speed_value.get_type() == Variant::FLOAT || retreat_speed_value.get_type() == Variant::INT) {
		const double speed = retreat_speed_value;
		if (std::isfinite(speed) && speed >= 0.1 && speed <= 10.0) u.retreat_speed = (float)speed;
	}
	u.ranged = (bool)t.get("ranged", false);
	u.friendly_fire = std::clamp((int)t.get("friendly_fire", 0), 0, 2);   // 0=味方に当たらない 1=味方の建物だけ 2=兵も建物も
	u.fly = String(t.get("move", "foot")) == "fly";
	const int summon_max = (int)t.get("summon_max", 0);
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
	u.move_tuning.cavalry_range = move_px("cavalry_range", 0.0f);   // 距離を保つ（#2425）。0 = 使わない
	// 原作 0x57F20B の個人上限は直接召喚に適用。弾起点 0x54DF15 では
	// 所属数だけを見る。旧作品は指定済みの上限を連鎖でも使い、未指定なら12。
	const bool direct_limit = (bool)t.get("_classic_direct_limit", false);
	u.classic_summon_max_set = !direct_limit && summon_max > 0;
	u.classic_summon_max = direct_limit ? std::max(0, summon_max) : (summon_max > 0 ? summon_max : 12);
	u.classic_opening_summon = (bool)t.get("_classic_opening_summon", false);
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

bool BattleNative::set_unit_type_chain_effect(int type, int slot, int def) {
	return battle.set_unit_type_chain_effect(type, slot, def);
}

bool BattleNative::set_unit_type_homing_child_slot_effect(int type, int slot, int def) {
	return battle.set_unit_type_homing_child_slot_effect(type, slot, def);
}

bool BattleNative::set_unit_type_homing_child_effect(int type, int def) {
	return battle.set_unit_type_homing_child_effect(type, def);
}

void BattleNative::set_unit_type_resist(int type, const PackedFloat32Array &resist) {
	std::vector<float> r(resist.size());
	for (int i = 0; i < resist.size(); i++) r[i] = resist[i];
	battle.set_unit_type_resist(type, r);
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
	const float unit_scale = (float)d.get("classic_move_scale", 1);
	v.classic_move_scale = std::isfinite(unit_scale) && unit_scale > 0 ? unit_scale : 1.0f;
	const float action_speed = (float)d.get("action_speed", -1);
	v.action_speed = std::isfinite(action_speed) && action_speed >= 0.0f ? action_speed : -1.0f;
	// 魔力と回復（§4、段階③）。数でない・負は 0（技の消費の -1 も 0 = 消費なし）。
	const auto non_negative = [&d](const char *key) {
		const float value = (float)d.get(key, 0);
		return std::isfinite(value) ? std::max(0.0f, value) : 0.0f;
	};
	v.mp = non_negative("mp");
	// hprec・mprec は負も残す（#2108、原作 0x57DF90：負なら行動の回ごとに減り、HP が負で倒れる）。数でなければ 0。
	const auto finite_or_zero = [&d](const char *key) {
		const float value = (float)d.get(key, 0);
		return std::isfinite(value) ? std::max(-1e9f, std::min(1e9f, value)) : 0.0f;
	};
	v.hprec = finite_or_zero("hprec");
	// 勇敢さ（原作 brave、#2425 の先制の確率 %）。書いていなければ 50（原作 0x585430 の既定）。
	const float brave = (float)d.get("brave", 50);
	v.brave = std::isfinite(brave) ? (int)std::lround(std::clamp(brave, -1000.0f, 1000.0f)) : 50;
	v.mprec = finite_or_zero("mprec");
	// 技の mp（#2092）：負は「使うと MP が増える」（原作 MP −= mp）。数でなければ 0。
	const float skill_mp = (float)d.get("skill_mp", 0);
	v.skill_mp = std::isfinite(skill_mp) ? std::clamp(skill_mp, -1.0e9f, 1.0e9f) : 0.0f;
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
	// 戦闘中に上げ下げできる幅 %（#2037、原作の attack_max など）。UnitStat の番号の順の配列。
	const PackedInt32Array stat_max = d.get("stat_max", PackedInt32Array());
	for (int i = 0; i < stat_max.size() && i < vx::STAT_COUNT; i++) v.stat_max_pct[i] = (int16_t)std::clamp((int)stat_max[i], -1000, 10000);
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

bool BattleNative::set_unit_type_notify_cast(int type, bool on) {
	return battle.set_unit_type_notify_cast(type, on);
}

void BattleNative::set_unit_type_move(int type, int mt) {
	battle.set_unit_type_move(type, mt);
}
