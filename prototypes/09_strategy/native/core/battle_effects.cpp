// 効果（状態の変化）：毒・速さが上がる・狙われない など、ユニットに付いて時間で消えるもの。
// ・apply_effect・add_stacks：効果を付ける（重ね掛けの決まり）。resist_of：耐性。
// ・update_effects：1刻みに1回、効果の時間を進め、効果の Lua（定期の合図）を呼ぶ。
// ・try_endure（踏みとどまる）・untargetable（狙われない）・set_unit_skill_sealed（技を封じる）。
// 効果の種類はデータ（data/effects.json）で足せる。仕組み自体を変えるときにここを触る。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

bool Battle::set_unit_type_on_hit_effect(int type, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) {
		return false;
	}
	types[type].on_hit_effect = def;
	return true;
}

bool Battle::set_unit_type_chain_effect(int type, int slot, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) return false;
	auto &options = types[type].chain_options;
	if (slot < 0 || slot >= (int)options.size()) return false;
	options[slot].effect = def;
	return true;
}

bool Battle::set_unit_type_homing_child_slot_effect(int type, int slot, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) return false;
	auto &info = types[type];
	if (slot < 0 || slot >= HOMING_CHILD_OPTIONS * 3) return false;
	const int route = slot / HOMING_CHILD_OPTIONS;
	auto &options = route == 0 ? info.homing_child_options : info.terminal_children[route - 1].options;
	slot %= HOMING_CHILD_OPTIONS;
	if (slot < 0 || slot >= (int)options.size()) return false;
	options[slot].effect = def;
	return true;
}

bool Battle::set_unit_type_homing_child_effect(int type, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()
			|| types[type].homing_child.speed <= 0) return false;
	types[type].homing_child_effect = def;
	return true;
}

bool Battle::set_unit_type_field_option_effect(int type, int channel, int slot, int def) {
	if (type < 0 || type >= (int)types.size() || channel < 0 || channel >= 3
			|| def < 0 || def >= (int)effect_defs.size()) return false;
	auto &options = types[type].field_groups[channel].options;
	if (slot < 0 || slot >= (int)options.size()) return false;
	options[slot].effect = def;
	return true;
}

bool Battle::set_unit_type_impact_field_effect(int type, int def, int channel) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) {
		return false;
	}
	UnitType &unit_type = types[type];
	const GroundFieldDef &field = channel == 2 ? unit_type.flight_field :
			(channel == 1 ? unit_type.range_end_field : unit_type.impact_field);
	if (field.radius <= 0) return false;
	int &effect = channel == 2 ? unit_type.flight_field_effect :
			(channel == 1 ? unit_type.range_end_field_effect : unit_type.impact_field_effect);
	effect = def;
	return true;
}

float Battle::resist_of(const Unit &u, const EffectDef &d) const {
	const UnitType &t = types[u.type];
	if (d.resist < 0 || d.resist >= (int)t.resist.size()) {
		return 0.0f;
	}
	return t.resist[d.resist];
}

// 効果を stacks 重かける。ground = 地形・効果範囲から（飛んでいて fly_immune ならかからない）
// permanent（合図 HA）：時間で切れない（expire_tick = EXPIRE_NEVER）。重ねがけでも max のままなので切れない。
void Battle::add_stacks(Unit &u, int def, int stacks, bool ground, bool permanent) {
	if (def < 0 || def >= (int)effect_defs.size() || stacks <= 0) {
		return;
	}
	const EffectDef &d = effect_defs[def];
	if (ground && u.fly && d.fly_immune) {
		return;
	}
	if (resist_of(u, d) >= 1.0f) {
		return;
	}
	int expire = d.duration_ticks > 0 ? tick + d.duration_ticks : tick + d.period_ticks + 1;
	if (permanent) expire = EXPIRE_NEVER;
	size_t k = 0;
	while (k < u.active.size() && u.active[k].def < def) {
		k++;
	}
	if (k < u.active.size() && u.active[k].def == def) {
		ActiveEffect &a = u.active[k];
		if (d.stack == 0) {
			a.stacks = std::min(d.max_stacks, a.stacks + stacks);
		} else if (d.stack == 1) {
			a.stacks = std::max(a.stacks, std::min(d.max_stacks, stacks));
		} else {
			a.stacks = 1;
		}
		a.expire_tick = std::max(a.expire_tick, expire);
		return;
	}
	ActiveEffect a;
	a.def = def;
	a.stacks = d.stack == 2 ? 1 : std::min(d.max_stacks, stacks);
	a.expire_tick = expire;
	a.modifier_applied = false;
	u.active.insert(u.active.begin() + (long)k, a);
}

