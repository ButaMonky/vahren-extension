// 攻撃と被害：当たるか・ダメージの式・倒れる。
// ・attack：1回の攻撃を当てる（ダメージの式そのものは能力の計算の型 battle_combat_*.cpp に聞く）。
// ・vt_*：原作式の能力（rules.combat="vt"、仕様 docs/codex/tasks/BATTLE-VT-COMBAT.md）の強さ・行動の速さ・回復・状態異常。
// ・adjust_hp・kill・deactivate_unit：HP を変える・倒す・場から外す。
// ダメージの式・ステータスを差し替えたいときは battle_combat.h（能力の計算の型）を見る。原作式の技の弾は vt_damage_of を直接使う。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

// 光線の発射点のずれを、人材・地点の両方の射程に含める。
bool Battle::beam_reaches(const Unit &source, const UnitType &type, Vec2 point, float radius) const {
	const Vec2 delta = point - source.pos;
	const Vec2 heading = delta.length_sq() > 0 ? delta.normalized() : source.facing;
	const InstantBeam beam = make_instant_beam(source, type, heading);
	const Vec2 shift = beam.origin - source.pos;
	const double end = shift.x * beam.direction.x + shift.y * beam.direction.y + beam.distance + beam.width * 0.5;
	return beam.distance > 0 && delta.length() - radius <= end;
}

bool Battle::can_aim_at(const Unit &source, Vec2 point, int profile) const {
	if (!in_map(point)) return false;
	const UnitType &type = types[profile < 0 ? source.type : profile];
	if (!type.ranged || type.homing.speed > 0 || type.chain.speed > 0) return false;
	const bool straight = type.piercing.speed > 0 || type.ricochet.speed > 0;
	if (!straight && type.instant_beam.width > 0) return beam_reaches(source, type, point, 0);
	if (!straight && type.area_burst.windup <= 0 && type.ground_field.duration <= 0) return false;
	const int height_difference = std::max(0, source.h - hts[cidx(point)]);
	const float reach = type.reach + source.m_range + rules.ranged_range_per_step * (float)height_difference;
	return source.pos.distance_to(point) - source.radius <= reach;
}

bool Battle::can_attack(const Unit &u, const Unit &o, float reach_bonus, bool current_height, int profile, AttackScan *scan) const {
	const UnitType &t = types[profile < 0 ? u.type : profile];
	if (t.instant_beam.width > 0) return beam_reaches(u, t, o.pos, o.radius);
	const float distance = scan && scan->range_target == o.id ? scan->range : u.pos.distance_to(o.pos);
	if (scan) { scan->range_target = o.id; scan->range = distance; }
	float gap = distance - u.radius - o.radius;
	const int dh = current_height ? floor_h(u, cidx(u.pos)) - floor_h(o, cidx(o.pos)) : u.h - o.h;
	float reach = t.reach + u.m_range + reach_bonus;
	if (t.ranged) {
		reach += rules.ranged_range_per_step * (float)std::max(0, dh);
	} else if (!o.fixed && (std::abs(dh) > rules.melee_max_height_diff || split_layers(u, o))) {
		return false;   // 建物（城壁など）は根元を叩けるので、高さの差を見ない。橋の上と下（#49）は近接では届かない
	}
	return gap <= reach;
}

