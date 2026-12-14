// 部隊の作戦（CPU の判断）：部隊ごとに「どこへ行くか・誰を狙うか」を決める。
// 入口：Battle::update_squad（1刻みに1回、部隊ごとに呼ばれる）。
// ・動き方の型（Squad::mv.style）で分かれる：原作式（classic）は battle_move_style.cpp の update_squad_classic、
//   それ以外（Ex 式）は下の「ときどき一番近い敵の部隊を選び直す」。
// ・新しい CPU の考え方を足すとき：動き方の型を1つ足し（battle_core.h の MOVE_STYLE_*）、update_squad の switch に
//   1行足して、自分の関数（例：update_squad_xxx）を呼ぶ。既存の型の中身は変えなくてよい。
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
	// 動き方の型（#1813）で、CPU の部隊の命令の出し方を分ける。classic が命令を出したら、ここで終わる。
	switch (sq.mv.style) {
	case MOVE_STYLE_CLASSIC:
		if (update_squad_classic(sq, leader)) return;
		break;
	default:
		break;
	}
	// CPU の部隊は、ときどき一番近い敵の部隊を選び直す
	if (sq.mv.style == MOVE_STYLE_EX && cpu_drives(sq) && !sq.manual && !sq.hold && (tick + sq.id * 7) % 60 == 1) {
		int best = -1;
		float best_d = 1e30f;
		for (const Squad &o : squads) {
			if (!o.alive || o.team == sq.team) {
				continue;
			}
			const Unit &ol = units[o.leader];
			if (ol.fixed && !ol.auto_target) {
				continue;   // 狙わない建物
			}
			if (untargetable(ol) || (sq.leash_unit >= 0 && !leash_allows(leader, ol))) {
				continue;   // 狙われない隊長・つないだ範囲の外（召喚 SA）
			}
			if (melee_walker(leader) && !ol.fixed && !ol.fly && !same_region(leader, ol)) {
				continue;   // 歩いて行けない所にいる部隊は選ばない
			}
			float d = (leader.pos - units[o.leader].pos).length_sq();
			if (d < best_d) {
				best_d = d;
				best = o.id;
			}
		}
		if (best >= 0 && (sq.order != ORDER_ATTACK || sq.target_squad != best)) {
			sq.order = ORDER_ATTACK;
			sq.has_arrive_facing = false;
			sq.target_squad = best;
			sq.path_tick = -1000;
		}
	}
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
	sq.path = find_path_mt(s % W, s / W, g % W, g / W, leader.mt, leader.team);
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
	if (!u.retreating) {
		if (ratio >= t.retreat_at) return false;
		u.retreating = true;
	} else if (ratio > t.retreat_at * 1.2f) {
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
		move_to(u, retreat_goal(u), t.retreat_speed);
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

} // namespace vx
