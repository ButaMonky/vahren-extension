// 部隊の作戦（CPU の判断）：部隊ごとに「どこへ行くか・誰を狙うか」を決める。
// 入口：Battle::update_squad（1刻みに1回、部隊ごとに呼ばれる）。
// ・どこへ行くか・誰を狙うかの考え方は「CPU の思考の型」（battle_tactics.h）に聞く。部隊の動き方の型（Squad::mv.style）で選ばれ、
//   今の Ex の動きは battle_tactics_ex.cpp、原作の動きは battle_tactics_classic.cpp。
// ・新しい CPU の考え方を足すとき：battle_tactics.h の頭の手順どおり、新しいファイルに型を書く。既存の型の中身は変えなくてよい。
// ・ほかに：付いて行く（update_follow）・隊長の交代（promote）・道を引く（make_path）・つないだ範囲（leash）・退く（retreat）。
// 攻城の判断（城門を壊すか等）は GDScript の scripts/siege_ai.gd、戦略マップの CPU は scripts/strategy/core.gd の cpu_next。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

void Battle::update_squad(Squad &sq) {
	if (!units[sq.leader].alive) {
		promote(sq);
		if (!sq.alive) {
			if (sq.follow_target >= 0) release_squad(sq.id);
			return;
		}
	}
	const Unit &leader = units[sq.leader];
	if (leader.fixed) {
		return;   // 建物の部隊は何もしない
	}
	sq.leash_returning = false;
	if (sq.leash_unit >= 0 && update_leash(sq, leader)) return;
	if (sq.follow_target >= 0 && update_follow(sq, leader)) return;
	// 部隊の作戦は CPU の思考の型に聞く（Ex は battle_tactics_ex.cpp、原作の動きは battle_tactics_classic.cpp）。
	// 型が命令を出し終えたら（true）、ここで終わる。
	if (tactics(sq).plan_squad(*this, sq, leader)) return;
	if (sq.order == ORDER_ATTACK) {
		if (sq.target_squad < 0 || !squads[sq.target_squad].alive) {
			sq.order = ORDER_NONE;
			sq.has_arrive_facing = false;
			if (cpu_drives(sq)) {
				sq.manual = false;
			}
			sq.path.clear();
			sq.path_i = 0;
			return;
		}
		Vec2 tgt = units[squads[sq.target_squad].leader].pos;
		if (tick - sq.path_tick > 45 + (sq.id % 15) || sq.goal.distance_to(tgt) > 4.0f) {
			sq.goal = tgt;
			make_path(sq, leader);
		}
	} else if (sq.order == ORDER_MOVE) {
		if (sq.path_tick < 0) {
			make_path(sq, leader);
		}
	}
}

// 相手の近くでは待ち、十分に進んだときだけ既存の経路探索をやり直す。
bool Battle::update_follow(Squad &sq, const Unit &leader) {
	const Unit &guide = units[sq.follow_target];
	if (!units[sq.follow_person].alive || !guide.alive) {
		release_squad(sq.id);
		return false;
	}
	const Vec2 offset = guide.pos - leader.pos;
	const float distance = offset.length();
	if (distance <= 1.8f) {
		sq.order = ORDER_NONE;
		sq.has_arrive_facing = false;
		sq.path.clear();
		sq.path_i = 0;
		return true;
	}
	if (sq.order == ORDER_MOVE && sq.path_tick >= 0 && tick - sq.path_tick < 8) return true;
	const Vec2 goal = landing(guide.pos - offset * (1.4f / distance), leader.mt);
	if (sq.order != ORDER_MOVE || sq.path_tick < 0 || sq.goal.distance_to(goal) >= 0.8f) {
		sq.order = ORDER_MOVE;
		sq.has_arrive_facing = false;
		sq.goal = goal;
		make_path(sq, leader);
	}
	return true;
}