void Battle::attack(Unit &u, Unit &o, bool impact_only, float atk_factor, int extra_flags, int effect_override, int profile) {
	const UnitType &t = types[profile < 0 ? u.type : profile];
	int dh = std::clamp(u.h - o.h, 0, rules.high_ground_damage_max_steps);
	float high = 1.0f + rules.high_ground_damage_per_step * (float)dh;
	// ダメージの式は能力の計算の型に聞く（Ex 式は battle_combat_ex.cpp、原作式は battle_combat_vt.cpp）。
	float dmg = combat().hit_damage(*this, u, o, t, atk_factor, high);
	// 物の遮蔽（cover、#3118）：遠くからの攻撃（兵種・技が ranged）で敵の兵に当たるときだけ減らす。近接・建物・味方には効かない。
	//   決まりは battle_shot_block.cpp の shot_cover_factor。遮蔽の物が地図に無ければ掛けない（今までと同じ）。
	if (t.ranged && !shot_cover.empty() && u.team != o.team && !o.fixed && dmg > 0.0f) {
		dmg *= shot_cover_factor(u, o);
	}
	o.hp -= dmg;
	cavalry_hurt(o);   // 撃たれて生き残ったら、騎兵などが下がる時間を始める（cavalry_range）
	Event e;
	e.type = EV_HIT;
	e.a = u.id;
	e.b = o.id;
	e.flags = (t.ranged ? 1 : 0) | (dh > 0 ? 2 : 0) | (impact_only ? HIT_IMPACT_ONLY : 0) | extra_flags;
	e.value = dmg;
	e.cast_profile = profile;
	events.push_back(e);
	const int effect = effect_override == GROUND_FIELD_SOURCE_EFFECT ? t.on_hit_effect : effect_override;
	if (o.hp <= 0.0f) {
		kill(o);
	} else if (effect >= 0 && (extra_flags & HIT_SECONDARY) == 0 && o.alive && !o.fixed && o.team != u.team) {
		// 確実に命中した直接攻撃なので、地面の効果の飛行免除や追加の乱数は使わない。
		add_stacks(o, effect, 1, false);
	}
	// 当たった後の型ごとの処理（原作式なら技の add＝状態異常・吸血・魔吸・即死）。Ex 式は何もしない（乱数も引かない）。
	combat().after_hit(*this, u, o, t, extra_flags);
}

// 状態異常の掛かり方（§5、段階④。解析の要約が正、細部は §5 の式）。乱数の順：
//   発動確率（add_per が 100 未満のときだけ 1 回）→ 状態ごとに［耐性の α² の判定（α が 1 以上・即死以外）→
//   量の乱数 2 回（攻め側・受け側）→ 即死だけ 0〜10 の乱数］。
// 量 = 攻め側の dext × 修正値(α) × 乱数(status_min〜max) − 受け側の dext × 乱数(status_guard_min〜max)。0 以下は何もしない。
void Battle::vt_apply_status(Unit &u, Unit &o, const UnitType &t) {
	const Rules::Vt &v = rules.vt;
	const VtStats &s = t.vt;
	if (s.add_per < 100.0f && (float)vt_roll(100) >= s.add_per) return;
	const UnitType &ot = types[o.type];
	const float attacker_dext = unit_stat(u, types[u.type], STAT_DEXT), target_dext = unit_stat(o, ot, STAT_DEXT);
	for (size_t k = 0; k < s.add_kind.size(); k++) {
		const int kind = s.add_kind[k];
		const int alpha = std::clamp(ot.vt.consti_of(k < s.add_attr.size() ? s.add_attr[k] : -1), 0, VT_CONSTI_MAX);
		if (alpha >= VT_CONSTI_MAX) continue;   // α＝10 は掛からない
		if (kind != VT_ST_DEATH && alpha > 0 && vt_roll(100) < alpha * alpha) continue;
		const float c1 = rng.range(v.status_min, v.status_max);
		const float c2 = rng.range(v.status_guard_min, v.status_guard_max);
		const float amount = attacker_dext * v.status_rate[alpha] * c1 - target_dext * c2;
		if (!(amount > 0.0f)) continue;
		if (kind >= 0 && kind < VT_STATUS_COUNT) {
			float &value = o.vt_status[kind];
			value = std::max(v.status_floor, value - amount);
			note_cure(o, kind);
			if (value < 0.0f) vt_hold_effect(o, v.status_effect[kind]);
		} else if (kind == VT_ST_SUCK) {
			// 吸血：量だけ受け側の体力を奪い、攻め側の体力に足す（最大まで）。
			const float taken = std::min(amount, std::max(0.0f, o.hp));
			o.hp -= taken;
			events.push_back({EV_EFFECT, -1, o.id, 0, -taken, -1});
			if (u.alive && u.hp < u.max_hp) {
				const float gained = std::min(taken, u.max_hp - u.hp);
				u.hp += gained;
				events.push_back({EV_EFFECT, -1, u.id, 0, gained, -1});
			}
			if (o.hp <= 0.0f) {
				kill(o);
				return;
			}
		} else if (kind == VT_ST_MAGSUCK) {
			// 魔吸：量だけ受け側の魔力を奪い、攻め側の魔力に足す（最大まで）。
			const float taken = std::min(amount, std::max(0.0f, o.vt_mp));
			o.vt_mp -= taken;
			if (u.alive) u.vt_mp = vt_mp_add_capped(u.vt_mp, taken, types[u.type].vt.mp);
		} else if (kind == VT_ST_DEATH) {
			// 即死：量が境目を超え、0〜10 の乱数が耐性の段階以上なら倒す。
			if (amount > v.death_threshold && vt_roll(VT_CONSTI_MAX + 1) >= alpha) {
				events.push_back({EV_EFFECT, -1, o.id, 0, -o.hp, -1});
				o.hp = 0.0f;
				kill(o);
				return;
			}
		}
	}
}

