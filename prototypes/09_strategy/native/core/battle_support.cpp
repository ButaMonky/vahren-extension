// 回復・補助の技と、対象選び。
// ・resolve_ally_heals・resolve_target_heal：回復。resolve_ally_buffs：味方を強くする技。
// ・select_targets：対象選び（基準 × 形 × 絞り込み × 選び方、仕様 docs/codex/tasks/BATTLE-TARGET-SELECT.md）。
//   Lua からの対象選び（select_for_script）もここを通る。新しい「形」や「絞り込み」はここに足す。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

// この刻みの攻撃で傷ついた兵も対象にする。治った相手は次の回復者が選び直す。
void Battle::resolve_ally_heals(const SkillCastGate &casts, const std::vector<int> &locked_support) {
	std::array<std::vector<Unit *>, 3> wounded;
	for (Unit &u : units) {
		if (u.alive && !u.fixed && u.team >= 0 && u.team < (int)wounded.size() && u.hp < u.max_hp) {
			wounded[u.team].push_back(&u);
		}
	}
	for (Unit &caster : units) {
		if (std::binary_search(locked_support.begin(), locked_support.end(), caster.id)) continue;
		const ScriptedCast *order = scripted_casts.empty() ? nullptr : scripted_cast(caster.id);
		const int profile = order ? order->profile : -1;
		const UnitType &type = types[profile < 0 ? caster.type : profile];
		if (order && (caster.volley.active() || caster.strike.start_tick >= 0 ||
				caster.area_burst.start_tick >= 0 || caster.summon_start >= 0)) continue;
		// 原作式の回復（#1494）：命令で出す技ではないときだけ、別の決まりで選ぶ。
		if (!order && caster.alive && !caster.fixed && caster.team >= 0 && caster.team < (int)wounded.size()) {
			// 敵が射程外でも先頭の回復を先に試し、未行動なら他の能力強化・状態治療を順に探す。
			// 各技のMP・待ちに従い、既に行動した兵のゲージを二重に消費しない。
			// どの自動支援技も発動には同じゲージ（従来式では待ち時間）が必要。
			// 試験兵の拒否理由を残すため、番号0は従来の順で判定する。
			const bool ready = rules.vt.enabled ? vt_border_reached(caster.vt_skill_gauge) : caster.cooldown <= 0.0f;
			if (!ready && caster.id != 0) continue;
			const auto *primary = classic_heal_part(type);
			if (!vt_walking(caster)) {
				if (primary && skill_ready(caster)) resolve_classic_heal(caster, type, *primary, wounded[caster.team], casts);
				for (int alt : type.classic_alternates) {
					const auto &candidate = types[alt];
					const auto *buff = classic_heal_part(candidate);
					if (!buff || buff->stat < STAT_ATTACK || buff->stat > HEAL_STAT_ALL) continue;
					if (!classic_choice_usable(caster, caster, alt, 0)) continue;
					resolve_classic_heal(caster, candidate, *buff, wounded[caster.team], casts);
					break;
				}
			}
			if (primary) continue;
		}
		if (type.ally_heal_amount <= 0 || !caster.alive || caster.fixed || !skill_ready(caster, profile) ||
				caster.team < 0 || caster.team >= (int)wounded.size()) {
			continue;
		}
		if (!order && vt_walking(caster)) continue;   // 新方式：歩いている間は技を始めない
		if (type.target_enabled) {
			// #1792：target の欄を書いた回復は、書いたとおりに共通の対象選びで選ぶ（下の残りHP割合の判定は使わない）。
			resolve_target_heal(caster, profile, type, order, casts);
			continue;
		}
		const float reach = std::max(0.0f, type.reach + caster.m_range);
		Unit *best = nullptr;
		double best_rate = 0;
		float best_gap = 0;
		for (Unit *target : wounded[caster.team]) {
			if (order && target->id != order->target) continue;
			if (target->max_hp <= 0 || target->hp >= target->max_hp) continue;
			const double rate = double(target->hp) / target->max_hp;
			if (best && rate > best_rate) continue;
			const float gap = std::max(0.0f, caster.pos.distance_to(target->pos) - caster.radius - target->radius);
			// wounded は兵番号順。同率かつ同距離なら先に見つけた兵を残す。
			if (gap > reach || (best && rate == best_rate && gap >= best_gap)) continue;
			best = target;
			best_rate = rate;
			best_gap = gap;
		}
		if (best == nullptr || !casts.permits(caster, best, tick, profile)) {
			continue;
		}
		const float before = best->hp;
		// 回復の量は能力の計算の型に聞く（原作式で str を書いた技は A × pct ÷ 100、それ以外は今の量）。
		const float amount = combat().heal_amount(*this, caster, type);
		best->hp = std::min(best->max_hp, before + amount);
		const float recovered = best->hp - before;
		if (recovered <= 0) {
			continue;
		}
		const Vec2 direction = best->pos - caster.pos;
		if (direction.length_sq() > 0) {
			caster.set_facing(direction.normalized());
		}
		spend_skill(caster, type.cooldown * caster.m_cooldown);
		vt_spend_mp(caster, type);
		note_cast(caster, best->id, profile < 0 ? caster.type : profile);
		events.push_back({EV_HEAL, caster.id, best->id, 0, recovered, profile});
	}
}

