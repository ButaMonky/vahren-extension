// 地図の下調べと、戦闘中の地形の変化。
// ・どのマスを歩けるか（walkable・can_step・build_edges）、歩いて行ける範囲のまとまり（build_regions：同じまとまりなら歩いて行ける）。
// ・マスの効果（effects_at）、危ない場所＝流れ・溶岩など（apply_hazards）。
// ・戦闘中の地形の書き換え（set_cells・set_move_layer・switch_map・set_gate_cells＝門の開け閉め）。
// 地形の種類を足すとき：データ側（data/terrains）で足せる。ここを変えるのは「歩ける・歩けない」の決まり自体を変えるときだけ。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

int Battle::cidx(Vec2 p) const {
	int x = std::clamp((int)p.x, 0, W - 1);
	int y = std::clamp((int)p.y, 0, H - 1);
	return y * W + x;
}

void Battle::set_traversal(const std::vector<uint8_t> &flags, const std::vector<int> &up, const std::vector<int> &down) {
	borders = flags.size() == size_t(W * H) ? flags : std::vector<uint8_t>{};
	edges_current.clear();
	step_limit = up;
	drop_limit = down;
	if (!in_nb[0].empty()) {
		build_edges(0);
		build_edges(1);
		build_regions_mt(0);
		if (has_under()) build_under();   // 橋の下の面（#49）の道も登れる段差で変わる
	}
}

bool Battle::ok(int a, int b, int mt) const {
	const MoveLayer *L = layer(mt);
	int up = mt == 1 ? -1 : (L ? L->max_step : rules.max_step);
	if (mt >= 0 && mt < int(step_limit.size())) up = step_limit[mt];
	int down = mt >= 0 && mt < int(drop_limit.size()) ? drop_limit[mt] : up;
	if (mt != 1) {
		if (walk[a] == 2 || walk[b] == 2 || !walkable(b, mt)) return false;
		if (!borders.empty() && a != b) {
			const int dx = b % W - a % W, dy = b / W - a / W;
			if (dx && dy) {
				const int c = a + dx, d = a + dy * W;
				return ok(a,c,mt) && ok(c,b,mt) && ok(a,d,mt) && ok(d,b,mt);
			}
			const int value = (borders[std::min(a,b)] >> (dy ? 2 : 0)) & 3;
			if (value) return value == 1;
		}
	}
	const int diff = hts[b] - hts[a];
	return (up < 0 || diff <= up) && (down < 0 || -diff <= down);
}

// マス c にその動き方で入れるか
bool Battle::walkable(int c, int mt) const {
	if (mt == 1) {
		return true;
	}
	if (const MoveLayer *L = layer(mt)) {
		return L->walk[c] == 1;
	}
	return walk[c] == 1;
}

bool Battle::can_step(int ax, int ay, int bx, int by, int mt) const {
	if (bx < 0 || by < 0 || bx >= W || by >= H) {
		return false;
	}
	return ok(ay * W + ax, by * W + bx, mt);
}

static const int DIRS[8][2] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } };

void Battle::build_edges(int mt) {
	rebuild_edges(mt, nullptr);
}