// 原作式の技の当たりで状態を掛ける（#1894。原作 0x55119B〜0x55147A、本体 0x578B70）。乱数の順：
//   add_per（いつも1回）→［add2 から1つなら候補の乱数］→ 候補ごとに［耐性 r の r² の判定 → 量の乱数2回 →（即死なら 0〜9）］。
// 差 = round(攻め側 dext × 修正値(r) × 乱数) − round(受け側 dext × 乱数)。10 を超えたときだけ掛ける（原作の境目）。
void Battle::classic_apply_status(Unit &u, Unit &o, const ClassicPart &p, float dmg) {
	if (!rules.vt.enabled || p.add_kind.empty() || !o.alive || o.fixed) return;
	const Rules::Vt &v = rules.vt;
	if (vt_roll(100) >= std::clamp(p.add_per, 0, 100)) return;
	size_t first = 0, last = p.add_kind.size();
	if (p.add_pick == 2 && last == 1) {
		// Original post-damage add2 draws even with exactly one eligible candidate.
		(void)vt_roll(1);
	} else if (p.add_pick == 1 && last > 1) {
		first = (size_t)vt_roll((int)last);
		last = first + 1;
	}
	const UnitType &ot = types[o.type];
	const float attacker_dext = unit_stat(u, types[u.type], STAT_DEXT), target_dext = unit_stat(o, ot, STAT_DEXT);
	for (size_t k = first; k < last; k++) {
		const int kind = p.add_kind[k];
		const int r = std::clamp(ot.vt.consti_of(k < p.add_attr.size() ? p.add_attr[k] : -1), 0, VT_CONSTI_MAX);
		if (vt_roll(100) < r * r) continue;   // r＝10 は必ず飛ばす
		const float att = std::floor(attacker_dext * v.status_rate[r] * rng.range(v.status_min, v.status_max) + 0.5f);
		const float def = std::floor(target_dext * rng.range(v.status_guard_min, v.status_guard_max) + 0.5f);
		const float score = att - def;
		if (!(score > 10.0f)) continue;
		if (kind >= 0 && kind < VT_STATUS_COUNT) {
			float &value = o.vt_status[kind];
			value = std::max(v.status_floor, value - score);
			note_cure(o, kind);
			if (value < 0.0f) vt_hold_effect(o, v.status_effect[kind]);
		} else if (kind == VT_ST_SUCK) {
			// 吸血（原作）：撃ち手の体力を max(10, ダメージ) 戻す。相手の体力は減らさない。
			// 戻せる残り（最大体力 × heal_max%、0 は最大体力、負は戻らない）が正の間だけ。戻した量の半分を残りから引く。
			if (u.alive && classic_heal_room(u) > 0.0f && u.hp < u.max_hp) {
				const float gained = std::min(std::max(10.0f, dmg), u.max_hp - u.hp);
				u.hp += gained;
				u.classic_suck_used += gained * 0.5f;
				events.push_back({EV_EFFECT, -1, u.id, 0, gained, -1});
			}
		} else if (kind == VT_ST_MAGSUCK) {
			// 魔力吸収（原作 0x578B70）：差の分だけ相手の魔力を減らし、撃ち手に足す。どちらも止めない
			//   （相手は負にもなり、撃ち手は最大を超えて貯まる。負の魔力は自然回復で戻るまで技を撃てない）。
			o.vt_mp -= score;
			if (u.alive) u.vt_mp += score;
		} else if (kind == VT_ST_DEATH) {
			// 即死（原作）：差が境目（unit_status_death）を超え、0〜9 の乱数が耐性 r 以上なら倒す。
			if (score > v.death_threshold && vt_roll(10) >= r) {
				events.push_back({EV_EFFECT, -1, o.id, 0, -o.hp, -1});
				o.hp = 0.0f;
				kill(o);
				return;
			}
		}
	}
}

