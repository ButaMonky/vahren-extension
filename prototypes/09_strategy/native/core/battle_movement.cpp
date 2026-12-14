// 歩く・押し合い。
// ・move_to：1体を行き先へ1刻みぶん動かす（地形・高さ・速さを見る）。
// ・separate・push_pair：重なったユニットを押し戻す（押し合いの半径は press_radius_of）。
// ・try_move：動けるかを確かめて動かす。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

void Battle::move_to(Unit &u, Vec2 goal, float mult) {
	const UnitType &t = types[u.type];
	Vec2 to = goal - u.pos;
	float dist = to.length();
	if (dist < 0.0001f) {
		return;
	}
	int c = cidx(u.pos);
	// 加算が無いときは兵種の値をそのまま使う（従来と同じ計算にする）。
	float spd = (u.add_speed != 0.0f ? std::max(0.0f, t.speed + u.add_speed) : t.speed) * mult * u.m_speed;
	if (u.classic_slow_time > 0) spd *= std::max(0.0f, u.classic_slow_per);   // 技中移動力（#1877、原作 0x579053）
	if (rules.vt.enabled) spd *= rules.vt.move_scale;   // 新方式：歩く速さ move の換算（§2。既定 1 = そのまま）
	if (!hazards.empty()) {   // 流されている間は自分で歩けない・歩きが弱まる（#818）
		const float swept = swept_walk_scale(u);
		if (swept <= 0.0f) {
			return;
		}
		if (swept < 1.0f) {
			spd *= swept;
		}
	}
	if (!u.fly) {
		if (const MoveLayer *L = layer(u.mt)) {
			spd *= 10.0f / (float)L->cost[c] * L->speed[c];
		} else {
			spd *= 10.0f / (float)move_cost[c];
		}
	}
	float step_len = std::min(dist, spd * dt);
	Vec2 dir = to / dist;
	u.facing = dir;
	Vec2 np = u.pos + dir * step_len;
	if (!in_map(np)) {
		return;
	}
	int nc = cidx(np);
	if (nc != c && !u.fly) {
		int up = hts[nc] - hts[c];
		if (up > 0) {
			np = u.pos + dir * (step_len * rules.uphill_speed);
		} else if (up < 0) {
			np = u.pos + dir * (step_len * rules.downhill_speed);
		}
		nc = cidx(np);
	}
	if (step_ok(u, c, nc)) {
		u.pos = np;
		return;
	}
	// 壁沿いに滑る
	if (std::fabs(dir.x) > 0.2f) {
		Vec2 ap = u.pos + Vec2(dir.x > 0 ? step_len : -step_len, 0.0f);
		int ac = cidx(ap);
		if (in_map(ap) && step_ok(u, c, ac)) {
			u.pos = ap;
			return;
		}
	}
	if (std::fabs(dir.y) > 0.2f) {
		Vec2 ap = u.pos + Vec2(0.0f, dir.y > 0 ? step_len : -step_len);
		int ac = cidx(ap);
		if (in_map(ap) && step_ok(u, c, ac)) {
			u.pos = ap;
		}
	}
}

void Battle::separate() {
	static const int FWD[4][2] = { { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } };
	for (Unit &a : units) {
		if (!a.alive) {
			continue;
		}
		for (int j = next[a.id]; j >= 0; j = next[j]) {
			push_pair(a, units[j]);
		}
		int gx = std::clamp((int)a.pos.x, 0, W - 1);
		int gy = std::clamp((int)a.pos.y, 0, H - 1);
		for (const auto &d : FWD) {
			int nx = gx + d[0], ny = gy + d[1];
			if (nx < 0 || ny >= H || nx >= W) {
				continue;
			}
			for (int k = head[ny * W + nx]; k >= 0; k = next[k]) {
				push_pair(a, units[k]);
			}
		}
	}
	// 大きいユニット（ボスなど）は隣の区画より遠くまで届くので、別に調べる
	for (Unit &a : units) {
		const float big = std::max(a.radius, press_radius_of(a));
		if (!a.alive || big <= 1.0f) {
			continue;
		}
		int reach = (int)std::ceil(big * 2.0f) + 1;
		int gx = std::clamp((int)a.pos.x, 0, W - 1);
		int gy = std::clamp((int)a.pos.y, 0, H - 1);
		for (int yy = std::max(0, gy - reach); yy <= std::min(H - 1, gy + reach); yy++) {
			for (int xx = std::max(0, gx - reach); xx <= std::min(W - 1, gx + reach); xx++) {
				if (std::abs(xx - gx) <= 1 && std::abs(yy - gy) <= 1) {
					continue;
				}
				for (int j = head[yy * W + xx]; j >= 0; j = next[j]) {
					if (j != a.id) {
						push_pair(a, units[j]);
					}
				}
			}
		}
	}
}

void Battle::push_pair(Unit &a, Unit &b) {
	if (a.fly != b.fly || !a.alive || !b.alive || a.fixed || b.fixed) {
		return;   // 建物は押し合わない（建物のマスはもともと通れない）
	}
	Vec2 d = b.pos - a.pos;
	// 押し合いは押し合いの半径（#1990。書いていなければ radius）で見る。
	const float pa = press_radius_of(a), pb = press_radius_of(b);
	float min_d = pa + pb;
	float ls = d.length_sq();
	if (ls >= min_d * min_d) {
		return;
	}
	float len = std::sqrt(ls);
	Vec2 nrm = len > 0.0001f ? d / len : (a.id < b.id ? Vec2(1, 0) : Vec2(-1, 0));
	float over = (min_d - len) * 0.5f;
	float ra = pa * pa;
	float rb = pb * pb;
	float wa = rb / (ra + rb);
	try_move(a, a.pos - nrm * (over * wa));
	try_move(b, b.pos + nrm * (over * (1.0f - wa)));
}

// 押し合いの半径（#1990、原作 radius_press）。兵種に書いていなければ体の半径。
float Battle::press_radius_of(const Unit &u) const {
	const float p = u.type >= 0 && u.type < (int)types.size() ? types[u.type].press_radius : 0.0f;
	return p > 0.0f ? p : u.radius;
}

void Battle::try_move(Unit &u, Vec2 p) {
	if (!in_map(p)) {
		return;
	}
	int c = cidx(u.pos);
	int nc = cidx(p);
	if (step_ok(u, c, nc)) {
		u.pos = p;
	}
}

} // namespace vx