// #1792：target の欄を書いた回復の技。選び方は書いたとおり（pick "hurt" でも傷の無い人は候補に残る）で、
//   選んだ人のうち傷のある人だけを回復する。1人も回復できなければ技を使わない（待ち時間・魔力を減らさない）。
//   射程（半径を書かないとき）は今までの回復と違い、使う人の体の半径を足さずに測る（共通の対象選びの決まり）。
bool Battle::resolve_target_heal(Unit &caster, int profile, const UnitType &type, const ScriptedCast *order,
		const SkillCastGate &casts) {
	Vec2 center;
	if (!target_base_point(caster, type.target, center)) return false;
	std::vector<int> chosen;
	select_targets(caster, profile, type.target, center, caster.facing, chosen, nullptr);
	if (order && order->target >= 0) {
		// 指定技で相手を指定したときは、選ばれた中にその人がいればその人だけ（補助の技と同じ）。
		const bool listed = std::find(chosen.begin(), chosen.end(), order->target) != chosen.end();
		chosen.assign(listed ? 1 : 0, order->target);
	}
	// 建物は回復しない（今までの回復と同じ）。傷の無い人は回復しても変わらないので除く。
	chosen.erase(std::remove_if(chosen.begin(), chosen.end(), [this](int id) {
		const Unit &u = units[id];
		return !u.alive || u.fixed || !(u.hp < u.max_hp);
	}), chosen.end());
	if (chosen.empty() || !casts.permits(caster, &units[chosen[0]], tick, profile)) return false;
	const float amount = combat().heal_amount(*this, caster, type);   // 能力の計算の型に聞く
	int first = -1;
	for (int id : chosen) {
		Unit &target = units[id];
		const float before = target.hp;
		target.hp = std::min(target.max_hp, before + amount);
		const float recovered = target.hp - before;
		if (recovered <= 0) continue;
		if (first < 0) {
			first = id;
			note_cast(caster, id, profile < 0 ? caster.type : profile);
		}
		events.push_back({EV_HEAL, caster.id, id, 0, recovered, profile});
	}
	if (first < 0) return false;
	if (first != caster.id) {
		const Vec2 direction = units[first].pos - caster.pos;
		if (direction.length_sq() > 0) caster.set_facing(direction.normalized());
	}
	spend_skill(caster, type.cooldown * caster.m_cooldown);
	vt_spend_mp(caster, type);
	return true;
}