// 掛かっている間は効果を保つ：無ければ1重かけ、消える刻みを「次の間隔の後」より前にしない。
void Battle::vt_hold_effect(Unit &u, int def) {
	if (def < 0 || def >= (int)effect_defs.size()) return;
	const int keep = tick + effect_defs[def].period_ticks + 1;
	auto it = std::find_if(u.active.begin(), u.active.end(), [def](const ActiveEffect &a) { return a.def == def; });
	if (it == u.active.end()) {
		add_stacks(u, def, 1, false);
		it = std::find_if(u.active.begin(), u.active.end(), [def](const ActiveEffect &a) { return a.def == def; });
		if (it != u.active.end()) it->expire_tick = keep;   // 掛け始めは効果の duration ではなく、状態の値で長さを決める
		return;
	}
	it->expire_tick = std::max(it->expire_tick, keep);
}

// 刻みごとに状態の値を 1秒あたり status_recover だけ満タンへ戻す（麻痺・石化の間も戻る）。乱数は引かない。
void Battle::vt_update_status() {
	const Rules::Vt &v = rules.vt;
	const float back = v.status_recover * dt;
	for (Unit &u : units) {
		if (!u.alive || u.fixed) continue;
		for (int k = 0; k < VT_STATUS_COUNT; k++) {
			float &value = u.vt_status[k];
			if (value >= v.status_hp) continue;
			value = std::min(v.status_hp, value + back);
			if (value < 0.0f) vt_hold_effect(u, v.status_effect[k]);
		}
	}
}

// 新方式の「強さ」＝威力の元 × str%（攻撃側の能力は使い手の兵種＋成長の加算）。固定は pct そのもの。
float Battle::vt_strength(const Unit &u, const UnitType &t) const { return vt_strength_of(u, t.vt); }

float Battle::vt_strength_of(const Unit &u, const VtStats &sv, bool classic) const {
	const UnitType &ct = types[u.type];
	const float attack = unit_stat(u, ct, STAT_ATTACK), magic = unit_stat(u, ct, STAT_MAGIC), dext = unit_stat(u, ct, STAT_DEXT);
	const float pct = sv.str_pct / 100.0f;
	// 原作 0x550D80（研究 §9.1）。混合威力の係数の和は2。省略で両方が1、
	// 明示の0は第2能力だけを2倍にする。原作式以外の技は従来の配分を保つ。
	if (classic && (sv.str_type == VT_STR_ATTACK_MAGIC || sv.str_type == VT_STR_ATTACK_DEXT ||
			sv.str_type == VT_STR_MAGIC_DEXT)) {
		const double first = sv.str_type == VT_STR_MAGIC_DEXT ? magic : attack;
		const double second = sv.str_type == VT_STR_ATTACK_MAGIC ? magic : dext;
		const double ratio = sv.str_ratio < 0 ? 1.0 : sv.str_ratio / 100.0;
		return (float)std::trunc((first * ratio + second * (2.0 - ratio)) * (sv.str_pct / 100.0) + 0.5);
	}
	switch (sv.str_type) {
		case VT_STR_MAGIC: return magic * pct;
		case VT_STR_ATTACK_MAGIC: {
			if (sv.str_ratio < 0) return (attack + magic) * pct;
			const float ratio = std::clamp(sv.str_ratio, 0.0f, 100.0f) / 100.0f;
			return (attack * ratio + magic * (1.0f - ratio)) * pct;
		}
		case VT_STR_ATTACK_DEXT: return (attack + dext) * pct;
		case VT_STR_MAGIC_DEXT: return (magic + dext) * pct;
		case VT_STR_FIXED: case VT_STR_FIXED_VT_ORIGINAL: return sv.str_pct;
		default: return attack * pct;   // attack、または書いていない（attack×100%）
	}
}

// 新方式のダメージ（高い所の補正の前）。乱数は c1（攻撃側）→ c2（守り側）の順に2回だけ引く。
// 致死・無効・str 0・固定は乱数を引かない。
// 行動の速さ（§2）。書いていなければ、今の cooldown 秒ごとに技を使える値（境目 ÷ (cooldown × 100)）。
float Battle::vt_action_speed(const UnitType &t) const {
	if (t.vt.action_speed >= 0.0f) return t.vt.action_speed;
	return rules.vt.action_border / (std::max(t.cooldown, dt) * 100.0f);
}

