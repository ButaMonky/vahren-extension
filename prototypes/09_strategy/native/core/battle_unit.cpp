// 1体ぶんの行動：近くの敵を探す・攻撃を始める・技を使う・隊列の場所へ歩く。
// 入口：Battle::update_unit（1刻みに1回、生きているユニットごとに番号の順に呼ばれる）。
// ・狙いの選び方（nearest_enemy・enemy_candidate）、攻撃の開始（start_attack）、
//   台本や Lua から頼まれた技（queue_person_skill・scripted_cast）、倒れた後に出る技（update_defeated_skill）。
// ・歩き方の選び分け（move_by_style・move_in_formation）、突き（lunge）、決まった場所への一撃（fixed_strike）。
// 攻撃の当たり方そのもの（ダメージの式）は battle_damage.cpp、飛び道具の動きは battle_shots.cpp。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

// 徒歩で間合いまで近づく必要がある兵だけを区域判定の対象にする。
bool Battle::melee_walker(const Unit &u) const {
	return !u.fly && !types[u.type].ranged;
}

void Battle::build_grid() {
	std::fill(head.begin(), head.end(), -1);
	const bool layered = has_under();   // 下を通れる橋（#49）があるときだけ、橋の上か下かを決め直す
	for (int i = (int)units.size() - 1; i >= 0; i--) {   // 逆順に入れると、区画の中は id の小さい順に並ぶ
		Unit &u = units[i];
		if (!u.alive) {
			continue;
		}
		int g = cidx(u.pos);
		next[i] = head[g];
		head[g] = i;
		if (layered && (under_of[g] >= 0 || u.lv != 0)) {
			settle_layer(u, g, u.h);
			u.h = floor_h(u, g);
		} else {
			u.h = hts[g];
		}
	}
}

bool Battle::needs_live_target(const Unit &u) const {
	const UnitType &type = types[u.type];
	return type.homing.speed > 0 || type.piercing.speed > 0 || type.ricochet.speed > 0 ||
			type.chain.speed > 0 || type.instant_beam.width > 0 || type.area_burst.windup > 0 || type.ground_field.duration > 0 ||
			(type.summon_wave.unit_type >= 0 && u.summon_source < 0);
}

// 狙ってよい敵か（nearest_enemy と、動き方 classic の戦場全体の探し方 nearest_enemy_field で同じ決まりを使う）。
bool Battle::enemy_candidate(const Unit &u, const Unit &o, bool needs_live) const {
	// 橋の上と橋の下（#49）の敵は、近接の兵は狙わない（届かない）。遠くから撃つ兵は狙える
	return o.team != u.team && (!needs_live || o.alive) && (!o.fixed || o.auto_target || ordered_target(u, o))
			&& (!split_layers(u, o) || types[u.type].ranged)
			&& (o.fixed || o.fly || !melee_walker(u) || same_region(u, o))
			&& !untargetable(o) && leash_allows(u, o);
}

int Battle::nearest_enemy(const Unit &u, float r) const {
	const bool needs_live = needs_live_target(u);
	int best = -1;
	float best_d = r;
	int g0x = std::clamp((int)(u.pos.x - r), 0, W - 1);
	int g1x = std::clamp((int)(u.pos.x + r), 0, W - 1);
	int g0y = std::clamp((int)(u.pos.y - r), 0, H - 1);
	int g1y = std::clamp((int)(u.pos.y + r), 0, H - 1);
	for (int gy = g0y; gy <= g1y; gy++) {
		for (int gx = g0x; gx <= g1x; gx++) {
			int i = head[gy * W + gx];
			while (i >= 0) {
				const Unit &o = units[i];
				if (o.team != u.team) {
					float d = u.pos.distance_to(o.pos) - o.radius - u.radius;
					if ((d < best_d || (d == best_d && best >= 0 && o.id < best)) && enemy_candidate(u, o, needs_live)) {
						best_d = d;
						best = o.id;
					}
				}
				i = next[i];
			}
		}
	}
	return best;
}

// 部隊が命令で狙っている建物（城壁など、ふだんは狙わない物も、命令されたら叩く）
bool Battle::ordered_target(const Unit &u, const Unit &o) const {
	if (!o.fixed || u.squad < 0 || o.squad < 0) {
		return false;
	}
	const Squad &sq = squads[u.squad];
	return sq.order == ORDER_ATTACK && sq.target_squad == o.squad;
}