// 高さ・歩行・費用が変わったマスは、隣接する行先の斜め進入にも使われる。
// その3×3だけを再計算。接続の変更を呼び出し側に返す。
bool Battle::rebuild_edges(int mt, const std::vector<int> *cells) {
	MoveLayer *L = mt >= 2 && mt - 2 < (int)extra.size() ? &extra[mt - 2] : nullptr;
	std::vector<int> &nb = L ? L->in_nb : in_nb[mt];
	std::vector<int> &cost = L ? L->in_cost : in_cost[mt];
	bool fly = mt == 1;
	const int n = W * H;
	if (mt >= (int)edges_current.size()) edges_current.resize(mt + 1, 0);
	const bool full = !cells || !edges_current[mt] || (int)nb.size() != n*8 || (int)cost.size() != n*8
			|| cells->size() > size_t(n / 16);
	std::vector<int> nearby;
	if (full) {
		nb.assign(n * 8, -1);
		cost.assign(n * 8, 0);
	} else {
		nearby.reserve(cells->size() * 9);
		for (int c : *cells) {
			if (c < 0 || c >= n) continue;
			const int x = c % W, y = c / W;
			for (int row = std::max(0, y-1); row <= std::min(H-1, y+1); ++row)
				for (int col = std::max(0, x-1); col <= std::min(W-1, x+1); ++col)
					nearby.push_back(row * W + col);
		}
		std::sort(nearby.begin(), nearby.end());
		nearby.erase(std::unique(nearby.begin(), nearby.end()), nearby.end());
	}
	// 端点の範囲確認は各方向につき一度。層の設定はこの更新中は不変。
	const auto &allowed_cells = L ? L->walk : walk;
	const int rise = mt < int(step_limit.size()) ? step_limit[mt] : (fly ? -1 : (L ? L->max_step : rules.max_step));
	const int drop = mt < int(drop_limit.size()) ? drop_limit[mt] : rise;
	const auto edge_ok = [&](int ax, int ay, int bx, int by) {
		const int a = ay * W + ax, b = by * W + bx;
		if (!fly) {
			if (walk[a] == 2 || walk[b] == 2 || allowed_cells[b] != 1) return false;
			if (!borders.empty()) {
				if (ax != bx && ay != by) return ok(a, b, mt);
				const int mode = (borders[std::min(a,b)] >> (ay != by ? 2 : 0)) & 3;
				if (mode) return mode == 1;
			}
		}
		const int delta = hts[b] - hts[a];
		return (rise < 0 || delta <= rise) && (drop < 0 || -delta <= drop);
	};
	bool changed = full;
	const int count = full ? n : (int)nearby.size();
	for (int index = 0; index < count; ++index) {
		const int i = full ? index : nearby[index];
		int cx = i % W, cy = i / W;
		for (int k = 0; k < 8; k++) {
			int dx = DIRS[k][0], dy = DIRS[k][1];
			int fx = cx - dx, fy = cy - dy;   // from から c へ進む
			const bool diag = dx != 0 && dy != 0;
			bool allowed = fx >= 0 && fy >= 0 && fx < W && fy < H;
			if (allowed && diag && !fly && !borders.empty()) {
				// 境界のある地図での斜め移動は、縦横の2経路・4辺がすべて通れるときだけ。
				// 終点側の2辺はこのマスの先頭4方向で判定済み。始点側の2辺だけ追加で調べる。
				allowed = nb[i * 8 + (dx > 0 ? 0 : 1)] >= 0 && nb[i * 8 + (dy > 0 ? 2 : 3)] >= 0
						&& edge_ok(fx, fy, cx, fy) && edge_ok(fx, fy, fx, cy);
			} else if (allowed) {
				allowed = edge_ok(fx, fy, cx, cy)
						&& (!diag || (edge_ok(fx, fy, cx, fy) && edge_ok(fx, fy, fx, cy)));
			}
			const int from = allowed ? fy * W + fx : -1;
			if (nb[i * 8 + k] != from) changed = true;
			nb[i * 8 + k] = from;
			if (!allowed) {
				cost[i * 8 + k] = 0;
				continue;
			}
			int base = fly ? 10 : (L ? L->cost[i] : move_cost[i]);
			int c = base * (diag ? 14 : 10) / 10;
			if (!fly) {
				int up = hts[i] - hts[fy * W + fx];
				if (up > 0) {
					c += rules.uphill_cost * up;
				}
			}
			cost[i * 8 + k] = c;
		}
	}
	edges_current[mt] = 1;
	return changed;
}

uint32_t Battle::effects_at(Vec2 p, bool fly) const {
	uint32_t out = 0;
	if (!fly && in_map(p)) {
		out |= terrain_fx[cidx(p)];
	}
	for (const Zone &z : zones) {
		bool in = false;
		if (z.shape == 0) {
			in = p.distance_to(Vec2(z.cx, z.cy)) <= z.r;
		} else {
			in = p.x >= z.x0 && p.y >= z.y0 && p.x < z.x1 + 1 && p.y < z.y1 + 1;
		}
		if (in) {
			out |= z.effect_bit;
		}
	}
	return out;
}