// 名前が作品や地図に無いときは、番号の代わりに範囲外の値（-1 以外の負など）が来る。その場合は「当てはまる人がいない」。
bool TargetSpec::valid() const {
	if (!std::isfinite(radius) || !std::isfinite(angle) || !std::isfinite(length) || !std::isfinite(width) ||
			!std::isfinite(hp_below)) return false;
	if (base < TB_SELF || base > TB_MARK || shape < TS_CIRCLE || shape > TS_ALL || side < SIDE_ALLY || side > SIDE_BOTH) return false;
	if (roles <= 0 || roles > (ROLE_LEADER | ROLE_TROOP | ROLE_BUILDING)) return false;
	if (pick < PICK_ALL || pick > PICK_LUA || count < 1 || count > TARGET_COUNT_MAX) return false;
	if (radius != 0 && (radius < 0.05f || radius > 64)) return false;
	if (angle < 1 || angle > 360) return false;
	if (shape == TS_LINE && (length < 0.05f || length > 64 || width < 0.05f || width > 16)) return false;
	return hp_below <= 100;
}

int Battle::add_target_mark(const TargetMark &m) {
	if ((m.shape != 0 && m.shape != 1) || !std::isfinite(m.point.x) || !std::isfinite(m.point.y)) return -1;
	TargetMark mark = m;
	if (mark.shape == 1) {
		if (mark.x0 > mark.x1) std::swap(mark.x0, mark.x1);
		if (mark.y0 > mark.y1) std::swap(mark.y0, mark.y1);
	}
	target_marks.push_back(mark);
	return (int)target_marks.size() - 1;
}

bool Battle::set_unit_type_target(int type, const TargetSpec &spec) {
	if (type < 0 || type >= (int)types.size() || !spec.valid()) return false;
	TargetSpec copy = spec;
	for (std::vector<int> *list : {&copy.persons, &copy.types, &copy.origins}) {
		std::sort(list->begin(), list->end());
		list->erase(std::unique(list->begin(), list->end()), list->end());
	}
	types[type].target = std::move(copy);
	types[type].target_enabled = true;
	return true;
}

bool Battle::set_unit_type_ally_buff(int type, const AllyBuffDef &def) {
	if (type < 0 || type >= (int)types.size() || def.effect < -1 || def.effect >= (int)effect_defs.size() ||
			def.stacks < 1 || def.stacks > 16 || !std::isfinite(def.first_delay) || def.first_delay < 0 ||
			def.first_delay > 600) return false;
	types[type].ally_buff = def;
	has_ally_buffers = std::any_of(types.begin(), types.end(), [](const UnitType &t) { return t.ally_buff.enabled; });
	return true;
}

bool Battle::set_unit_person(int unit, int person) {
	if (unit < 0 || unit >= (int)units.size() || person < -1) return false;
	units[unit].person = person;
	return true;
}

static const ActiveEffect *find_active(const Unit &u, int def) {
	auto it = std::lower_bound(u.active.begin(), u.active.end(), def,
			[](const ActiveEffect &a, int d) { return a.def < d; });
	return it != u.active.end() && it->def == def ? &*it : nullptr;
}

bool Battle::buff_missing(const Unit &u, const AllyBuffDef &buff) const {
	if (buff.effect < 0 || buff.effect >= (int)effect_defs.size()) return true;
	const EffectDef &d = effect_defs[buff.effect];
	// 耐性で防がれる人にはかからないので、かかっている人と同じに扱う（毎回同じ人を選び続けない）。
	if (resist_of(u, d) >= 1.0f) return false;
	const ActiveEffect *a = find_active(u, buff.effect);
	if (a == nullptr) return true;
	if (d.stack == 2) return false;
	const int cap = d.stack == 0 ? d.max_stacks : std::min(d.max_stacks, buff.stacks);
	return a->stacks < cap;
}

bool Battle::target_role_ok(const Unit &u, int roles) const {
	if (u.fixed) return (roles & ROLE_BUILDING) != 0;
	const bool leader = u.squad >= 0 && u.squad < (int)squads.size() && squads[u.squad].leader == u.id;
	return (roles & (leader ? ROLE_LEADER : ROLE_TROOP)) != 0;
}