// 行動の回の自然回復（§3.2・§4）：体力に hprec、魔力に mprec を足す（最大まで）。倒れた兵・建物は除く。
// 毒の間は hprec、沈黙の間は mprec を足さない（判定の入口だけ。状態異常は段階④）。乱数は引かない。
void Battle::vt_regen(Unit &u) {
	if (!rules.vt.enabled || !u.alive || u.fixed) return;
	const VtStats &v = types[u.type].vt;
	// 原作式の毒（#1894、原作 0x57BAD8）：行動の回ごとに 最大体力 × poison_per% を減らす（0 で止めて倒れる）。
	if (rules.vt.poison_per > 0.0f && vt_has_status(u, VT_ST_POISON)) {
		const float loss = std::min(u.hp, std::floor(u.max_hp * rules.vt.poison_per * 0.01f));
		if (loss > 0.0f) {
			u.hp -= loss;
			events.push_back({EV_EFFECT, -1, u.id, 0, -loss, -1});
			if (u.hp <= 0.0f) {
				u.hp = 0.0f;
				kill(u);
				return;
			}
		}
	}
	const float hprec = unit_stat(u, types[u.type], STAT_HPREC), mprec = unit_stat(u, types[u.type], STAT_MPREC);
	if (hprec > 0.0f && u.hp < u.max_hp && !vt_regen_hp_blocked(u)) u.hp = std::min(u.max_hp, u.hp + hprec);
	// 負の hprec（#2108、原作 0x57DF90）：毒でも行動の回ごとに減らす。HP が 0 以下で倒れる（原作は負で倒れる。Ex は 0 を残さない）。
	if (hprec < 0.0f) {
		u.hp += hprec;
		events.push_back({EV_EFFECT, -1, u.id, 0, hprec, -1});
		if (u.hp <= 0.0f) {
			u.hp = 0.0f;
			kill(u);
			return;
		}
	}
	const float mp_max = std::max(0.0f, v.mp);
	if (mprec > 0.0f && u.vt_mp < mp_max && !vt_regen_mp_blocked(u)) u.vt_mp = std::min(mp_max, u.vt_mp + mprec);
	// 負の mprec（#2108）：沈黙でも減らし、0 で止める（原作は 0〜最大MP）。
	if (mprec < 0.0f) u.vt_mp = std::max(0.0f, u.vt_mp + mprec);
	// 原作式：行動の回ごとに状態の値を戻す（#1894、原作 0x57DF90 の unit_status_rec。満タンで止める）。
	vt_recover_status_on_action(u);
}

void Battle::vt_recover_status_on_action(Unit &u) {
	if (rules.vt.status_recover_action > 0.0f) {
		for (int k = 0; k < VT_STATUS_COUNT; k++) {
			float &value = u.vt_status[k];
			if (value < rules.vt.status_hp) value = std::min(rules.vt.status_hp, value + rules.vt.status_recover_action);
		}
	}
}

// 新方式で、移動の命令（ORDER_MOVE）を受けた部隊が歩いている間か。旧方式は常に偽。
bool Battle::vt_walking(const Unit &u) const {
	return rules.vt.enabled && !u.fixed && u.squad >= 0 && u.squad < (int)squads.size() &&
			squads[u.squad].order == ORDER_MOVE;
}

float Battle::vt_damage(const Unit &u, const Unit &o, const UnitType &t, float atk_factor) {
	return vt_damage_of(u, o, t.vt, t.reach, atk_factor);
}

