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
	float spd = unit_stat(u, t, STAT_MOVE) * mult * u.m_speed;   // 能力は CombatModel::stat（#2037）
	if (u.classic_slow_time > 0) {
		// Classic movement-start is blocked while this skill's walk multiplier stops walking.
		// A walk order cannot turn the unit without starting a step; attack facing is separate.
		if (rules.vt.enabled && u.classic_slow_per <= 0.0f) return;
		spd *= std::max(0.0f, u.classic_slow_per);
	}
	spd = combat().walk_speed(*this, spd);   // 能力の計算の型ごとの換算（原作式は move_scale を掛ける）
	if (!hazards.empty()) {   // 流されている間は自分で歩けない・歩きが弱まる（#818）
		const float swept = swept_walk_scale(u);
		if (swept <= 0.0f) {
			return;
		}
		if (swept < 1.0f) {
			spd *= swept;
		}
	}
	// 橋の下（#49）では下の面の重さ・速さを使う（下を通れる橋が無ければ under_k はいつも -1）
	const int under_k = u.lv == 2 && has_under() ? under_of[c] : -1;
	if (under_k >= 0 && !u.fly) {
		const size_t at = (size_t)under_k * under_nm + (u.mt < under_nm ? u.mt : 0);
		spd *= 10.0f / (float)under_cost[at] * under_speed[at];
	} else if (!u.fly) {
		if (const MoveLayer *L = layer(u.mt)) {
			spd *= 10.0f / (float)L->cost[c] * L->speed[c];
		} else {
			spd *= 10.0f / (float)move_cost[c];
		}
	}
	float step_len = std::min(dist, spd * dt);
	Vec2 dir = to / dist;
	u.set_facing(dir);
	Vec2 np = u.pos + dir * step_len;
	if (!in_map(np)) {
		return;
	}
	int nc = cidx(np);
	if (nc != c && !u.fly) {
		// 橋の上と下（#49）：下を通れるマスに出入りするときだけ、立つ面の高さの差を使う
		int up = has_under() && (under_of[c] >= 0 || under_of[nc] >= 0) ? rise_to(u, c, nc) : hts[nc] - hts[c];
		if (up > 0) {
			np = u.pos + dir * (step_len * rules.uphill_speed);
		} else if (up < 0) {
			np = u.pos + dir * (step_len * rules.downhill_speed);
		}
		nc = cidx(np);
	}
	if (const int lv = try_step(u, c, nc); lv >= 0) {
		u.pos = np;
		u.lv = (uint8_t)lv;
		return;
	}
	// 壁沿いに滑る
	if (std::fabs(dir.x) > 0.2f) {
		Vec2 ap = u.pos + Vec2(dir.x > 0 ? step_len : -step_len, 0.0f);
		int ac = cidx(ap);
		if (in_map(ap)) {
			if (const int lv = try_step(u, c, ac); lv >= 0) {
				u.pos = ap;
				u.lv = (uint8_t)lv;
				return;
			}
		}
	}
	if (std::fabs(dir.y) > 0.2f) {
		Vec2 ap = u.pos + Vec2(0.0f, dir.y > 0 ? step_len : -step_len);
		int ac = cidx(ap);
		if (in_map(ap)) {
			if (const int lv = try_step(u, c, ac); lv >= 0) {
				u.pos = ap;
				u.lv = (uint8_t)lv;
			}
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
	if (a.fly != b.fly || !a.alive || !b.alive || a.fixed || b.fixed || split_layers(a, b)) {
		return;   // 建物は押し合わない（建物のマスはもともと通れない）。橋の上と橋の下も押し合わない（#49）
	}
	Vec2 d = b.pos - a.pos;
	// 押し合いは押し合いの半径（#1990。書いていなければ radius）で見る。
	const float pa = press_radius_of(a), pb = press_radius_of(b);
	float min_d = pa + pb;
	float ls = d.length_sq();
	// 原作の歩行開始は移動力0なら戻る（0x57C67C）。Exの重なり解消でも
	// 歩けない側を運ばず、移動側だけを離す。技や地形による外力は別経路。
	// 能力を調べるのは接触しうる組だけ。旧方式では従来の重みを使う。
	if (rules.vt.enabled && ls < std::max({min_d * min_d, 0.25f * 0.25f, a.radius * a.radius, b.radius * b.radius})) {
		const bool still_a = unit_stat(a, types[a.type], STAT_MOVE) == 0.0f;
		const bool still_b = unit_stat(b, types[b.type], STAT_MOVE) == 0.0f;
		if (still_a && still_b) return;
		if (still_a || still_b) {
			const Unit &obstacle = still_a ? a : b;
			Unit &walker = still_a ? b : a;
			// 通常戦闘の占有照会（0x4E5264〜0x4E52AA）。候補が移動・素早さ0で
			// 技ゲージ未達なら候補半径0。同軍では歩く側の半径も8pxに差し替える。
			if (unit_stat(obstacle, types[obstacle.type], STAT_SPEED) == 0.0f &&
					!vt_border_reached(obstacle.vt_skill_gauge)) {
				min_d = a.team == b.team ? 8.0f / 32.0f : walker.radius;
			}
			if (ls >= min_d * min_d) return;
			const float len = std::sqrt(ls);
			const Vec2 away = len > 0.0001f ? (walker.pos - obstacle.pos) / len : Vec2(1, 0);
			try_move(walker, walker.pos + away * ((min_d - len) * 0.5f));
			return;
		}
	}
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
	if (const int lv = try_step(u, c, nc); lv >= 0) {
		u.pos = p;
		u.lv = (uint8_t)lv;
	}
}

} // namespace vx