void Battle::promote(Squad &sq) {
	for (int id : sq.members) {
		if (!units[id].alive) {
			continue;
		}
		sq.leader = id;
		std::vector<int> rest;
		for (int j : sq.members) {
			if (j != id && units[j].alive) {
				rest.push_back(j);
			}
		}
		std::vector<Vec2> slots = formation((int)rest.size());
		for (size_t k = 0; k < rest.size(); k++) {
			units[rest[k]].slot = slots[k];
		}
		units[id].slot = Vec2(0, 0);
		Event e;
		e.type = EV_PROMOTE;
		e.a = sq.id;
		e.b = id;
		events.push_back(e);
		return;
	}
	sq.alive = false;
}

void Battle::make_path(Squad &sq, const Unit &leader) {
	sq.path_tick = tick;
	int s = cidx(leader.pos);
	int g = cidx(sq.goal);
	// 建物を狙うときは、建物のマス（入れない）ではなく、自分の行ける所で建物にいちばん近いマスへ向かう
	if (sq.order == ORDER_ATTACK && sq.target_squad >= 0 && units[squads[sq.target_squad].leader].fixed && !leader.fly) {
		int own = region_in(leader.mt, s);
		if (own >= 0) {
			int best = -1, best_d = 1 << 30;
			int gx = g % W, gy = g / W;
			for (int r = 1; r <= 4 && best < 0; r++) {
				for (int y = std::max(0, gy - r); y <= std::min(H - 1, gy + r); y++) {
					for (int x = std::max(0, gx - r); x <= std::min(W - 1, gx + r); x++) {
						int c = y * W + x;
						if (region_in(leader.mt, c) != own) continue;
						int d = (x - gx) * (x - gx) + (y - gy) * (y - gy);
						if (d < best_d) { best_d = d; best = c; }
					}
				}
			}
			if (best >= 0) g = best;
		}
	}
	// 橋の上と下（#49）：出発は隊長の立つ面。敵の部隊を狙うときは、その隊長の立つ面を行き先にする
	int goal_under = -1;
	if (has_under() && sq.order == ORDER_ATTACK && sq.target_squad >= 0) {
		const Unit &enemy = units[squads[sq.target_squad].leader];
		goal_under = enemy.lv == 2 ? 1 : 0;
	}
	sq.path = find_path_mt(s % W, s / W, g % W, g / W, leader.mt, leader.team, leader.lv == 2, goal_under);
	sq.path_i = 0;
}

Vec2 Battle::leader_goal(Squad &sq, const Unit &leader) {
	while (sq.path_i < (int)sq.path.size() && leader.pos.distance_to(sq.path[sq.path_i]) < 0.6f) {
		sq.path_i++;
	}
	if (sq.path_i < (int)sq.path.size()) {
		return sq.path[sq.path_i];
	}
	return sq.goal;
}

bool Battle::leash_allows(const Unit &u, const Unit &o) const {
	if (u.squad < 0 || u.squad >= (int)squads.size()) return true;
	const Squad &sq = squads[u.squad];
	if (sq.leash_unit < 0 || sq.leash_unit >= (int)units.size() || !units[sq.leash_unit].alive) return true;
	const UnitType &t = types[u.type];
	const float reach = std::max(0.0f, t.reach + u.m_range);
	const float limit = sq.leash_radius + reach + o.radius;
	return (o.pos - units[sq.leash_unit].pos).length_sq() <= limit * limit;
}

// 隊長がつないだ先から半径より遠ければ、update_follow と同じ動き方で戻る。つないだ先が倒れたら外す。
bool Battle::update_leash(Squad &sq, const Unit &leader) {
	if (sq.leash_unit < 0 || sq.leash_unit >= (int)units.size() || !units[sq.leash_unit].alive) {
		sq.leash_unit = -1;
		sq.leash_radius = 0;
		return false;
	}
	const Unit &anchor = units[sq.leash_unit];
	if (anchor.id == leader.id) return false;   // 隊長自身につないだときは何もしない
	const Vec2 offset = anchor.pos - leader.pos;
	const float distance = offset.length();
	if (distance <= sq.leash_radius) return false;
	sq.leash_returning = true;
	if (sq.order == ORDER_MOVE && sq.path_tick >= 0 && tick - sq.path_tick < 8) return true;
	const float stop = std::min(1.4f, std::max(0.0f, sq.leash_radius * 0.5f));
	const Vec2 goal = landing(distance > 0 ? anchor.pos - offset * (stop / distance) : anchor.pos, leader.mt);
	if (sq.order != ORDER_MOVE || sq.path_tick < 0 || sq.goal.distance_to(goal) >= 0.8f) {
		sq.order = ORDER_MOVE;
		sq.target_squad = -1;
		sq.has_arrive_facing = false;
		sq.goal = goal;
		make_path(sq, leader);
	}
	return true;
}