// 歩行用の隣接表をたどり、つながったマスに走査順で同じ番号を付ける。
void Battle::build_regions() {
	build_regions_mt(0);
	for (int k = 0; k < (int)extra.size(); k++) {
		build_regions_mt(k + 2);
	}
}

// 動き方 mt の区域番号を作る（0 = 歩き、2 以降 = 追加した動き方。番号の付け方は歩きと同じ）
void Battle::build_regions_mt(int mt) {
	MoveLayer *L = mt >= 2 && mt - 2 < (int)extra.size() ? &extra[mt - 2] : nullptr;
	if (mt == 1 || (mt >= 2 && !L)) {
		return;
	}
	std::vector<int> &region = L ? L->region : this->region;
	const std::vector<uint8_t> &walk = L ? L->walk : this->walk;
	const std::vector<int> &in_nb0 = L ? L->in_nb : in_nb[0];
	region.assign(W * H, -1);
	std::vector<int> q;
	int next_id = 0;
	for (int i = 0; i < W * H; i++) {
		if (walk[i] != 1 || region[i] >= 0 || is_gate(i)) continue;
		region[i] = next_id;
		q.clear();
		q.push_back(i);
		for (size_t qi = 0; qi < q.size(); qi++) {
			int c = q[qi];
			for (int k = 0; k < 8; k++) {
				int f = in_nb0[c * 8 + k];
				// 下りだけ可能な道も区域には含める。実際の進行方向は経路表で判定する。
				if (f < 0 && mt < int(step_limit.size()) && mt < int(drop_limit.size()) && step_limit[mt] != drop_limit[mt]) {
					int x = c%W + DIRS[k][0], y = c/W + DIRS[k][1];
					if (x >= 0 && x < W && y >= 0 && y < H && in_nb0[(y*W+x)*8+k] == c) f = y*W+x;
				}
				if (f >= 0 && walk[f] == 1 && region[f] < 0 && !is_gate(f)) { region[f] = next_id; q.push_back(f); }
			}
		}
		next_id++;
	}
}

void Battle::refresh_region_edges(int mt, const std::vector<int> &cells, bool changed, const std::vector<int> *dirty) {
	const bool valid = mt < int(edges_current.size()) && edges_current[mt];
	if (!rebuild_edges(mt, dirty ? dirty : &cells) && !changed) return;
	if (!valid || !patch_regions(mt, cells)) build_regions_mt(mt);
}