// 技の欄（VtStats）と射程を直接渡す形。原作式の技の部品（#1493）もこれを使う。
float Battle::vt_damage_of(const Unit &u, const Unit &o, const VtStats &sv, float skill_reach, float atk_factor, bool classic) {
	const Rules::Vt &v = rules.vt;
	const UnitType &ot = types[o.type];
	const int stage = std::clamp(ot.vt.consti_of(sv.attr), 0, VT_CONSTI_MAX);
	if (stage == 0) return v.lethal_damage;
	if (stage == VT_CONSTI_MAX || sv.str_pct == 0) return 0.0f;
	const float rate = v.consti_rate[stage];
	// 遠い相手ほど弱まる：f = clamp((射程 − 距離) ÷ (射程 − adjust), 0, 1)。
	float far = 1.0f;
	if (sv.range_adjust > 0) {
		const float reach = skill_reach + u.m_range;
		if (reach > sv.range_adjust) {
			const float gap = std::max(0.0f, u.pos.distance_to(o.pos) - u.radius - o.radius);
			far = std::clamp((reach - gap) / (reach - sv.range_adjust), 0.0f, 1.0f);
		}
	}
	if (sv.str_type == VT_STR_FIXED || sv.str_type == VT_STR_FIXED_VT_ORIGINAL) {
		// Opt-in is per imported Classic part. Immunity and zero/negative rules remain above/legacy.
		if (classic && sv.str_type == VT_STR_FIXED_VT_ORIGINAL && sv.str_pct > 0.0f)
			return (float)std::trunc((double)sv.str_pct + 0.5) * atk_factor * far;
		// 固定：round(倍率 × 100)。守りを引かず、最低値もない。
		return (float)std::round((double)(sv.str_pct / 100.0f * rate * atk_factor * 100.0f)) * far;
	}
	const float strength = vt_strength_of(u, sv, classic) * u.m_atk * atk_factor;
	const float defense = unit_stat(o, ot, STAT_DEFENSE), magdef = unit_stat(o, ot, STAT_MAGDEF);
	float guard;
	switch (sv.str_type) {
		case VT_STR_MAGIC: case VT_STR_MAGIC_DEXT: guard = magdef; break;
		case VT_STR_ATTACK_MAGIC: {
			// 0x550F8B：攻撃側の比率とは独立して物防と魔抵抗の整数平均を取る。
			if (classic) { guard = std::trunc((defense + magdef) / 2.0f); break; }
			if (sv.str_ratio < 0) { guard = (defense + magdef) / 2.0f; break; }
			const float ratio = std::clamp(sv.str_ratio, 0.0f, 100.0f) / 100.0f;
			guard = defense * ratio + magdef * (1.0f - ratio);
			break;
		}
		default: guard = defense; break;
	}
	guard += o.m_def;   // 効果・装備の守りの加算
	const float c1 = rng.range(v.damage_min, v.damage_max);
	const float c2 = rng.range(v.damage_min, v.damage_max);
	const double attack_value = std::round((double)(strength * rate * c1));
	float dmg = (float)(attack_value - std::round((double)(c2 * guard))) * far;
	// 潰走中の補正（unit_retreat_damage）は Ex に潰走が無いので使わない。
	return std::max(dmg, v.btl_min_damage);
}

// 隊長の交代・部隊の全滅・勝敗は、刻みの中で倒れたときと同じく次の刻みの計算で決まる。
// 召喚の数・倒れた地点・予約中の技の取り消しは kill（deactivate_unit）がその場で行う。
float Battle::adjust_hp(int unit, float delta) {
	if (winner != -1 || unit < 0 || unit >= (int)units.size() || !std::isfinite(delta)) return 0.0f;
	Unit &u = units[unit];
	if (!u.alive || delta == 0.0f) return 0.0f;
	const float before = u.hp;
	float after = before + delta;
	if (delta > 0.0f) after = std::max(before, std::min(after, u.max_hp));   // 回復は最大で止め、減らさない
	if (after <= 0.0f) {
		kill(u);
		return u.hp - before;   // 踏みとどまったときは体力1（合図 HA）
	}
	u.hp = after;
	return after - before;
}

// 死亡と撤退で共通の、まだ発動していない攻撃の取り消し。
void Battle::deactivate_unit(Unit &o) {
	o.volley = {};
	if (o.alive && o.summon_source >= 0) {
		units[o.summon_source].summon_alive--;
	}
	if (o.summon_start >= 0) {
		o.summon_start = o.summon_due = o.summon_profile = -1;
		pending_summons--;
	}
	o.alive = false;
	if (o.area_burst.start_tick >= 0) {
		o.area_burst = {};
		pending_area_bursts--;
	}
}

void Battle::kill(Unit &o) {
	if (try_endure(o)) return;   // 踏みとどまる（合図 HA）：倒さず、倒れた地点も立てない
	if (defeated_skills_enabled && o.alive && !o.fixed) o.defeat_anchor = true;
	deactivate_unit(o);
	o.hp = 0.0f;
	Event d;
	d.type = EV_DEATH;
	d.a = o.id;
	events.push_back(d);
	// 原作式の召喚（#1583）：呼び手が倒れたら、その人が原作式の技で呼んだ生きているユニットも倒れる（原作 0x575A60）。
	if (o.classic_summons > 0 || o.classic_chain_summons > 0) {
		for (Unit &child : units) {
			if (child.alive && child.summon_source == o.id && child.classic_summon_level >= 0.0f) kill(child);
		}
	}
}

} // namespace vx