void Battle::apply_effect(int unit, int def, int stacks, bool permanent) {
	if (unit >= 0 && unit < (int)units.size() && units[unit].alive) {
		add_stacks(units[unit], def, stacks, false, permanent);
	}
}

bool Battle::set_unit_type_notify_cast(int type, bool on) {
	if (type < 0 || type >= (int)types.size()) return false;
	types[type].notify_cast = on;
	return true;
}

bool Battle::set_effect_def_endure(int def, bool on) {
	if (def < 0 || def >= (int)effect_defs.size()) return false;
	effect_defs[def].endure = on;
	return true;
}

bool Battle::set_effect_def_untargetable(int def, bool on) {
	if (def < 0 || def >= (int)effect_defs.size()) return false;
	effect_defs[def].untargetable = on;
	has_untargetable_defs = std::any_of(effect_defs.begin(), effect_defs.end(), [](const EffectDef &d) { return d.untargetable; });
	return true;
}

bool Battle::untargetable(const Unit &u) const {
	if (!has_untargetable_defs) return false;
	for (const ActiveEffect &a : u.active) {
		if (a.stacks > 0 && a.def >= 0 && a.def < (int)effect_defs.size() && effect_defs[a.def].untargetable) return true;
	}
	return false;
}

bool Battle::effect_ailment(const Unit &u, int which) const {
	if (!has_ailment_defs) return false;
	for (const ActiveEffect &a : u.active) {
		if (a.stacks <= 0 || a.def < 0 || a.def >= (int)effect_defs.size()) continue;
		const EffectDef &d = effect_defs[a.def];
		if (which == AIL_STUN ? d.stun : which == AIL_SILENCE ? d.silence : d.confuse) return true;
	}
	return false;
}

void Battle::note_cast(const Unit &u, int target, int cast_type) {
	if (cast_type < 0 || cast_type >= (int)types.size() || !types[cast_type].notify_cast) return;
	events.push_back({EV_CAST, u.id, target, 0, 0.0f, cast_type});
}

// 踏みとどまる（合図 HA、BATTLE-HOOKS.md §5）：建物でなく生きている人に endure の状態があれば
// （状態の番号の小さい順の最初の1つ）、1重減らして（0 なら外す）体力1で残し、EV_ENDURE を出す。
bool Battle::try_endure(Unit &o) {
	if (!o.alive || o.fixed) return false;
	for (ActiveEffect &a : o.active) {
		if (a.def < 0 || a.def >= (int)effect_defs.size() || !effect_defs[a.def].endure || a.stacks <= 0) continue;
		const int def = a.def;
		a.stacks--;
		if (a.stacks <= 0) remove_effect(o.id, def);   // 補正も外す
		o.hp = std::min(1.0f, o.max_hp);
		events.push_back({EV_ENDURE, o.id, def, 0, 0.0f, -1});
		return true;
	}
	return false;
}

// 残っている効果を番号順に合成する。解除時にも体力の周期処理を再実行せず補正だけを戻せる。
struct EffectModifiers {
	float speed = 1, attack = 1, cooldown = 1, defense = 0, range = 0;

	void add(const EffectDef &d, float f) {
		speed *= 1.0f + (d.speed_mul - 1.0f) * f;
		attack *= 1.0f + (d.atk_mul - 1.0f) * f;
		cooldown *= 1.0f + (d.cooldown_mul - 1.0f) * f;
		defense += d.def_add * f;
		range += d.range_add * f;
	}

	void store(Unit &u) const {
		u.m_speed = speed;
		u.m_atk = attack;
		u.m_cooldown = cooldown;
		u.m_def = defense;
		u.m_range = range;
	}
};

bool Battle::set_unit_skill_sealed(int unit, bool sealed) {
	if (unit < 0 || unit >= (int)units.size()) return false;
	units[unit].skill_sealed = sealed;
	return true;
}