bool Battle::target_base_point(const Unit &caster, const TargetSpec &spec, Vec2 &point, const Vec2 *impact) const {
	switch (spec.base) {
	case TB_SELF:
		point = caster.pos;
		return true;
	case TB_TARGET:
		if (caster.target < 0 || caster.target >= (int)units.size() || !units[caster.target].alive) return false;
		point = units[caster.target].pos;
		return true;
	case TB_PERSON:
		if (spec.base_ref < 0) return false;
		for (const Unit &u : units) {
			if (u.alive && u.person == spec.base_ref) {
				point = u.pos;
				return true;
			}
		}
		return false;
	case TB_MARK: {
		if (spec.base_ref < 0 || spec.base_ref >= (int)target_marks.size()) return false;
		const TargetMark &m = target_marks[spec.base_ref];
		point = m.shape == 0 ? m.point : Vec2((float)(m.x0 + m.x1 + 1) * 0.5f, (float)(m.y0 + m.y1 + 1) * 0.5f);
		return true;
	}
	case TB_IMPACT:
		// 着弾した地点（範囲の当たりの中心、#1792）。当たりの外（補助の技・Lua）では無いので偽。
		if (impact == nullptr) return false;
		point = *impact;
		return true;
	default:
		return false;
	}
}

static bool in_mark_rect(const TargetMark &m, Vec2 p) {
	const int x = (int)std::floor(p.x), y = (int)std::floor(p.y);
	return x >= m.x0 && x <= m.x1 && y >= m.y0 && y <= m.y1;
}