// 予約は次の刻みだけに効く。同じ本人へ複数来たときは台本の先頭を使う。
void Battle::queue_person_skill(int caster, int target, int profile) {
	if (winner != -1 || caster < 0 || target < 0 ||
			caster >= (int)units.size() || target >= (int)units.size() || profile < -1 || profile >= (int)types.size() ||
			!units[caster].alive || units[caster].fixed || !units[target].alive) return;
	if (!scripted_cast(caster)) scripted_casts.push_back({caster, target, {}, profile});
}

void Battle::queue_person_skill_at(int caster, Vec2 point, int profile) {
	if (winner != -1 || caster < 0 || caster >= (int)units.size() || !in_map(point) || profile < -1 || profile >= (int)types.size() ||
			!units[caster].alive || units[caster].fixed || scripted_cast(caster)) return;
	scripted_casts.push_back({caster, -1, point, profile});
}

// その戦場で倒れた本人だけ。戦場切替で以前の地点を失効させる。
void Battle::queue_defeated_skill(int caster, int target, Vec2 point, int profile) {
	if (!defeated_skills_enabled || winner != -1 || caster < 0 || caster >= (int)units.size() ||
			target < -1 || target >= (int)units.size() || profile < -1 || profile >= (int)types.size() ||
			!units[caster].defeat_anchor || units[caster].alive || !in_map(units[caster].pos) ||
			(target < 0 && !in_map(point)) || scripted_cast(caster)) return;
	scripted_casts.push_back({caster, target, point, profile});
}

const Battle::ScriptedCast *Battle::scripted_cast(int caster) const {
	for (const ScriptedCast &order : scripted_casts) {
		if (order.caster == caster) return &order;
	}
	return nullptr;
}

// 召喚だけの技（ほかの働きを持たない summon_wave）で、場にいる数が上限に届いている。start_attack は何もせずに戻る。
static bool summon_capped(const Unit &u, const UnitType &t) {
	const bool summon_only = !(t.fixed_strike.duration > 0 && !t.ranged) &&
			!(t.homing.speed > 0 || t.piercing.speed > 0 || t.ricochet.speed > 0 || t.chain.speed > 0) &&
			!(t.instant_beam.width > 0) && !(t.area_burst.windup > 0) && !(t.ground_field.duration > 0) &&
			t.summon_wave.unit_type >= 0 && u.summon_source < 0;
	return summon_only && u.summon_alive >= t.summon_wave.alive_cap;
}

// 技の型 profile で踏み込める距離（台本の照準と同じ決め方）。
static float profile_lunge(const Unit &u, const UnitType &t) {
	return u.fly || t.ranged ? 0.0f : t.fixed_strike.lunge_distance;
}

// 新方式の複数の技（#1112）：自分の技 → ほかの技の順に見て、届いて今使える最初の技の型を返す（原作 §5.1 の選び方。
//   −1＝自分の技、−2＝使える技が無い）。安い検査（待ち・魔力・距離・召喚の上限）を先に見て、作者の条件（Lua）は最後に聞く。
int Battle::pick_skill_profile(const Unit &u, const Unit &o, float lunge, const SkillCastGate &casts) const {
	const auto usable = [&](int profile, float step) {
		const UnitType &t = types[profile < 0 ? u.type : profile];
		return skill_ready(u, profile) && can_attack(u, o, step, false, profile) && !summon_capped(u, t) &&
				casts.permits(u, &o, tick, profile);
	};
	if (usable(-1, lunge)) return -1;
	for (int alt : types[u.type].skill_alternates) {
		if (usable(alt, profile_lunge(u, types[alt]))) return alt;
	}
	return -2;
}