bool Battle::remove_effect(int unit, int def) {
	if (unit < 0 || unit >= (int)units.size() || def < 0 || def >= (int)effect_defs.size()) {
		return false;
	}
	Unit &u = units[unit];
	if (!u.alive || u.fixed) {
		return false;
	}
	auto found = std::lower_bound(u.active.begin(), u.active.end(), def,
			[](const ActiveEffect &effect, int id) { return effect.def < id; });
	if (found == u.active.end() || found->def != def) {
		return false;
	}
	const bool applied = found->modifier_applied;
	u.active.erase(found);
	if (!applied) {
		return true;
	}
	EffectModifiers mods;
	for (const ActiveEffect &a : u.active) {
		if (!a.modifier_applied) {
			continue;
		}
		const EffectDef &d = effect_defs[a.def];
		mods.add(d, 1.0f - resist_of(u, d));
	}
	mods.store(u);
	return true;
}

// 毎刻み：古い効果を消す → 地形・印・効果範囲からかける → 体力の増減 → 数値の計算し直し（ユニットの番号の順）
void Battle::update_effects(const uint8_t *scripted_effects, size_t scripted_count, const EffectPulseHandler &evaluate) {
	if (effect_defs.empty()) {
		return;
	}
	for (Unit &u : units) {
		if (!u.alive) {
			continue;
		}
		// 1) 古い効果を消す
		for (size_t k = 0; k < u.active.size();) {
			if (tick >= u.active[k].expire_tick) {
				u.active.erase(u.active.begin() + (long)k);
			} else {
				k++;
			}
		}
		// 2) 地形・印・効果範囲からかける（それぞれの効果の間隔が来た刻みだけ）
		int c = cidx(u.pos);
		int kind = c < (int)cell_kind.size() ? cell_kind[c] : -1;
		if (kind >= 0 && kind < (int)terrain_kinds.size()) {
			const TerrainKind &tk = terrain_kinds[kind];
			for (const EffectApply &ap : tk.applies) {
				if (ap.def >= 0 && ap.def < (int)effect_defs.size() && tick % effect_defs[ap.def].period_ticks == 0) {
					add_stacks(u, ap.def, ap.stacks, true);
				}
			}
			for (const auto &ta : types[u.type].tag_applies) {
				if (ta.first >= 0 && ta.first < 32 && (tk.tags & (1u << ta.first)) != 0) {
					const EffectApply &ap = ta.second;
					if (ap.def >= 0 && ap.def < (int)effect_defs.size() && tick % effect_defs[ap.def].period_ticks == 0) {
						add_stacks(u, ap.def, ap.stacks, false);
					}
				}
			}
		}
		for (const Zone &z : zones) {
			if (z.effect_def < 0 || z.effect_def >= (int)effect_defs.size() || tick % effect_defs[z.effect_def].period_ticks != 0) {
				continue;
			}
			bool in;
			if (z.shape == 0) {
				in = (u.pos - Vec2(z.cx, z.cy)).length_sq() <= z.r * z.r;
			} else {
				int x = (int)std::floor(u.pos.x), y = (int)std::floor(u.pos.y);
				in = x >= z.x0 && x <= z.x1 && y >= z.y0 && y <= z.y1;
			}
			if (in) {
				add_stacks(u, z.effect_def, z.stacks, true);
			}
		}
		// 3) 体力の増減と、4) 数値の計算し直し
		EffectModifiers mods;
		float hp_change = 0;
		for (ActiveEffect &a : u.active) {
			const EffectDef &d = effect_defs[a.def];
			float f = 1.0f - resist_of(u, d);
			const bool scripted = scripted_effects && (size_t)a.def < scripted_count && scripted_effects[a.def];
			if (scripted && tick % d.period_ticks == 0) {
				hp_change += evaluate({a.def, u.id, tick, a.stacks, u.hp, u.max_hp}) * f;
			} else if (!scripted && d.hp_per_period != 0.0f && tick % d.period_ticks == 0) {
				hp_change += d.hp_per_period * (float)a.stacks * f;
			}
			mods.add(d, f);
			a.modifier_applied = true;
		}
		mods.store(u);
		if (hp_change != 0.0f) {
			u.hp = std::min(u.max_hp, u.hp + hp_change);
			Event e;
			e.type = EV_EFFECT;
			e.a = -1;
			e.b = u.id;
			e.value = hp_change;
			events.push_back(e);
			if (u.hp <= 0.0f) {
				kill(u);
			}
		}
	}
}

} // namespace vx