// 決まった処理順：番号順に候補を集め → 形で絞り → 値で並べ（同じ値は番号順）→ 先頭から選ぶ。
void Battle::select_targets(const Unit &caster, int profile, const TargetSpec &spec,
		Vec2 center, Vec2 direction, std::vector<int> &out, const TargetPickHandler *lua, float default_radius) {
	out.clear();
	const UnitType &type = types[profile < 0 ? caster.type : profile];
	const float radius = spec.radius > 0 ? spec.radius
			: default_radius >= 0 ? default_radius : std::max(0.0f, type.reach + caster.m_range);
	const Vec2 dir = direction.length_sq() > 0 ? direction.normalized() : Vec2(1, 0);
	const auto rect_mark = [this](int index) -> const TargetMark * {
		return index >= 0 && index < (int)target_marks.size() && target_marks[index].shape == 1 ? &target_marks[index] : nullptr;
	};
	const TargetMark *area = spec.shape == TS_AREA ? rect_mark(spec.area) : nullptr;
	if (spec.shape == TS_AREA && area == nullptr) return;
	const TargetMark *filter = spec.in_area == -1 ? nullptr : rect_mark(spec.in_area);
	if (spec.in_area != -1 && filter == nullptr) return;
	int same_origin = -1;
	if (spec.same_origin_of != -1) {
		// 同じ人物の絞り込み：番号が無い・その人に元の人材が無いなら誰も選ばない。
		if (spec.same_origin_of < 0 || spec.same_origin_of >= (int)units.size()) return;
		same_origin = units[spec.same_origin_of].origin;
		if (same_origin < 0) return;
	}
	const bool fan_limited = spec.shape == TS_FAN && spec.angle < 360;
	const float cos_half = fan_limited ? std::cos(spec.angle * 0.5f * 3.14159265358979f / 180.0f) : -1.0f;
	for (const Unit &u : units) {
		if (!u.alive) continue;
		if (u.id == caster.id && !spec.include_self) continue;
		if (spec.side == SIDE_ALLY && u.team != caster.team) continue;
		// 敵を選ぶときの味方の巻き込みは技の friendly_fire（splash_hits と同じ規則）。
		if (spec.side == SIDE_ENEMY && u.team == caster.team && !splash_hits(caster, u, profile)) continue;
		if (u.team != caster.team && untargetable(u)) continue;   // 狙われない（召喚 SA）：相手の陣営からは選ばない
		if (!spec.origins.empty() && (u.origin < 0 || !std::binary_search(spec.origins.begin(), spec.origins.end(), u.origin))) continue;
		if (same_origin >= 0 && (u.origin != same_origin || u.id == spec.same_origin_of)) continue;
		if (!target_role_ok(u, spec.roles)) continue;
		if (!spec.persons.empty() && (u.person < 0 || !std::binary_search(spec.persons.begin(), spec.persons.end(), u.person))) continue;
		if (!spec.types.empty() && !std::binary_search(spec.types.begin(), spec.types.end(), u.type)) continue;
		if (filter != nullptr && !in_mark_rect(*filter, u.pos)) continue;
		if (spec.with_status != -1 && find_active(u, spec.with_status) == nullptr) continue;
		if (spec.without_status < -1) return; // 名前の無い状態（打ち間違い）は誰も選ばない（with_status と同じ扱い）
		if (spec.without_status != -1 && find_active(u, spec.without_status) != nullptr) continue;
		if (spec.skip_affected && !buff_missing(u, type.ally_buff)) continue;
		if (spec.hp_below >= 0 && !(u.hp * 100.0f <= spec.hp_below * u.max_hp)) continue;
		const Vec2 v = u.pos - center;
		if (spec.shape == TS_CIRCLE || spec.shape == TS_FAN) {
			const float extent = radius + u.radius;
			if (v.length_sq() > extent * extent) continue;
			if (fan_limited && v.length_sq() > 0) {
				// 角度ちょうどの人を入れるため、ごく小さい許しを持たせる。
				const float len = v.length();
				if (v.x * dir.x + v.y * dir.y + 1e-5f * len < cos_half * len) continue;
			}
		} else if (spec.shape == TS_LINE) {
			const float along = v.x * dir.x + v.y * dir.y;
			if (along < 0 || along > spec.length) continue;
			if (std::abs(v.x * dir.y - v.y * dir.x) > spec.width * 0.5f + u.radius) continue;
		} else if (spec.shape == TS_AREA) {
			if (!in_mark_rect(*area, u.pos)) continue;
		}
		out.push_back(u.id);
	}
	const int count = std::clamp(spec.count, 1, TARGET_COUNT_MAX);
	switch (spec.pick) {
	case PICK_NEAREST:
	case PICK_HP_LOW:
	case PICK_HURT: {
		struct Row { float a, b; int id; };
		std::vector<Row> rows;
		rows.reserve(out.size());
		const float own = spec.base == TB_SELF ? caster.radius : 0.0f;
		for (int id : out) {
			const Unit &u = units[id];
			const Vec2 v = u.pos - center;
			if (spec.pick == PICK_NEAREST) rows.push_back({v.length_sq(), 0, id});
			else if (spec.pick == PICK_HP_LOW) rows.push_back({u.hp / u.max_hp, 0, id});
			// 今の回復と同じ並び：減った量の多い順 → 体の縁どうしの隙間の小さい順。
			else rows.push_back({-(u.max_hp - u.hp), std::max(0.0f, v.length() - own - u.radius), id});
		}
		std::sort(rows.begin(), rows.end(), [](const Row &x, const Row &y) {
			if (x.a != y.a) return x.a < y.a;
			if (x.b != y.b) return x.b < y.b;
			return x.id < y.id;
		});
		out.clear();
		for (size_t i = 0; i < rows.size() && (int)i < count; i++) out.push_back(rows[i].id);
		break;
	}
	case PICK_RANDOM: {
		if ((int)out.size() <= count) break;   // 足りるときは乱数を使わない
		const uint32_t n = (uint32_t)out.size();
		for (uint32_t i = 0; i < (uint32_t)count; i++) {
			const uint32_t j = i + (uint32_t)((uint64_t(rng.next_u32()) * (n - i)) >> 32);
			std::swap(out[i], out[j]);
		}
		out.resize(count);
		break;
	}
	case PICK_LUA: {
		if (lua == nullptr || !*lua) {
			out.clear();
			break;
		}
		if ((int)out.size() > TARGET_LUA_CANDIDATES_MAX) {
			std::vector<std::pair<float, int>> near;
			near.reserve(out.size());
			for (int id : out) near.push_back({(units[id].pos - center).length_sq(), id});
			std::sort(near.begin(), near.end());
			near.resize(TARGET_LUA_CANDIDATES_MAX);
			out.clear();
			for (const auto &entry : near) out.push_back(entry.second);
			std::sort(out.begin(), out.end());
		}
		std::vector<TargetPickRow> rows;
		rows.reserve(out.size());
		for (int id : out) {
			const Unit &u = units[id];
			rows.push_back({id, u.hp, u.max_hp, (u.pos - center).length(), !u.fixed && target_role_ok(u, ROLE_LEADER), u.person, u.type});
		}
		const std::vector<int> returned = (*lua)(caster, profile < 0 ? caster.type : profile, rows);
		std::vector<int> kept;
		for (int id : returned) {
			if ((int)kept.size() >= count) break;
			if (!std::binary_search(out.begin(), out.end(), id) || std::find(kept.begin(), kept.end(), id) != kept.end()) continue;
			kept.push_back(id);
		}
		out = std::move(kept);
		break;
	}
	default:
		break;   // PICK_ALL：番号順の全員
	}
}