// 通行が変わる辺は変更マスの周囲1マス以内。さらに外にある境界を調べる。
// 同じ旧区域の境界が局所探索だけでつながれば、外の迂回路を探す必要がない。
bool Battle::patch_regions(int mt, const std::vector<int> &cells) {
	const int n = W * H;
	if (n < 256 || cells.empty() || cells.size() > size_t(n / 16)) return false;
	if (mt < int(step_limit.size()) && mt < int(drop_limit.size()) && step_limit[mt] != drop_limit[mt]) return false;
	MoveLayer *layer = mt == 0 ? nullptr : &extra[mt - 2];
	auto &ids = layer ? layer->region : region;
	const auto &steps = layer ? layer->in_nb : in_nb[0];
	const auto &pass = layer ? layer->walk : walk;
	if (int(ids.size()) != n) return false;
	int x0 = W, y0 = H, x1 = -1, y1 = -1;
	for (int i : cells) {
		if (i < 0 || i >= n) continue;
		x0 = std::min(x0, i % W);
		y0 = std::min(y0, i / W);
		x1 = std::max(x1, i % W);
		y1 = std::max(y1, i / W);
	}
	if (x1 < 0) return false;
	x0 = std::max(0, x0 - 4);
	y0 = std::max(0, y0 - 4);
	x1 = std::min(W - 1, x1 + 4);
	y1 = std::min(H - 1, y1 + 4);
	const int width = x1 - x0 + 1, area = width * (y1 - y0 + 1);
	if (area > n / 4) return false;
	// 境界表なしでは出発側だけが角を通れる場合がある。高さが二種類以内なら
	// 到達可能な対角の両端は同じ高さか、地図全体の差が許容内なので往復可能。
	if (borders.empty()) {
		const int first = hts.front();
		int other = first;
		for (int h : hts) {
			if (h == first || h == other) continue;
			if (other != first) return false;
			other = h;
		}
	}
	std::vector<int> local(area, -1), queue;
	std::vector<int> outside(n, -1);
	int groups = 0;
	for (int pos = 0; pos < area; ++pos) {
		const int start = (y0 + pos / width) * W + x0 + pos % width;
		if (local[pos] >= 0 || pass[start] != 1 || is_gate(start)) continue;
		local[pos] = groups;
		queue.clear();
		queue.push_back(start);
		for (size_t j = 0; j < queue.size(); ++j) {
			const int c = queue[j], x = c % W, y = c / W;
			if ((x == x0 && x > 0) || (x == x1 && x + 1 < W) ||
					(y == y0 && y > 0) || (y == y1 && y + 1 < H)) {
				const int old = ids[c];
				if (old < 0 || old >= n || (outside[old] >= 0 && outside[old] != groups)) return false;
				outside[old] = groups;
			}
			for (int k = 0; k < 8; ++k) {
				const int f = steps[c * 8 + k];
				if (f < 0 || pass[f] != 1 || is_gate(f)) continue;
				const int fx = f % W, fy = f / W;
				if (fx < x0 || fx > x1 || fy < y0 || fy > y1) continue;
				const int slot = (fy - y0) * width + fx - x0;
				if (local[slot] >= 0) continue;
				local[slot] = groups;
				queue.push_back(f);
			}
		}
		++groups;
	}

	// 全域版と同じく最初に出会った順で採番する。境界に触れない外の区域は独立。
	std::vector<int> labels(groups, -1);
	int next = 0;
	for (int y = 0; y < H; ++y) {
		for (int x = 0; x < W; ++x) {
			int &id = ids[y * W + x];
			if (y >= y0 && y <= y1 && x >= x0 && x <= x1) {
				id = local[(y - y0) * width + x - x0];
				if (id < 0) continue;
			} else {
				if (id < 0) continue;
				if (id >= n) return false;   // 不正な旧表は呼び出し側で全域再構築
				int &alias = outside[id];
				if (alias < 0) {
					alias = int(labels.size());
					labels.push_back(-1);
				}
				id = alias;
			}
			if (labels[id] < 0) labels[id] = next++;
			id = labels[id];
		}
	}
	return true;
}

// 区域を比較する。歩けないマスにいる場合は従来の狙い方を使う。
// 動き方 mt でのマス c の区域番号（飛行・分からないときは -1）
int Battle::region_in(int mt, int c) const {
	if (mt == 0) {
		return c < (int)region.size() ? region[c] : -1;
	}
	if (const MoveLayer *L = layer(mt)) {
		return c < (int)L->region.size() ? L->region[c] : -1;
	}
	return -1;
}

// a が自分の動き方で b のいるマスまで歩いて行けるか（分からないときは真）
bool Battle::same_region(const Unit &a, const Unit &b) const {
	// 橋の上と下（#49）：下の面にも区域の番号がある。下の面でつながる区域は同じ番号（battle_under.cpp）
	if (has_under()) return same_region_faces(a, b);
	int ra = region_in(a.mt, cidx(a.pos)), rb = region_in(a.mt, cidx(b.pos));
	return ra < 0 || rb < 0 || ra == rb;
}

void Battle::set_cell_kinds_at(const std::vector<int> &cells, const std::vector<int> &kinds) {
	for (size_t k = 0; k < cells.size() && k < kinds.size(); k++) {
		if (cells[k] >= 0 && cells[k] < (int)cell_kind.size()) {
			cell_kind[cells[k]] = kinds[k];
		}
	}
}

