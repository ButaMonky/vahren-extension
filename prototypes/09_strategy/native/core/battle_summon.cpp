// 召喚：ユニットを戦闘の途中で呼び出す・消す。
// 仕様 docs/codex/tasks/BATTLE-SUMMON-SKILLS.md。
// ・summon_spots：呼び出す場所を決める。resolve_summon_waves：決まった時に呼ぶ。summon_units・dismiss_unit：呼ぶ・消す。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

// 呼び出す場所は近い四角い輪から行・列の順に見て、地面のないマスと体が重なる場所を避ける。
std::vector<Vec2> Battle::summon_positions(const Unit &source, const UnitType &child, int count) const {
	return summon_positions_at(source.pos, source.team, child, count);
}

// center のまわり（1〜3マスの輪）の、空いていて歩ける所を count 個まで。team の敵の門の上には置かない（原作式の召喚 #1583）。
std::vector<Vec2> Battle::summon_positions_at(Vec2 center, int team, const UnitType &child, int count) const {
	std::vector<std::pair<Vec2, float>> found;
	summon_spots(center, team, child, count, found);
	std::vector<Vec2> spots;
	spots.reserve(found.size());
	for (const auto &spot : found) spots.push_back(spot.first);
	return spots;
}

// center のまわりで探す（召喚 SA で中心を使い手以外にできるように分けた。探し方は前と同じ）。
// 先に決めた場所とは、半径の和より近いと重なりとみなす（同じ型どうしなら前と同じ 2×半径）。
int Battle::summon_spots(Vec2 center, int team, const UnitType &child, int count,
		std::vector<std::pair<Vec2, float>> &spots) const {
	int added = 0;
	if (count <= 0) return 0;
	const int cx = (int)std::floor(center.x), cy = (int)std::floor(center.y);
	const int mt = child.fly ? 1 : (layer(child.mt) != nullptr ? child.mt : 0);
	for (int ring = 1; ring <= 3; ring++) {
		for (int y = std::max(0, cy - ring); y <= std::min(H - 1, cy + ring); y++) {
			for (int x = std::max(0, cx - ring); x <= std::min(W - 1, cx + ring); x++) {
				if (std::max(std::abs(x - cx), std::abs(y - cy)) != ring) {
					continue;
				}
				const int cell = y * W + x;
				if (walk[cell] == 2 || !walkable(cell, mt) ||
						(!child.fly && cell < (int)gate_team.size() && gate_team[cell] >= 0 && gate_team[cell] != team)) {
					continue;
				}
				const Vec2 p(x + 0.5f, y + 0.5f);
				const bool occupied = std::any_of(units.begin(), units.end(), [&](const Unit &u) {
					const float radius = u.radius + child.radius;
					return u.alive && (u.pos - p).length_sq() < radius * radius;
				});
				if (occupied || std::any_of(spots.begin(), spots.end(), [&](const std::pair<Vec2, float> &spot) {
						const float radius = spot.second + child.radius;
						return (spot.first - p).length_sq() < radius * radius;
					})) {
					continue;
				}
				spots.push_back({p, child.radius});
				if (++added == count) {
					return added;
				}
			}
		}
	}
	return added;
}

// 全員が動き終わってから番号順に部隊を加える。出た兵は次の刻みから行動する。
void Battle::resolve_summon_waves() {
	const size_t initial_count = units.size();
	for (size_t id = 0; id < initial_count; id++) {
		Unit &source = units[id];
		if (source.summon_start < 0 || tick < source.summon_due) {
			continue;
		}
		source.summon_start = source.summon_due = -1;
		pending_summons--;
		const int profile = source.summon_profile;
		const SummonWave &wave = types[profile < 0 ? source.type : profile].summon_wave;
		source.summon_profile = -1;
		if (wave.deferred) {
			// 召喚 SA：出すのは GDScript（summon_units）。数の計算もそちらで行う。
			Event due;
			due.type = EV_SUMMON_DUE;
			due.a = source.id;
			due.cast_profile = profile < 0 ? source.type : profile;
			events.push_back(due);
			continue;
		}
		const int count = std::min(wave.count, wave.alive_cap - source.summon_alive);
		if (count <= 0 || wave.unit_type >= (int)types.size()) {
			continue;
		}
		const std::vector<Vec2> spots = summon_positions(source, types[wave.unit_type], count);
		if (spots.empty()) {
			continue;
		}
		const std::vector<Vec2> slots = formation((int)spots.size() - 1);
		Squad summoned;
		summoned.id = (int)squads.size();
		summoned.team = source.team;
		summoned.facing = source.facing;
		source.summon_alive += (int)spots.size();
		squads.push_back(summoned);
		Squad &squad = squads.back();
		for (size_t i = 0; i < spots.size(); i++) {
			const int unit = add_unit(squad, wave.unit_type, spots[i], (int)id);
			Unit &child = units[unit];
			child.summon_source_profile = profile;
			child.h = hts[cidx(child.pos)];
			child.effects = effects_at(child.pos, child.fly);
			if (i == 0) {
				squad.leader = unit;
			} else {
				child.slot = slots[i - 1];
			}
		}
	}
	if (units.size() != initial_count) {
		next.resize(units.size(), -1);
	}
}