// 通常の照準と台本の照準で、溜めから命中へ進む処理を共有する。
// 各弾や溜めに今回使う技を残す。術者の兵種は変更しない。
void Battle::start_attack(Unit &u, Unit *target, Vec2 point, float lunge, int profile) {
	const int cast_type = profile < 0 ? u.type : profile;
	const UnitType &t = types[cast_type];
	const int cast_target = target ? target->id : -1;
	if (t.classic_skill >= 0) {
		// 原作式の技（#1493）：距離が range_min より近ければ使わない（待ちも魔力も減らさない）。
		if (!cast_classic(u, target, point, t)) return;
		note_cast(u, cast_target, cast_type);
		spend_skill(u, t.cooldown * u.m_cooldown);
		vt_spend_mp(u, t);
		classic_gun_start(u, t);
		return;
	}
	// 技を使った（EV_CAST、合図 HA）は技を始める前に出す。召喚の数の上限で止まるときは出さない。
	if (!summon_capped(u, t)) note_cast(u, cast_target, cast_type);
	if (t.fixed_strike.duration > 0 && !t.ranged) {
		u.strike = {};
		u.strike.start_tick = tick;
		u.strike.target = target->id;
		u.strike.point = point;
		u.strike.cast_profile = profile;
		has_fixed_strikes = true;
		if (lunge > 0) {
			u.strike.lunge = true;
			u.strike.lunge_origin = u.pos;
			const float gap = std::max(0.0f, (point - u.pos).length() - u.radius - target->radius);
			u.strike.lunge_offset = u.facing * std::min(lunge, gap);
		}
	} else if (t.homing.speed > 0 || t.piercing.speed > 0 || t.ricochet.speed > 0 || t.chain.speed > 0) {
		const ProjectileVolleyDef &volley = t.projectile_volley;
		if (volley.count > 0) {
			const int first = tick + projectile_volley_ticks(volley.windup, rules.tick_rate);
			has_projectile_volleys = true;
			u.volley = {target ? target->id : -1, tick, first, volley.count, -1, target ? Vec2{} : point, !target, profile};
			if (rules.vt.enabled) u.vt_skill_gauge = 0.0f;   // 新方式：使い始めでゲージ2を0へ（撃ち終わりでも0へ）
			vt_spend_mp(u, t);   // 新方式：連射の魔力は撃ち始めの1回だけ減らす
			advance_projectile_volley(u, t);
			return;
		}
		launch_projectile(u, target ? target->id : -1, t, profile);
	} else if (t.instant_beam.width > 0) {
		launch_instant_beam(u, t, profile);
	} else if (t.area_burst.windup > 0) {
		// 小数の丸めで、刻みちょうどの設定が次の刻みにずれないようにする。
		const int delay = std::max(1, (int)std::ceil(t.area_burst.windup * rules.tick_rate - 1e-7));
		if (t.area_burst.arc_height > 0) {
			// 垂直落下は発動時に確定した着弾点の真上に現れる。
			const Vec2 origin = t.area_burst.arc_drop ? point : u.pos;
			arcs.push_back({u.id, profile < 0 ? u.type : profile, tick, tick + delay, origin, point,
				hts[cidx(origin)], hts[cidx(point)]});
		} else {
			u.area_burst = {tick, tick + delay, point, t.area_burst.radius, 0, profile};
			pending_area_bursts++;
		}
	} else if (t.ground_field.duration > 0) {
		const int expiry = tick + ground_field_ticks(t.ground_field.duration, rules.tick_rate);
		const int cast_type = t.ground_field.is_orbiting() && profile < 0 ? u.type : profile;
		fields.push_back({u.id, tick, expiry, tick, 0, point, t.ground_field,
				GROUND_FIELD_SOURCE_EFFECT, false, false, -1, -1, 1, cast_type});
	} else if (t.summon_wave.unit_type >= 0 && u.summon_source < 0) {
		if (u.summon_alive >= t.summon_wave.alive_cap) {
			return;
		}
		const int delay = std::max(1, (int)std::ceil(t.summon_wave.windup * rules.tick_rate - 1e-7));
		u.summon_start = tick;
		u.summon_profile = profile;
		u.summon_due = tick + delay;
		pending_summons++;
	} else {
		// 弾の無い遠くからの攻撃（ふつうの弓・鉄砲）：相手までの線を物（blocks_shots）が止めたら当たらない（#3117）。
		//   撃ったことにはなる（待ち時間・魔力は減る）。止める物が地図に無ければ今までと同じ。
		//   橋の下（#49）の兵の線は地面の高さから。橋の上と下の間は橋の板が止める（battle_shot_block.cpp の頭）。
		//   止めたマスに体力のある物があれば、矢はその物に当たる（#3117 の続き。ダメージは相手に当てるときと同じ式）。
		int stop_cell = -1;
		const bool blocked = t.ranged && shot_lines_matter() && shot_line_stops(u, *target, &stop_cell);
		if (blocked) {
			shots_blocked++;
			hit_stopping_object(u, stop_cell, profile, false);
		} else {
			attack(u, *target, false, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
		}
	}
	spend_skill(u, t.cooldown * u.m_cooldown);
	vt_spend_mp(u, t);
}

// 戦闘不能の本人には、命令で新しく始めた技だけを進める。
void Battle::update_defeated_skill(Unit &source, const SkillCastGate &casts) {
	if (source.volley.active()) {
		if (source.volley.recovery_end < 0) {
			const int profile = source.volley.cast_profile;
			advance_projectile_volley(source, types[profile < 0 ? source.type : profile]);
			return;
		}
		if (tick < source.volley.recovery_end) return;
		source.volley = {};
	}
	const ScriptedCast *order = scripted_cast(source.id);
	if (!order || source.area_burst.start_tick >= 0 || source.summon_start >= 0) return;
	const UnitType &type = types[order->profile < 0 ? source.type : order->profile];
	const bool projectile = type.homing.speed > 0 || type.piercing.speed > 0 ||
			type.ricochet.speed > 0 || type.chain.speed > 0;
	const bool summon = type.summon_wave.unit_type >= 0;
	if (type.ally_heal_amount > 0 || type.ally_buff.enabled || type.ground_field.is_orbiting() || (!type.ranged && type.fixed_strike.duration > 0) ||
			(!projectile && !summon && type.instant_beam.width <= 0 &&
			 type.area_burst.windup <= 0 && type.ground_field.duration <= 0)) return;
	Unit *target = order->target < 0 ? nullptr : &units[order->target];
	const Vec2 point = target ? target->pos : order->point;
	const bool in_reach = target ? target->alive && target->team != source.team &&
			can_attack(source, *target, 0, false, order->profile)
			: can_aim_at(source, point, order->profile) || (summon && (point - source.pos).length_sq() == 0);
	if (!in_reach || !casts.permits(source, target, tick, order->profile)) return;
	const Vec2 delta = point - source.pos;
	if (delta.length_sq() > 0) source.set_facing(delta.normalized());
	start_attack(source, target, point, 0, order->profile);
}

// 混乱の同士討ちをしない兵（原作式の技の兵・回復や補助の兵）。
static bool confusion_exempt(const UnitType &t) {
	return t.classic_skill >= 0 || !t.classic_alternates.empty() || t.ally_heal_amount > 0 || t.ally_buff.enabled;
}

// いちばん近い生きている味方（自分と建物を除く）。同じ距離なら番号の小さい方。無ければ -1。
int Battle::nearest_ally(const Unit &u, float radius) const {
	int best = -1;
	float best_d = radius * radius;
	for (const Unit &o : units) {
		if (!o.alive || o.fixed || o.team != u.team || o.id == u.id) continue;
		const float d = (o.pos - u.pos).length_sq();
		if (d < best_d) {
			best_d = d;
			best = o.id;
		}
	}
	return best;
}

// 混乱した兵が味方を狙っているとき：届けば（技が使える刻みに）直接殴る。届かなければ味方へ歩く。
void Battle::confused_move_and_strike(Unit &u, Unit &ally, const UnitType &t) {
	const Vec2 d = ally.pos - u.pos;
	if (d.length_sq() > 0.0f) u.set_facing(d.normalized());
	if (!can_attack(u, ally, 0.0f)) {
		move_to(u, ally.pos, 1.0f);
		return;
	}
	if (skill_ready(u)) {
		attack(u, ally);
		spend_skill(u, t.cooldown * u.m_cooldown);
		vt_spend_mp(u, t);
	}
}

void Battle::update_unit(Unit &u, const SkillCastGate &casts, std::vector<int> *locked_support) {
	const UnitType &t = types[u.type];
	u.cooldown = std::max(0.0f, u.cooldown - dt);
	// 新方式：麻痺・石化の間は行動しない。ゲージも足さず、動かず、技も選ばない（§5、段階④）。
	if (vt_stunned(u)) {
		// 移植設定では毎秒回復がなく、行動回の状態回復だけが解除経路。
		// 技ゲージ・自然 HP/MP・銃の待ち・移動/発動はロック中に進めない。
		if (rules.vt.enabled && rules.vt.status_recover == 0.0f &&
				rules.vt.status_recover_action > 0.0f && !u.fixed &&
				(vt_has_status(u, VT_ST_PARALYSIS) || vt_has_status(u, VT_ST_STONE)) &&
				!effect_ailment(u, AIL_STUN)) {
			// この刻み後半の支援段階にも、行動を止めたことを渡す。解除した刻みも同じ。
			if (locked_support) locked_support->push_back(u.id);
			const float add = unit_stat(u, t, STAT_SPEED) * classic_frames_per_tick() / std::max(0.01f, u.m_cooldown);
			u.vt_action_gauge = std::min(rules.vt.action_border, u.vt_action_gauge + add);
			if (vt_border_reached(u.vt_action_gauge)) {
				u.vt_action_gauge = rng.range(rules.vt.action_reset_min, rules.vt.action_reset_max);
				vt_recover_status_on_action(u);
			}
		}
		return;
	}
	combat().charge_action(*this, u, t);   // 能力の計算の型ごとの準備（原作式は行動のゲージを貯める）
	// 原作式の技で吹き飛ばされている間は、ゲージだけ貯めて行動しない（#1892、原作 0x57ABB2：数えるのは止めず、行動を後回し）。
	if (u.classic_knock.active()) return;
	if (u.volley.active()) {
		const UnitType &cast_type = types[u.volley.cast_profile < 0 ? u.type : u.volley.cast_profile];
		if (u.volley.recovery_end < 0 || tick < u.volley.recovery_end) {
			const ProjectileVolleyDef &def = cast_type.projectile_volley;
			const bool winding_up = u.volley.remaining == def.count && tick < u.volley.next_shot;
			if (u.volley.recovery_end < 0) {
				advance_projectile_volley(u, cast_type);
			}
			// 最終弾または中断で硬直に入った刻みから、硬直中の移動率を使う。
			const float phase_percent = u.volley.recovery_end >= 0 ? def.recovery_move_percent
					: winding_up ? def.windup_move_percent : -1.0f;
			const float percent = phase_percent >= 0.0f ? phase_percent : def.move_percent;
			Squad &sq = squads[u.squad];
			if (percent > 0 && !u.fixed && sq.order == ORDER_MOVE) {
				const Vec2 aim = u.facing;
				move_in_formation(u, sq, percent / 100.0f);
				u.set_facing(aim);
			}
			return;
		}
		u.volley = {};
	}
	if (u.strike.start_tick >= 0 && u.strike.lunge) {
		advance_lunge(u, types[u.strike.cast_profile < 0 ? u.type : u.strike.cast_profile].fixed_strike);
	}
	if (u.fixed || u.strike.start_tick >= 0 || u.area_burst.start_tick >= 0 || u.summon_start >= 0) {
		return;
	}
	Squad &sq = squads[u.squad];
	const float lunge = u.fly || t.ranged ? 0.0f : t.fixed_strike.lunge_distance;
	const ScriptedCast *order = scripted_casts.empty() ? nullptr : scripted_cast(u.id);
	if (order) {
		const UnitType &chosen = types[order->profile < 0 ? u.type : order->profile];
		if (chosen.ally_heal_amount > 0 || chosen.ally_buff.enabled) return;  // 回復・補助の段階で指定した相手を扱う。
		Unit *target = order->target < 0 ? nullptr : &units[order->target];
		const Vec2 point = target ? target->pos : order->point;
		const float step = u.fly || chosen.ranged ? 0.0f : chosen.fixed_strike.lunge_distance;
		const bool in_reach = target ? target->alive && target->team != u.team && !untargetable(*target) &&
				can_attack(u, *target, step, false, order->profile) : can_aim_at(u, point, order->profile);
		if (skill_ready(u, order->profile) && in_reach && casts.permits(u, target, tick, order->profile)) {
			const Vec2 delta = point - u.pos;
			if (delta.length_sq() > 0) u.set_facing(delta.normalized());
			start_attack(u, target, point, step, order->profile);
		}
		return;
	}
	// 「行動の回」（狙いと行き先を決め直す回）が来たか。能力の計算の型に聞く（原作式は行動のゲージ1が境目に届いた刻み）。
	const bool action_round = combat().begin_action_round(*this, u);
	// HP が減ると逃げる（#1992）。逃げている間は敵を探さず、攻撃しない（仮）。
	if ((t.retreat_at > 0 || (u.team >= 0 && u.team < 4 && army_retreating[u.team])) && update_retreat(u, t)) return;
	// 複数の技（#1797）を持つ人は、回復の技があっても敵を探す（回復は回復の処理のほうで選ぶ）。
	const bool classic_healer = classic_heal_part(t) != nullptr && t.classic_alternates.empty();
	int tgt = t.ally_heal_amount > 0 || t.ally_buff.enabled || classic_healer ? -1 : u.target;
	if (tgt >= 0 && !units[tgt].alive && !keeps_rubble_target(u, sq, t, tgt)) {   // 瓦礫を狙うときは持ち続ける（battle_shot_block.cpp）
		tgt = -1;
		u.target = -1;
		u.next_search = tick;      // 相手が倒れたら、すぐ次を探す（新方式は次の行動の回で）
	}
	// 混乱（状態異常の部品）：新方式の混乱の状態、または confuse の効果がかかっている間、一定の確率で敵ではなく
	//   近くの味方を狙い、届けば殴ってしまう（弾は飛ばさず直接当てる簡易な同士討ち）。原作式の技の兵は弾ごとの入れかえ
	//   （battle_classic.cpp の victims）で扱うので、ここでは対象にしない。回復・補助の兵も対象にしない。
	const bool confused = !confusion_exempt(t) && !u.fixed && vt_confused(u);
	// 混乱が解けたら、味方への狙いを外して探し直す。
	if (tgt >= 0 && units[tgt].team == u.team && !confused) {
		tgt = -1;
		u.target = -1;
		u.next_search = tick;
	}
	// 恐怖（#1894、原作 0x57AD8C の前で +0xD4 を見る）：敵を探さず、今の目標も外す。原作式の技の兵だけ。
	const bool afraid = (t.classic_skill >= 0 || !t.classic_alternates.empty()) && vt_has_status(u, VT_ST_FEAR);
	if (afraid) {
		tgt = -1;
		u.target = -1;
	}
	if (!afraid && t.ally_heal_amount <= 0 && !t.ally_buff.enabled && !classic_healer &&
			combat().may_retarget(*this, u, action_round)) {
		u.next_search = tick + rules.retarget_interval_ticks;
		// 狙いは CPU の思考の型に聞く（Ex は近くの敵、原作の動きは戦場全体でいちばん近い敵）。
		tgt = tactics(sq).choose_target(*this, u, sq, t, lunge);
		// 混乱している兵は、狙い直すたびに confusion_miss % の確率で近くの味方に取り替える。
		if (confused && vt_roll(100) < rules.vt.confusion_miss) {
			const int ally = nearest_ally(u, rules.engage_radius + 2.0f)   /* 探す距離は仮：敵を探す距離＋2 */;
			if (ally >= 0) {
				tgt = ally;
				u.target = ally;
			}
		}
	}
	if (confused && tgt >= 0 && units[tgt].team == u.team) {
		confused_move_and_strike(u, units[tgt], t);
		return;
	}
	// 突撃（#1929、原作 0x545A57）：溜めがあれば、ほかの技より先に突撃を試す。撃てたらこの刻みはそれで終わり。
	// 接敵したての先制（#2425、原作 0x57AD56〜0x57AEAD）：隣の敵を覚え直し、歩いてきて新しく出会ったかを決める（突撃より前）。
	//   麻痺・吹き飛ばし・技の最中は上で戻るので覚え直さない（原作も吹き飛ばし・技の途中は 0x57AD56 より前で戻る）。
	const bool first = classic_first_check(u, sq, t, afraid);
	if (t.classic_charge >= 0 && tgt >= 0 && u.classic_charge > 0 && try_classic_charge(u, units[tgt])) return;
	// 行動の回でない（ゲージが溜まっていない）刻みに先制の印が立てば、待たずに近接の技を出す（原作 0x57AED3 → 0x57BBA0）。
	if (first && !action_round && classic_first_fire(u, t, casts)) return;
	// 新方式：移動の命令で歩いている間は行動しない（原作どおり。技を始めず、敵へ寄りもしない）。
	if (vt_walking(u)) {
		move_in_formation(u, sq, 1.0f);
		return;
	}
	if (tgt >= 0 && !units[tgt].alive && keeps_rubble_target(u, sq, t, tgt)) {   // 瓦礫そのものを狙う（CPU の Ex のふつうの弓。battle_shot_block.cpp の頭）
		shoot_rubble(u, sq, t, tgt, casts);
		return;
	}
	if (tgt >= 0) {
		Unit &o = units[tgt];
		// 主技は0、原作式の追加技は1から。EX追加技しか届かなければ全て射程外。
		AttackScan decision;
		int first_reached = 0;
		bool reachable = can_attack(u, o, lunge, false, -1, &decision);
		for (size_t i = 0; !reachable && i < t.classic_alternates.size(); i++) {
			++first_reached;
			reachable = can_attack(u, o, lunge, false, t.classic_alternates[i], &decision);
		}
		if (!reachable) ++first_reached;
		for (size_t i = 0; !reachable && i < t.skill_alternates.size(); i++) {
			const int alt = t.skill_alternates[i];
			reachable = can_attack(u, o, profile_lunge(u, types[alt]), false, alt, &decision);
		}
		// 原作式の技（#1866）：届く技があっても、待ちが明けても使えない技ばかり（体力が半分を切るまでの必殺技、
		// 魔力が足りない技、range_min より近いなど）なら、届かないのと同じに歩く。原作は一覧の先頭から使える技を探し、
		// 無ければ技を使わずに動く（解析資料 §2・§5.1）。今までは、届くとみなして立ち止まり続けていた。
		if (reachable && t.classic_skill >= 0 && !classic_any_usable_later(u, o, lunge, first_reached, &decision)) reachable = false;
		if (reachable) {
			// 旧方式は、技を使える（待ちが明けた）回ごとに gun_delay の残りを減らす（#1824、仮。新方式は行動の回で減らす）。
			if (!rules.vt.enabled && u.cooldown <= 0.0f && (t.classic_gun_key >= 0 || !t.classic_alternates.empty() || u.classic_wait > 0 || u.classic_slow_time > 0)) classic_gun_tick(u);
			// 新方式のほかの技（#1112）を持つ人は、作者の条件を技ごとに聞く（pick_skill_profile）。
			const bool ready = rules.vt.enabled ? vt_border_reached(u.vt_skill_gauge) : u.cooldown <= 0.0f;
			if (t.skill_alternates.empty() && ready && (!rules.vt.enabled || vt_mp_enough(u, -1))) {
				if (!casts.permits(u, &o, tick)) return;
				// A custom condition may have changed the state. Do not reuse earlier answers.
				if (casts.enabled) decision = AttackScan{};
			}
			// 動き方 classic（#1813）：技を使わなかった刻みに歩くかを見るため、使う前の値を覚えておく。
			const float cooldown_before = u.cooldown, gauge_before = u.vt_skill_gauge;
			Vec2 d = o.pos - u.pos;
			if (d.length_sq() > 0.0f) {
				u.set_facing(d.normalized());
			}
			if (!t.classic_alternates.empty()) {
				// 1人に複数の技（#1797）：自動での召喚優先を含む選択は battle_attack_ai.cpp。
				// ゲージ不足ならMP待ちを含むどの候補も選べない。先制と突撃は既に判定済み。
				// 兵0は試験用の拒否理由を残すため、従来どおり各技を調べる。
				const int chosen = (ready || u.id == 0) ? pick_classic_profile(u, o, lunge, &decision) : -2;
				const UnitType &chosen_type = types[chosen < 0 ? u.type : chosen];
				if (chosen == -2) {
					// 使える技が無い。旧方式は、この回を使ったことにして待つ（gun_delay の残りが毎刻み減らないように。#1824）。
					if (!rules.vt.enabled && u.cooldown <= 0.0f) u.cooldown = t.cooldown * u.m_cooldown;
				} else if (const ClassicPart *heal = classic_heal_part(chosen_type)) {
					// 一覧で先にある回復の技が使える（傷ついた味方が届く所にいる）ので、回復する。
					std::vector<Unit *> wounded;
					for (Unit &ally : units) {
						if (ally.alive && !ally.fixed && ally.team == u.team && ally.hp < ally.max_hp) wounded.push_back(&ally);
					}
					resolve_classic_heal(u, chosen_type, *heal, wounded, casts);
				} else {
					start_attack(u, &o, o.pos, lunge, chosen);
				}
			} else if (!t.skill_alternates.empty()) {
				// 1人に複数の技（#1112、新方式の技）：届いて使える最初の技を使う。無ければこの刻みは撃たない。
				const int chosen = pick_skill_profile(u, o, lunge, casts);
				if (chosen != -2) start_attack(u, &o, o.pos, chosen < 0 ? lunge : profile_lunge(u, types[chosen]), chosen);
			} else if (skill_ready(u)) {
				start_attack(u, &o, o.pos, lunge);
			}
			// forward（#1690）：原作式の技の「前進型」は、技を使いながら目標へ近づく（触れるまで。仮）。
			bool forward_moved = false;
			if (classic_forward(t) && !sq.hold && !u.classic_slide.active() &&
					u.pos.distance_to(o.pos) - u.radius - o.radius > 0.05f) {
				move_to(u, o.pos, 1.0f);
				forward_moved = true;
			}
			// 技を使わなかった刻みも歩き続けるかは CPU の思考の型に聞く（原作の動きは隣に敵がいなければ歩く。Ex は立ち止まる）。
			const bool acted = forward_moved || u.cooldown != cooldown_before || u.vt_skill_gauge != gauge_before
					|| u.strike.start_tick >= 0 || u.volley.active() || u.area_burst.start_tick >= 0 || u.summon_start >= 0;
			if (tactics(sq).walks_while_engaged(*this, u, o, acted)) {
				move_by_style(u, sq, tgt);
			}
			return;
		}
	}
	move_by_style(u, sq, tgt);
}

// 兵の動き（攻撃しなかった刻み）は、CPU の思考の型に聞く（Ex は battle_tactics_ex.cpp、原作の動きは battle_tactics_classic.cpp）。
void Battle::move_by_style(Unit &u, Squad &sq, int tgt) {
	tactics(sq).move(*this, u, sq, tgt);
}

// 連射中も、部隊の道順・隊形・地面の通行判定を通常の移動と共用する。
void Battle::move_in_formation(Unit &u, Squad &sq, float mult) {
	if (sq.leader == u.id) {
		if (sq.order == ORDER_NONE) {
			return;
		}
		Vec2 g = leader_goal(sq, u);
		if (u.pos.distance_to(g) > 0.3f) {
			Vec2 dir = (g - u.pos).normalized();
			sq.facing = (sq.facing * 0.9f + dir * 0.1f).normalized();
			move_to(u, g, 0.85f * mult);
		} else if (sq.order == ORDER_MOVE && sq.path_i >= (int)sq.path.size()) {
			sq.order = ORDER_NONE;
			if (sq.has_arrive_facing) {
				sq.facing = sq.arrive_facing;
				u.set_facing(sq.arrive_facing);
				sq.has_arrive_facing = false;
			}
		}
	} else {
		const Unit &leader = units[sq.leader];
		Vec2 slot_pos = slot_world(sq, leader.pos, u.slot);
		float d = u.pos.distance_to(slot_pos);
		if (d > 0.25f) {
			move_to(u, slot_pos, (d < 3.0f ? 1.0f : 1.25f) * mult);
		}
	}
}

// 踏み込みの線が通るセルを順に検査する。角では両方の隣を検査する。
bool Battle::lunge_path_open(const Unit &u, Vec2 goal) const {
	if (!in_map(goal)) {
		return false;
	}
	int x = int(u.pos.x), y = int(u.pos.y);
	const int end_x = int(goal.x), end_y = int(goal.y);
	const double dx = double(goal.x) - u.pos.x, dy = double(goal.y) - u.pos.y;
	const int sx = dx < 0 ? -1 : 1, sy = dy < 0 ? -1 : 1;
	while (x != end_x || y != end_y) {
		const double tx = x == end_x ? 2.0 : (x + (sx > 0 ? 1 : 0) - u.pos.x) / dx;
		const double ty = y == end_y ? 2.0 : (y + (sy > 0 ? 1 : 0) - u.pos.y) / dy;
		const int nx = x + (tx <= ty ? sx : 0);
		const int ny = y + (ty <= tx ? sy : 0);
		const int from = y * W + x, to = ny * W + nx;
		if (!step_ok(u, from, to)) {
			return false;
		}
		if (nx != x && ny != y) {
			const int across = y * W + nx, down = ny * W + x;
			if (!step_ok(u, from, across) || !step_ok(u, across, to) ||
					!step_ok(u, from, down) || !step_ok(u, down, to)) {
				return false;
			}
		}
		x = nx;
		y = ny;
	}
	return true;
}

void Battle::advance_lunge(Unit &u, const FixedStrike &def) {
	StrikeState &strike = u.strike;
	const Unit &target = units[strike.target];
	if (strike.interrupted || strike.hit) {
		return;
	}
	if (!target.alive || target.team == u.team) {
		strike.interrupted = true;
		return;
	}
	const double now = double(tick - strike.start_tick) / rules.tick_rate;
	const double before = double(tick - strike.start_tick - 1) / rules.tick_rate;
	if (now <= def.lunge_start || before >= def.lunge_end) {
		return;
	}
	const float phase = float(std::min(1.0, (now - def.lunge_start) / (def.lunge_end - def.lunge_start)));
	const Vec2 goal = strike.lunge_origin + strike.lunge_offset * phase;
	if (lunge_path_open(u, goal)) {
		u.pos = goal;
	} else {
		strike.interrupted = true;
	}
}

void Battle::resolve_fixed_strike(Unit &u) {
	StrikeState &strike = u.strike;
	const FixedStrike &def = types[strike.cast_profile < 0 ? u.type : strike.cast_profile].fixed_strike;
	const int elapsed = tick - strike.start_tick;
	// Even a hit window shorter than a simulation tick gets one tick to connect.
	const int first = strike.lunge ? (int)std::ceil(def.lunge_hit_start * rules.tick_rate - 1e-7)
		: (int)std::ceil(def.hit_start * rules.tick_rate);
	const int last = std::max(first, strike.lunge ? (int)std::floor(def.lunge_hit_end * rules.tick_rate + 1e-7)
		: (int)std::floor(def.hit_end * rules.tick_rate));
	if (strike.lunge && !units[strike.target].alive) {
		strike.interrupted = true;
	}
	if (!strike.interrupted && !strike.hit && elapsed >= first && elapsed <= last) {
		Unit &target = units[strike.target];
		const float radius = def.radius + target.radius;
		if (target.alive && target.team != u.team &&
				(target.pos - strike.point).length_sq() <= radius * radius && can_attack(u, target, 0.0f, strike.lunge, strike.cast_profile)) {
			strike.hit = true;
			attack(u, target, false, 1, 0, GROUND_FIELD_SOURCE_EFFECT, strike.cast_profile);
		}
	}
	if (elapsed >= std::max(last, (int)std::ceil(def.duration * rules.tick_rate))) {
		strike = {};
	}
}

} // namespace vx