void Battle::set_move_layer(int mt, int max_step, const std::vector<uint8_t> &p_walk, const std::vector<int> &p_cost, const std::vector<float> &p_speed) {
	if (mt < 2 || (int)p_walk.size() != W * H || (int)p_cost.size() != W * H || (int)p_speed.size() != W * H) {
		return;
	}
	if ((int)extra.size() < mt - 1) {
		extra.resize(mt - 1);
	}
	MoveLayer &L = extra[mt - 2];
	L.max_step = max_step;
	L.walk = p_walk;
	L.cost = p_cost;
	L.speed = p_speed;
	build_edges(mt);
	build_regions_mt(mt);
	if (has_under()) build_under();   // 橋の下の面（#49）の道も作り直す
}

bool Battle::independent_layers(int count) const {
	if (count <= 0 || count != (int)extra.size() || has_under() || W <= 0 || H <= 0) return false;
	// 通行ルール変更直後は共通配列を並列中に拡張しない。従来の順次更新で再構築する。
	if (edges_current.size() < extra.size() + 2) return false;
	const size_t n = size_t(W) * H;
	if (walk.size() != n || hts.size() != n) return false;
	for (const MoveLayer &layer : extra) {
		if (layer.walk.size() != n || layer.cost.size() != n || layer.speed.size() != n) return false;
	}
	return true;
}

bool Battle::layer_walk_changes(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &values) const {
	const MoveLayer *m = layer(mt);
	if (!m) return false;
	for (size_t k = 0; k < cells.size() && k < values.size(); ++k) {
		const size_t i = size_t(cells[k]);
		if (i < m->walk.size() && m->walk[i] != values[k]) return true;
	}
	return false;
}

void Battle::set_layer_cells(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &p_walk, const std::vector<int> &p_cost, const std::vector<float> &p_speed) {
	if (mt < 2 || mt - 2 >= (int)extra.size()) {
		return;
	}
	update_layer_only(mt, cells, p_walk, p_cost, p_speed);
	finish_layer_changes();
}

// 追加した移動層1つだけを書く。別の層と並行する間は部隊・橋下・地形共通値を更新しない。
void Battle::update_layer_only(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &p_walk, const std::vector<int> &p_cost, const std::vector<float> &p_speed) {
	if (mt < 2 || mt - 2 >= (int)extra.size()) {
		return;
	}
	MoveLayer &L = extra[mt - 2];
	const size_t n = size_t(W) * H;
	if (L.walk.size() != n || L.cost.size() != n || L.speed.size() != n) return;
	// 高さと穴は set_cells が反映済み。追加移動層で辺に効く差だけを集める。
	// 同じマスが複数回来ても、入力順に書いて最後の値を使う。
	std::vector<int> dirty;
	bool changed = (int)L.region.size() != W * H;
	for (size_t k = 0; k < cells.size() && k < p_walk.size() && k < p_cost.size() && k < p_speed.size(); k++) {
		int i = cells[k];
		if (i >= 0 && i < W * H) {
			if (L.walk[i] != p_walk[k]) changed = true;
			if (L.walk[i] != p_walk[k] || L.cost[i] != p_cost[k]) dirty.push_back(i);
			L.walk[i] = p_walk[k];
			L.cost[i] = p_cost[k];
			L.speed[i] = p_speed[k];
		}
	}
	// 高さと穴は set_cells で反映済み。速度だけの変更は辺の費用を変えない。
	if (!changed && dirty.empty() && size_t(mt) < edges_current.size() && edges_current[mt]
			&& L.in_nb.size() == n * 8 && L.in_cost.size() == n * 8) return;
	// 区域の範囲と番号付けは元のマス列を維持する。無効な辺は全体を再構築する。
	// 大きな通知で全域の区域番号を振り直す条件も元の件数で判定する。
	refresh_region_edges(mt, cells, changed, cells.size() > n / 16 ? nullptr : &dirty);
}

void Battle::finish_layer_changes() {
	if (has_under()) build_under();   // 橋の下の面（#49）の道も作り直す
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) {
			sq.path_tick = -1000;
		}
	}
}

