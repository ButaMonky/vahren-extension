// 道探し（A*：行き先までの近道を探すやり方）。
// 行き先から逆向きに探す。部隊の作戦（battle_squad_ai.cpp の make_path）から呼ばれる。
// 道の探し方を変えたいときは find_path_mt を差し替える（引数：動き方の種類・出発・行き先、戻り値：マスの列）。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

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

void Battle::heap_push(int64_t v) {
	heap.push_back(v);
	std::push_heap(heap.begin(), heap.end(), std::greater<int64_t>());
}

int64_t Battle::heap_pop() {
	std::pop_heap(heap.begin(), heap.end(), std::greater<int64_t>());
	int64_t v = heap.back();
	heap.pop_back();
	return v;
}

std::vector<Vec2> Battle::find_path(int sx, int sy, int gx, int gy, bool fly) {
	return find_path_mt(sx, sy, gx, gy, fly ? 1 : 0);
}

// 動き方 mt で道を探す（A*。行き先から逆向き）
std::vector<Vec2> Battle::find_path_mt(int sx, int sy, int gx, int gy, int mt, int team) {
	std::vector<Vec2> out;
	if (sx < 0 || sy < 0 || sx >= W || sy >= H || gx < 0 || gy < 0 || gx >= W || gy >= H) {
		return out;
	}
	const MoveLayer *L = layer(mt);
	const std::vector<int> &nb = L ? L->in_nb : in_nb[mt == 1 ? 1 : 0];
	const std::vector<int> &cost = L ? L->in_cost : in_cost[mt == 1 ? 1 : 0];
	int si = sy * W + sx;
	int gi = nearest_open(gy * W + gx, L ? mt : (mt == 1 ? 1 : 0));
	if (gi<0) return out;
	a_stamp++;
	heap.clear();
	a_seen[gi] = a_stamp;
	a_g[gi] = 0;
	a_next[gi] = -1;
	heap_push(((int64_t)octile(gi, si) << 20) | gi);
	int expanded = 0;
	bool found = false;
	while (!heap.empty() && expanded < 20000) {
		int64_t key = heap_pop();
		int i = (int)(key & 0xFFFFF);
		if (i == si) {
			found = true;
			break;
		}
		expanded++;
		int gcur = a_g[i];
		for (int k = 0; k < 8; k++) {
			int from = nb[i * 8 + k];
			if (from < 0) {
				continue;
			}
			// 味方だけ通れる門：別の陣営は通れない（team = -1 は門を見ない）
			if (team >= 0 && mt != 1 && is_gate(i) && gate_team[i] != team) {
				continue;
			}
			int ng = gcur + cost[i * 8 + k];
			if (a_seen[from] != a_stamp || ng < a_g[from]) {
				a_seen[from] = a_stamp;
				a_g[from] = ng;
				a_next[from] = i;
				heap_push(((int64_t)(ng + octile(from, si)) << 20) | from);
			}
		}
	}
	if (!found) {
		return out;
	}
	for (int i = a_next[si]; i >= 0; i = a_next[i]) {
		out.emplace_back((float)(i % W) + 0.5f, (float)(i / W) + 0.5f);
	}
	return out;
}

} // namespace vx