int Battle::summon_units(int source, const std::vector<int> &unit_types, Vec2 center, bool join, int team,
		std::vector<int> &out) {
	out.clear();
	if (winner != -1 || source < 0 || source >= (int)units.size() || team < 0 || team > 2
			|| unit_types.empty() || unit_types.size() > 64
			|| !std::isfinite(center.x) || !std::isfinite(center.y) || !in_map(center)) return -1;
	for (int type : unit_types) {
		if (type < 0 || type >= (int)types.size()) return -1;
	}
	Unit &caster = units[source];
	if (join && (team != caster.team || caster.squad < 0 || caster.squad >= (int)squads.size()
			|| !squads[caster.squad].alive || squads[caster.squad].withdrawn)) return -1;
	// 置き場所を先に全部決める（今の召喚と同じく、決める間はユニットを足さない）。
	std::vector<std::pair<Vec2, float>> spots;
	std::vector<int> placed;
	for (int type : unit_types) {
		if (summon_spots(center, team, types[type], 1, spots) == 1) placed.push_back(type);
	}
	if (placed.empty()) return -1;
	const Vec2 facing = caster.facing;
	int squad_id;
	if (join) {
		squad_id = caster.squad;
	} else {
		Squad summoned;
		summoned.id = (int)squads.size();
		summoned.team = team;
		summoned.facing = facing;
		if (caster.squad >= 0 && caster.squad < (int)squads.size()) {
			summoned.mv.style = squads[caster.squad].mv.style;   // 呼んだ人の部隊の動き方を受け継ぐ（#1813）
			summoned.mv.keep_form = squads[caster.squad].mv.keep_form;
		}
		squads.push_back(summoned);
		squad_id = summoned.id;
	}
	for (size_t i = 0; i < placed.size(); i++) {
		Squad &squad = squads[squad_id];
		const int unit = add_unit(squad, placed[i], spots[i].first, source);
		Unit &child = units[unit];
		child.h = hts[cidx(child.pos)];
		child.effects = effects_at(child.pos, child.fly);
		child.set_facing(facing);
		if (!join && i == 0) squad.leader = unit;
		out.push_back(unit);
	}
	units[source].summon_alive += (int)placed.size();
	// 隊列を並べ直す（新しい部隊は先頭以外、加わった部隊は隊長以外の生きている人を番号順に）。
	Squad &squad = squads[squad_id];
	std::vector<int> rest;
	for (int id : squad.members) {
		if (id != squad.leader && units[id].alive) rest.push_back(id);
	}
	const std::vector<Vec2> slots = formation((int)rest.size(), join ? squad.form : 0);
	for (size_t k = 0; k < rest.size(); k++) units[rest[k]].slot = slots[k];
	next.resize(units.size(), -1);
	return squad_id;
}

bool Battle::dismiss_unit(int id) {
	if (winner != -1 || id < 0 || id >= (int)units.size()) return false;
	Unit &u = units[id];
	if (!u.alive || u.fixed) return false;
	u.retreating = false;   // 通常の消去と、退却による生存離脱を区別する。
	deactivate_unit(u);   // 呼び手の数を減らし、溜め中の技を取り消す。EV_DEATH は出さない
	u.strike = {};
	u.target = -1;
	if (u.squad >= 0 && u.squad < (int)squads.size()) {
		Squad &sq = squads[u.squad];
		if (sq.leader == id) promote(sq);
		if (!sq.alive && sq.follow_target >= 0) release_squad(sq.id);
	}
	return true;
}

bool Battle::set_unit_origin(int unit, int origin) {
	if (unit < 0 || unit >= (int)units.size() || origin < -1) return false;
	units[unit].origin = origin;
	return true;
}

int Battle::rng_index(int count) {
	if (count <= 0) return -1;
	return (int)((uint64_t(rng.next_u32()) * (uint32_t)count) >> 32);
}

} // namespace vx