bool Battle::set_squad_leash(int squad, int unit, float radius) {
	if (squad < 0 || squad >= (int)squads.size() || unit < -1 || unit >= (int)units.size()) return false;
	if (unit >= 0 && !(std::isfinite(radius) && radius > 0 && radius <= 256)) return false;
	squads[squad].leash_unit = unit;
	squads[squad].leash_radius = unit < 0 ? 0.0f : radius;
	return true;
}

bool Battle::set_squad_cpu_always(int squad, bool on) {
	if (squad < 0 || squad >= (int)squads.size()) return false;
	squads[squad].cpu_always = on;
	return true;
}

// 配置番号と生存者の体力は維持し、死亡通知を発生させず戦場から外す。
bool Battle::withdraw_squad(int squad) {
	if (winner != -1 || squad < 0 || squad >= (int)squads.size()) return false;
	Squad &sq = squads[squad];
	if (!sq.alive || sq.withdrawn || sq.team > 1) return false;
	if (std::any_of(sq.members.begin(), sq.members.end(), [&](int id) { return units[id].fixed; })) return false;
	bool evacuated = false;
	for (int id : sq.members) {
		Unit &unit = units[id];
		if (!unit.alive) continue;
		deactivate_unit(unit);
		unit.strike = {};
		evacuated = true;
	}
	if (!evacuated) return false;
	release_squad(squad);
	sq.path_i = 0;
	sq.alive = false;
	sq.withdrawn = true;
	return true;
}

// HP が減ると逃げる（#1992、原作 0x57DBB0・0x578110・0x578300）。逃げている間は真を返す。
//   逃げていない人の HP の割合が retreat_at より小さければ逃げ始め、逃げている人の割合が retreat_at × 1.2 を超えれば止める。
//   逃げる先は同じ陣営の召喚でない人の出た位置の平均（原作は陣営の出撃の四角の真ん中）。道は探さず、まっすぐ歩く（仮）。
bool Battle::update_retreat(Unit &u, const UnitType &t) {
	const float ratio = u.max_hp > 0 ? u.hp / u.max_hp : 1.0f;
	// 全軍の撤退中は、体力に関係なく逃げ始め、止めない（原作の止める条件に「軍の作戦が 4 でない」がある）。
	const bool army = u.team >= 0 && u.team < 4 && army_retreating[u.team] && !u.fixed;
	if (!u.retreating) {
		if (!army && ratio >= t.retreat_at) return false;
		u.retreating = true;
	} else if (!army && ratio > t.retreat_at * 1.2f) {
		u.retreating = false;
		Event e;
		e.type = EV_RETREAT;
		e.a = u.id;
		e.b = -1;
		e.value = 0;
		events.push_back(e);
		return false;
	} else {
		u.target = -1;
		// 原作 0x57D999 の「境界の外かつ近傍に敵なし」をマス単位で近似。
		// 退却先のある側だけ、出撃位置に近い左右の端へ向かう。地図外座標を
		// 保存せず、端の1マスに到達した本人だけを死亡通知なしで戦場から外す。
		if (rules.vt.has_retreat_destinations && u.team >= 0 && u.team < 2 && rules.vt.retreat_destinations[u.team]) {
			const bool left = u.home.x < W * 0.5f;
			const bool edge = left ? u.pos.x < 1.0f : u.pos.x >= W - 1.0f;
			if (edge && nearest_enemy(u, 2.0f) < 0) {
				// 部隊ごとの一括撤退印は使わない。先に消去された別の兵まで帰還させないため。
				if (dismiss_unit(u.id)) {
					u.retreating = true;  // 生存して場外に出た印。死亡・通常の消去では立てない。
				}
			} else {
				move_to(u, Vec2(left ? 0.5f : W - 0.5f, u.home.y), t.retreat_speed);
			}
		} else {
			move_to(u, retreat_goal(u), t.retreat_speed);
		}
		return true;
	}
	Event e;
	e.type = EV_RETREAT;
	e.a = u.id;
	e.b = -1;
	e.value = 1;
	events.push_back(e);
	u.target = -1;
	move_to(u, retreat_goal(u), t.retreat_speed);
	return true;
}