std::vector<int> Battle::regions_of(int mt) const {
	if (mt == 0) {
		return region;
	}
	if (const MoveLayer *L = layer(mt)) {
		return L->region;
	}
	return std::vector<int>(W * H, -1);
}

void Battle::switch_map(int w, int h, const std::vector<int> &heights, const std::vector<uint8_t> &p_walk,
		const std::vector<int> &p_cost, const std::vector<uint32_t> &p_fx, const std::vector<Vec2> &positions) {
	gate_team.clear();
	borders.clear();
	shot_block.clear();   // 物が弾を止める・守るマス（#3117・#3118）は地図ごとに送り直す
	shot_owner.clear();   // 止められた弾が当たる物（#3117 の続き）も地図ごとに送り直す
	rubble_hp.clear();    // 瓦礫の体力（#3117 の続き）も地図ごとに入れ直す
	rubble_armor.clear();
	shot_cover.clear();
	under_cells.clear();  // 橋の下の面（#49）も地図ごとに送り直す（build_under は下の a_g などを作り直した後）
	under_h.clear();
	under_walk.clear();
	under_cost.clear();
	under_speed.clear();
	under_nm = 0;
	under_of.clear();
	under_near.clear();
	under_edges.clear();
	under_fall_pending = false;
	for (Unit &u : units) u.lv = 0;
	W = w;
	H = h;
	hts = heights;
	walk = p_walk;
	move_cost = p_cost;
	terrain_fx = p_fx;
	zones.clear();
	hazards.clear();
	shots.clear();
	piercings.clear();
	ricochets.clear();
	chains.clear();
	arcs.clear();
	classic.clear();
	// 召喚の光が着くのを待つ注文（#2720）：切替で光が消えるので、注文も取り消し、呼び手が数えた分を戻す
	// （作者決定 2026-12-24「取り消す」。新しい地図では呼ばれない。旧地図の座標に出ないようにする）。
	for (const ClassicSummonOrder &order : classic_summon_orders) {
		if (order.caster < 0 || order.caster >= (int)units.size()) continue;
		int &used = order.chain ? units[order.caster].classic_chain_summons : units[order.caster].classic_summons;
		used = std::max(0, used - order.count);
	}
	classic_summon_orders.clear();
	fields.clear();
	projectile_grid_tick = -1;
	pending_area_bursts = 0;
	pending_summons = 0;
	impacts.clear();
	launches.clear();
	beams.clear();
	scripted_casts.clear();
	for (Unit &u : units) {
		u.defeat_anchor = false;
		if (u.id < (int)positions.size()) {
			u.pos = landing(positions[u.id],u.mt);
		}
		u.target = -1;
		u.volley = {};
		u.strike = {};
		u.area_burst = {};
		u.summon_start = u.summon_due = u.summon_profile = -1;
	}
	head.assign(W * H, -1);
	build_edges(0);
	build_edges(1);
	for (int k = 0; k < (int)extra.size(); k++) {   // 追加した動き方は、新しいデータが来るまで歩きと同じにしておく
		extra[k].walk = walk;
		extra[k].cost = move_cost;
		extra[k].speed.assign(W * H, 1.0f);
		build_edges(k + 2);
	}
	build_regions();
	a_g.assign(W * H, 0);
	a_next.assign(W * H, -1);
	a_seen.assign(W * H, 0);
	for (Squad &sq : squads) {
		sq.path.clear();
		sq.path_i = 0;
		sq.path_tick = -1000;
		if (sq.order == ORDER_MOVE) {
			sq.order = ORDER_NONE;   // 前の地図での行き先は意味がないので取り消す
			sq.has_arrive_facing = false;
		}
	}
	for (Unit &u : units) {
		if (u.alive) {
			u.effects = effects_at(u.pos, u.fly);
		}
	}
}