std::vector<int> Battle::select_for_script(int caster, const TargetSpec &spec) {
	std::vector<int> out;
	if (caster < 0 || caster >= (int)units.size() || spec.pick == PICK_LUA || !spec.valid()) return out;
	TargetSpec sorted = spec;
	std::sort(sorted.persons.begin(), sorted.persons.end());
	std::sort(sorted.types.begin(), sorted.types.end());
	std::sort(sorted.origins.begin(), sorted.origins.end());
	const Unit &u = units[caster];
	Vec2 center;
	if (!target_base_point(u, sorted, center)) return out;
	select_targets(u, -1, sorted, center, u.facing, out, nullptr);
	return out;
}

// 回復の後に、補助の技を番号順に使う。先にかけた結果は後の人の選びに見える。
void Battle::resolve_ally_buffs(const SkillCastGate &casts, const TargetPickHandler *picks, const std::vector<int> &locked_support) {
	std::vector<int> chosen;
	for (Unit &caster : units) {
		if (std::binary_search(locked_support.begin(), locked_support.end(), caster.id)) continue;
		const ScriptedCast *order = scripted_casts.empty() ? nullptr : scripted_cast(caster.id);
		const int profile = order ? order->profile : -1;
		const UnitType &type = types[profile < 0 ? caster.type : profile];
		if (!type.ally_buff.enabled || !caster.alive || caster.fixed || !skill_ready(caster, profile)) continue;
		if (!order && vt_walking(caster)) continue;   // 新方式：歩いている間は技を始めない
		if (order ? (caster.volley.active() || caster.strike.start_tick >= 0 ||
				caster.area_burst.start_tick >= 0 || caster.summon_start >= 0) : tick < caster.next_search) continue;
		Vec2 center;
		if (!target_base_point(caster, type.target, center)) {
			caster.next_search = tick + rules.retarget_interval_ticks;
			continue;
		}
		select_targets(caster, profile, type.target, center, caster.facing, chosen, picks);
		if (order && order->target >= 0) {
			// 回復と同じく、指定技で相手を指定したときはその人だけにかける。
			const bool listed = std::find(chosen.begin(), chosen.end(), order->target) != chosen.end();
			chosen.assign(listed ? 1 : 0, order->target);
		}
		bool ready = !chosen.empty();
		if (ready && type.ally_buff.cast_when_missing) {
			ready = std::any_of(chosen.begin(), chosen.end(), [&](int id) { return buff_missing(units[id], type.ally_buff); });
		}
		if (!ready || !casts.permits(caster, &units[chosen[0]], tick, profile)) {
			// 毎刻みの全員なめを避ける。待ち時間は減らさない。
			caster.next_search = tick + rules.retarget_interval_ticks;
			continue;
		}
		note_cast(caster, chosen[0], profile < 0 ? caster.type : profile);
		for (int id : chosen) {
			add_stacks(units[id], type.ally_buff.effect, type.ally_buff.stacks, false);
			events.push_back({EV_BUFF, caster.id, id, 0, (float)type.ally_buff.stacks, profile});
		}
		spend_skill(caster, type.cooldown * caster.m_cooldown);
		vt_spend_mp(caster, type);
		if (chosen.size() == 1 && chosen[0] != caster.id) {
			const Vec2 direction = units[chosen[0]].pos - caster.pos;
			if (direction.length_sq() > 0) caster.set_facing(direction.normalized());
		}
	}
}

} // namespace vx