Vec2 Battle::retreat_goal(const Unit &u) const {
	Vec2 sum;
	int count = 0;
	for (const Unit &o : units) {
		if (o.team != u.team || o.summon_source >= 0 || o.fixed) continue;
		sum = sum + o.home;
		count++;
	}
	return count > 0 ? sum / (float)count : u.home;
}

// ---- 全軍の撤退（rules.vt.army_retreat、原作 0x447DFE〜0x447E56・0x44CF80、研究 REF_BATTLE_AI_MORALE §B） ----
// 陣営ごとの閾値 T を戦闘の始めに決める。乱数 r は種と陣営の番号から作る（戦闘の乱数は引かない）。
void Battle::setup_army_retreat(uint64_t seed) {
	army_retreating.fill(false);
	const auto &v = rules.vt;
	for (int team = 0; team < 4; team++) {
		uint64_t z = seed + 0x9E3779B97F4A7C15ULL * (uint64_t)(team + 1);
		z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
		z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
		z ^= z >> 31;
		const float r = (float)(z & 32767) / 32768.0f;
		const float b = v.army_kosen * v.army_retreat_coe[1] / 100.0f;
		const float w = b * v.army_retreat_coe[0] / 100.0f;
		army_retreat_at[team] = std::max(v.army_retreat_coe[2] / 100.0f, b - w + 2.0f * w * r);
	}
}

// 1人の戦力（原作 0x515000 が足す UnitDef +0x1C4）。書いていなければ最大体力 ÷ 10（仮）。
float Battle::army_strength_of(const Unit &u) const {
	const float s = types[u.type].army_strength;
	return s > 0.0f ? s : u.max_hp * 0.1f;
}

// army_review_frames ごとに見直す（原作は軍の作戦の見直しのたび。0x44AEBF・0x44B700・0x44C705・0x44CF3E）。
//   自軍の戦力＝倒れていない兵の全部、敵の戦力＝倒れていない部隊の兵（召喚と置物を除く）。自軍が 0 なら分母は 1。
//   一度撤退を始めた陣営は止めない（原作の 0x44CF80 は作戦を 4 にする）。
void Battle::update_army_retreat() {
	const float per_tick = classic_frames_per_tick();
	const int period = std::max(1, (int)std::lround(rules.vt.army_review_frames / std::max(0.001f, per_tick)));
	if (tick % period != 0) return;
	std::array<float, 4> own{}, enemy{};
	for (const Unit &u : units) {
		if (!u.alive || u.fixed || u.team < 0 || u.team >= 4) continue;
		const float s = army_strength_of(u);
		own[u.team] += s;
		if (u.summon_source < 0) enemy[u.team] += s;
	}
	for (int team = 0; team < 4; team++) {
		// 原作の大きな閾値を模倣せず、退却先がない側には全軍撤退を命じない。
		if (rules.vt.has_retreat_destinations && !rules.vt.retreat_destinations[team]) continue;
		if (army_retreating[team] || own[team] <= 0.0f) continue;
		float foes = 0.0f;
		for (int other = 0; other < 4; other++) {
			if (other != team) foes += enemy[other];
		}
		if (foes / std::max(1.0f, own[team]) > army_retreat_at[team]) army_retreating[team] = true;
	}
}

} // namespace vx