void Battle::set_cells(const std::vector<int> &cells, const std::vector<int> &heights, const std::vector<uint8_t> &p_walk,
		const std::vector<int> &p_cost, const std::vector<uint32_t> &p_fx,
		const std::function<bool(int, const std::function<void(int)> &)> &dispatch) {
	if (cells.empty()) {
		return;
	}
	bool shared_changed = false;
	bool changed = (int)region.size() != W * H;
	for (size_t k = 0; k < cells.size(); k++) {
		int i = cells[k];
		if (i < 0 || i >= W * H) {
			continue;
		}
		shared_changed |= hts[i] != heights[k] || (walk[i] == 2) != (p_walk[k] == 2);
		hts[i] = heights[k];
		if (walk[i] != p_walk[k]) changed = true;
		walk[i] = p_walk[k];
		move_cost[i] = p_cost[k];
		terrain_fx[i] = p_fx[k];
	}
	refresh_region_edges(0, cells, changed);
	// 追加層も地面の高さと穴を参照する。飛行層の扱いは従来どおり。
	// 高さ変更の各層は同じ地形を読み、自分の接続と区域だけを更新する。
	const auto refresh = [&](int k) {
		// 追加層は通行可否と費用を独自に持つ。高さと穴が同じなら層固有の変更時に更新する。
		const MoveLayer &layer = extra[k];
		const size_t n = size_t(W) * H;
		// 飛び番号の未登録層や地図切り替え中の旧寸法の表は参照しない。
		if (layer.walk.size() != n || layer.cost.size() != n || layer.speed.size() != n) return;
		if (!shared_changed && size_t(k + 2) < edges_current.size() && edges_current[k + 2]
				&& layer.region.size() == n && layer.in_nb.size() == n * 8 && layer.in_cost.size() == n * 8) return;
		refresh_region_edges(k + 2, cells, (int)layer.region.size() != W * H);
	};
	const int count = int(extra.size());
	if (!(shared_changed && (cells.size() >= 32 || count >= 12) && count >= 3 && dispatch &&
			independent_layers(count) && dispatch(count, refresh))) {
		for (int k = 0; k < count; ++k) refresh(k);
	}
	if (has_under()) build_under();   // 橋の下の面（#49）の道も作り直す（下の面そのものは GDScript が送り直す）
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) {
			sq.path_tick = -1000;   // 次の刻みで道を引き直す
		}
	}
}

// 流れ（#817）：前線が通った所（道筋の長さの範囲）だけを見て、いちばん近い点までの距離で当たりを決める。
// 区間は道筋の順に調べ、同じ距離なら後の区間を使う（曲がり角の外側では、次の区間の向きへ流れる）。
// dir にはその区間の向きを入れる。
static bool flow_contains(const Hazard &hz, Vec2 p, int tick, int tick_rate, Vec2 *dir) {
	if (hz.path.size() < 2 || hz.width <= 0.0f) {
		return false;
	}
	constexpr float far_away = std::numeric_limits<float>::max();
	float lo = -far_away, hi = far_away;   // 当たっている道筋の長さの範囲（始点からのマス数）
	if (hz.front_speed > 0.0f) {
		hi = hz.front_speed * ((float)(tick - hz.t0) / (float)tick_rate);
		if (hz.tail > 0.0f) {
			lo = hi - hz.front_speed * hz.tail;
		}
	}
	const float reach = hz.width * 0.5f;
	float best = reach * reach;
	bool found = false;
	float s0 = 0.0f;
	for (size_t i = 0; i + 1 < hz.path.size() && s0 <= hi; i++) {
		const Vec2 a = hz.path[i], d = hz.path[i + 1] - a;
		const float len = d.length();
		if (len <= 1e-6f) {
			continue;
		}
		const float t_lo = std::max(0.0f, lo - s0), t_hi = std::min(len, hi - s0);
		s0 += len;
		if (t_lo > t_hi) {
			continue;
		}
		const Vec2 along = d / len;
		const Vec2 rel = p - a;
		const float t = std::clamp(rel.x * along.x + rel.y * along.y, t_lo, t_hi);
		const float dist = (p - (a + along * t)).length_sq();
		if (dist <= best) {
			best = dist;
			found = true;
			if (dir != nullptr) {
				*dir = along;
			}
		}
	}
	return found;
}

