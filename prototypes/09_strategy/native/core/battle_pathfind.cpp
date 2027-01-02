// 道探し（A*：行き先までの近道を探すやり方）。
// 行き先から逆向きに探す。部隊の作戦（battle_squad_ai.cpp の make_path）から呼ばれる。
// 道の探し方を変えたいときは find_path_mt を差し替える（引数：動き方の種類・出発・行き先、戻り値：マスの列）。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"
#include <limits>

namespace vx {

int Battle::octile(int a, int b) const {
	int dx = std::abs(a % W - b % W);
	int dy = std::abs(a / W - b / W);
	return 10 * std::max(dx, dy) + 4 * std::min(dx, dy);
}

// 旧版の通行データは 0/1 のみ。2 は版2の空白で、飛行の着地点には使わない。
int Battle::nearest_land(int c, int mt) const {
	if (walk[c] != 2) return c;
	int best=-1;
	int64_t score=INT64_MAX;
	for (int i=0;i<W*H;++i) {
		if (walk[i]==2 || !walkable(i,mt)) continue;
		const int64_t dx=i%W-c%W, dy=i/W-c/W;
		const int64_t d=dx*dx+dy*dy;
		if (d<score) {score=d;best=i;}
	}
	return best;
}

Vec2 Battle::landing(Vec2 p,int mt) const {
	if (!in_map(p) || walk[cidx(p)]!=2) return p;
	const int i=nearest_land(cidx(p),mt);
	return i<0 ? p : Vec2(i%W+0.5f,i/W+0.5f);
}

int Battle::nearest_open(int c, int mt) const {
	if (walk[c]==2) return nearest_land(c,mt);
	if (walkable(c, mt)) {
		return c;
	}
	int cx = c % W, cy = c / W;
	for (int r = 1; r < 6; r++) {
		for (int dy = -r; dy <= r; dy++) {
			for (int dx = -r; dx <= r; dx++) {
				int x = cx + dx, y = cy + dy;
				if (x >= 0 && y >= 0 && x < W && y < H && walkable(y * W + x, mt)) {
					return y * W + x;
				}
			}
		}
	}
	return c;
}

std::vector<Vec2> Battle::find_path(int sx, int sy, int gx, int gy, bool fly) {
	return find_path_mt(sx, sy, gx, gy, fly ? 1 : 0);
}

// 動き方 mt で道を探す（A*。行き先から逆向き）
// 下を通れる橋（#49）のある地図では、橋の下の面を W×H の後ろの番号の「面」として一緒にたどる
// （ふつうのマスは今までと同じ下ごしらえ in_nb を使う。下の面とその出入り口だけが battle_under.cpp の表）。
std::vector<Vec2> Battle::find_path_mt(int sx, int sy, int gx, int gy, int mt, int team, bool start_under, int goal_under) {
	return search_path(sx, sy, gx, gy, mt, team, start_under, goal_under, {a_g, a_next, a_seen, a_stamp, heap});
}

std::vector<Vec2> Battle::search_path(int sx, int sy, int gx, int gy, int mt, int team, bool start_under, int goal_under, PathWork work) const {
	auto &dist = work.g;
	auto &successor = work.next;
	auto &seen = work.seen;
	auto &stamp = work.stamp;
	auto &queue = work.queue;
	// 優先度とマス番号を合わせたキーをそのまま比較し、4分ヒープで段数を減らす。
	const auto heap_push = [&](int64_t v) {
		size_t i = queue.size();
		queue.push_back(v);
		while (i) {
			const size_t parent = (i-1)/4;
			if (queue[parent] <= v) break;
			queue[i] = queue[parent];
			i = parent;
		}
		queue[i] = v;
	};
	const auto heap_pop = [&]() {
		const int64_t top = queue.front(), last = queue.back();
		queue.pop_back();
		const size_t n = queue.size();
		if (!n) return top;
		size_t i = 0;
		for (size_t child = 1; child < n; child = i*4+1) {
			size_t best = child;
			if (child+3 < n) {
				const size_t a = queue[child] < queue[child+1] ? child : child+1;
				const size_t b = queue[child+2] < queue[child+3] ? child+2 : child+3;
				best = queue[a] < queue[b] ? a : b;
			} else {
				for (size_t k = child+1; k < n; ++k) if (queue[k] < queue[best]) best = k;
			}
			if (last <= queue[best]) break;
			queue[i] = queue[best];
			i = best;
		}
		queue[i] = last;
		return top;
	};
	std::vector<Vec2> out;
	if (sx < 0 || sy < 0 || sx >= W || sy >= H || gx < 0 || gy < 0 || gx >= W || gy >= H) {
		return out;
	}
	const MoveLayer *L = layer(mt);
	const std::vector<int> &nb = L ? L->in_nb : in_nb[mt == 1 ? 1 : 0];
	const std::vector<int> &cost = L ? L->in_cost : in_cost[mt == 1 ? 1 : 0];
	const int WH = W * H;
	// set_map 直後など、移動表がまだ完成していないときは参照しない。
	const size_t edge_layer = L ? size_t(mt) : size_t(mt == 1);
	if (edge_layer >= edges_current.size() || !edges_current[edge_layer] ||
			nb.size() != size_t(WH) * 8 || cost.size() != nb.size()) return out;
	// 下の面を調べるか（地図に下を通れる橋があり、飛ばない動き方のとき）
	const UnderEdges *under = has_under() && mt >= 0 && mt != 1 && mt < (int)under_edges.size() ? &under_edges[mt] : nullptr;
	const size_t nodes = size_t(WH) + (under ? under_cells.size() : 0);
	if (seen.size() < nodes || dist.size() < nodes || successor.size() < nodes) return out;
	if (under && (under_of.size() != size_t(WH) || under_near.size() != size_t(WH) ||
			under->in_nb.size() != under_cells.size() * 8 || under->in_cost.size() != under->in_nb.size())) return out;
	int si = sy * W + sx;
	if (under && start_under && under_of[si] >= 0) si = WH + under_of[si];
	const int sc = node_cell(si);
	int gi = nearest_open(gy * W + gx, L ? mt : (mt == 1 ? 1 : 0));
	if (gi<0) return out;
	const int up = mt >= 0 && mt < int(step_limit.size()) ? step_limit[mt] : (L ? L->max_step : rules.max_step);
	const int down = mt >= 0 && mt < int(drop_limit.size()) ? drop_limit[mt] : up;
	// 区域は門を壁扱いする。片道の崖・橋下・通れる門では実際の辺をたどって判定。
	if (!under && mt != 1 && up == down) {
		const int start_region = region_in(mt, si), end_region = region_in(mt, gi);
		if (start_region >= 0 && end_region >= 0 && start_region != end_region &&
				std::none_of(gate_team.begin(), gate_team.end(), [team](int owner) {
					return owner >= 0 && (team < 0 || owner == team);
				})) return out;
	}
	if (stamp == std::numeric_limits<int>::max()) {
		std::fill(seen.begin(), seen.end(), 0);
		stamp = 0;
	}
	++stamp;
	queue.clear();
	// 行き先の面（下を通れるマスなら、橋の上・下のどちらか、または両方）を入れる
	const auto seed = [&](int node) {
		seen[node] = stamp;
		dist[node] = 0;
		successor[node] = -1;
		heap_push(((int64_t)octile(node_cell(node), sc) << 32) | node);
	};
	const int gk = under ? under_of[gy * W + gx] : -1;
	const bool low_goal = gk >= 0 && goal_under != 0 && under_walk_at(gk, mt);
	if (!low_goal || goal_under != 1) seed(gi);
	if (low_goal) seed(WH + gk);

	bool found = false;
	// from から i へ進む道を、今の i の道に足して覚える
	const auto priority = [&](int node, int g) {
		return std::min<int64_t>(int64_t(g) + octile(node_cell(node), sc), std::numeric_limits<int>::max());
	};
	const auto relax = [&](int i, int from, int step_cost) {
		const int64_t ng = int64_t(dist[i]) + step_cost;
		// 負の閉路や費用の桁あふれで既知の道を壊さない。
		if (step_cost < 0 || ng > std::numeric_limits<int>::max()) return;
		if (seen[from] != stamp || ng < dist[from]) {
			seen[from] = stamp;
			dist[from] = int(ng);
			successor[from] = i;
			heap_push((priority(from, int(ng)) << 32) | from);
		}
	};
	// 改良前の候補は展開せず、遠い迂回路も候補が尽きるまで調べる。
	while (!queue.empty()) {
		int64_t key = heap_pop();
		const int i = int(uint32_t(key));
		if ((key >> 32) != priority(i, dist[i])) continue;
		if (i == si) {
			found = true;
			break;
		}
		if (i >= WH) {
			// 橋の下の面：入って来られる面（下の面・橋の外のマス）から
			const int k = i - WH;
			for (int d = 0; d < 8; d++) {
				const int from = under->in_nb[(size_t)k * 8 + d];
				if (from >= 0) relax(i, from, under->in_cost[(size_t)k * 8 + d]);
			}
			continue;
		}
		for (int k = 0; k < 8; k++) {
			int from = nb[i * 8 + k];
			if (from < 0) {
				continue;
			}
			// 味方だけ通れる門：別の陣営は通れない（team = -1 は門を見ない）
			if (team >= 0 && mt != 1 && is_gate(i) && gate_team[i] != team) {
				continue;
			}
			relax(i, from, cost[i * 8 + k]);
		}
		if (under && under_near[i] && !(team >= 0 && is_gate(i) && gate_team[i] != team)) {
			// 橋の下の面から出て来られるマス
			auto it = std::lower_bound(under->exits.begin(), under->exits.end(), std::array<int, 3>{ i, -1, -1 });
			for (; it != under->exits.end() && (*it)[0] == i; ++it) relax(i, (*it)[1], (*it)[2]);
		}
	}
	if (!found) {
		return out;
	}
	for (int i = successor[si]; i >= 0; i = successor[i]) {
		const int c = node_cell(i);
		out.emplace_back((float)(c % W) + 0.5f, (float)(c / W) + 0.5f);
	}
	return out;
}

} // namespace vx
