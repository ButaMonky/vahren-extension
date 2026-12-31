// つなぎ役：表示のために、戦闘の状態（位置・HP・弾・出来事など）を配列で読み出す（get_*）。
// 読み出すだけで、戦闘の状態は変えない。
// 全体の地図：docs/battle-code-map.md
#include "battle_native.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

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
	if (sq.members.empty()) return result;
	// 部隊がまだ戦闘中でも、先に端へ着いた兵は帰還済み。戦死・通常の消去は含めない。
	const auto returned = [&](int id) {
		const auto &u = battle.units[id];
		return !u.alive && u.hp > 0 && (sq.withdrawn || u.retreating);
	};
	int troops = 0;
	for (size_t i = 1; i < sq.members.size(); i++) {
		if (returned(sq.members[i])) troops++;
	}
	const bool leader = returned(sq.members.front());
	if (!leader && troops == 0) return result;
	result.append(leader ? 1 : 0);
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

PackedInt32Array BattleNative::get_regions(int mt) const {
	std::vector<int> r = battle.regions_of(mt);
	PackedInt32Array a;
	if (a.resize(r.size()) != OK) return {};
	if (!r.empty()) std::copy(r.begin(), r.end(), a.ptrw());
	return a;
}

PackedInt32Array BattleNative::get_targets() const {
	PackedInt32Array a;
	a.resize(battle.units.size());
	for (size_t i = 0; i < battle.units.size(); i++) a.set(i, battle.units[i].target);
	return a;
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

// 能力の今の値（#2037）：ユニットの番号の順に UnitStat の 11 個ずつ（hp・mp・attack・defense・magic・magdef・speed・
// dext・move・hprec・mprec。戦闘中の足し分を含む。CombatModel::stat の答え）。
PackedFloat32Array BattleNative::get_unit_stats() const {
	PackedFloat32Array a;
	a.resize((int64_t)battle.units.size() * vx::STAT_COUNT);
	for (size_t i = 0; i < battle.units.size(); i++) {
		for (int k = 0; k < vx::STAT_COUNT; k++) a.set((int64_t)i * vx::STAT_COUNT + k, battle.unit_stat_at((int)i, k));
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