// 今の刻みで、当たり判定がユニットに当たっているか（時刻・飛んでいるか・形）。流れなら押す向きも返す。
bool Battle::hazard_hits(const Hazard &hz, const Unit &u, Vec2 *flow_dir) const {
	if (tick < hz.t0 || tick >= hz.t1 || !u.alive || (u.fly && !hz.hit_fly)) {
		return false;
	}
	if (hz.shape == HAZARD_FLOW) {
		return flow_contains(hz, u.pos, tick, rules.tick_rate, flow_dir);
	}
	if (hz.shape == 0) {
		if ((u.pos - Vec2(hz.cx, hz.cy)).length_sq() > hz.r * hz.r) return false;
		// 物の爆発（break_blast）は壁を越えない（#3117 の続き）。止める物も下を通れる橋も無い地図では見ない。
		if (hz.walls && shot_lines_matter()) {
			const Vec2 center(hz.cx, hz.cy);
			return blast_reaches(center, blast_layer(center, 0), u);
		}
		return true;
	}
	int x = (int)std::floor(u.pos.x), y = (int)std::floor(u.pos.y);
	return x >= hz.x0 && x <= hz.x1 && y >= hz.y0 && y <= hz.y1;
}

// 流されている間の歩きの倍率（#818）。重なっていれば一番弱い値を使う（並び順に左右されない）。
float Battle::swept_walk_scale(const Unit &u) const {
	float scale = 1.0f;
	for (const Hazard &hz : hazards) {
		if (hz.sweep == SWEEP_NONE || !hazard_hits(hz, u)) {
			continue;
		}
		if (hz.sweep == SWEEP_CARRY) {
			return 0.0f;
		}
		scale = std::min(scale, std::clamp(hz.walk_scale, 0.0f, 1.0f));
	}
	return scale;
}

// 時間つきの当たり判定。ユニットは番号の順、当たり判定は登録の順に処理する（同じ種なら同じ結果）
void Battle::apply_hazards() {
	for (const Hazard &hz : hazards) {
		if (tick < hz.t0 || tick >= hz.t1) {
			continue;
		}
		for (Unit &u : units) {
			Vec2 along;
			if (!hazard_hits(hz, u, &along)) {
				continue;
			}
			if (hz.shape == HAZARD_FLOW) {   // 流れ：その場所の道筋の向きに押す（#817）
				if (hz.strength != 0.0f) {
					try_move(u, u.pos + along * (hz.strength * dt));
				}
			} else if (hz.push.x != 0.0f || hz.push.y != 0.0f) {
				try_move(u, u.pos + hz.push * dt);
			}
			if (hz.dps > 0.0f) {
				float dmg = hz.dps * dt;
				u.hp -= dmg;
				if (tick % 6 == 0) {   // 光る演出用。毎刻みだと多すぎるので間引く
					Event e;
					e.type = EV_HAZARD;
					e.a = -1;
					e.b = u.id;
					e.value = dmg * 6.0f;
					events.push_back(e);
				}
				if (u.hp <= 0.0f) {
					kill(u);
				}
			}
		}
	}
}

void Battle::set_gate_cells(const std::vector<int> &cells, const std::vector<int> &teams) {
	std::vector<int> next_gates(W * H, -1);
	for (size_t k = 0; k < cells.size() && k < teams.size(); k++) {
		if (cells[k] >= 0 && cells[k] < W * H) next_gates[cells[k]] = teams[k];
	}
	bool changed = gate_team != next_gates || (int)region.size() != W * H || edges_current.empty() || !edges_current[0];
	for (int k = 0; !changed && k < (int)extra.size(); ++k)
		changed = (int)extra[k].region.size() != W * H || k+2 >= (int)edges_current.size() || !edges_current[k+2];
	gate_team.swap(next_gates);
	if (changed) build_regions();
	if (has_under()) build_under();   // 橋の下の面（#49）の区域も、門で分かれた区域に合わせて作り直す
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) sq.path_tick = -1000;
	}
}

} // namespace vx
