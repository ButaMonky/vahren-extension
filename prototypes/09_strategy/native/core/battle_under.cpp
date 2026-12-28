// 橋の上と下の足場（#49 の案 C：必要な所だけの疎な追加の面）。
// 下を通れる橋（物の定義の under）のマスにだけ、ふつうの面（橋の上）とは別に「下の面」（地面の高さ）を持たせる。
// ・マスごとの値は GDScript（scripts/object_under.gd）が物の定義から作り、set_under_grid で丸ごと渡す。
//   橋が壊れた・置き換わったときも、マスが変わるたびに作り直して渡す。
// ・下を通れる橋が地図に無ければ配列は空で、どの関数も今までと同じ計算の道を通る（照合値は変わらない）。
//
// 決まり
// ・ユニットの lv：0 = ふつうの面、1 = 下を通れる橋のマスで橋の上、2 = 橋の下（下の面）。
//   橋の上は今までと同じ「ふつうの面」（hts・walk・道の下ごしらえ in_nb）。下の面だけを別に持つ。
// ・橋の上の面と下の面は、同じマス・隣のマスどうしで直接つながない。橋の上へは橋の端（今までどおり高さの合う所）から、
//   下へは橋の外の地面から入る。だから下にいる兵は下のまま、上にいる兵は上のまま進む。
// ・1歩で両方の面に入れるとき（橋が低いなど）は、今の高さに近い面を選ぶ（同じなら橋の上）。
// ・押し合い・近接の攻撃は、片方が橋の上（lv 1）でもう片方が橋の下（lv 2）なら起きない。遠くからの攻撃は狙えるが、
//   橋の上と下の間の弾は橋の板が止める（battle_shot_block.cpp の頭。橋の下から岸へ・橋の下どうしは通る）。
//   建物（fixed）はいつも lv 0。
// ・押された・技で飛ばされた・置かれた兵が外から下を通れるマスに入ったときは、その刻みの頭（build_grid）で
//   前の高さに近い面に決める（同じなら橋の上）。
// ・橋が壊れて下の面が無くなったマスでは、次の刻みの頭で：橋の上にいた兵は下へ落ち、
//   下が歩けない（川など）なら倒れる。橋の下にいた兵はそのまま地面の兵になる。
//   下を通れない普通の橋は今までどおり（何もしない）。
// ・境目の線（borders）は、下の面の縦横の1歩だけに効かせる（斜めの1歩は脇のマスを道探しが調べる）。
// ・下の面には地形の効果（毒沼など）をかけない（橋の上と同じ扱い）。
// ・区域（歩いて行けるまとまり）：下の面にも区域の番号を付ける。下の面の出入り口でつながるふつうの区域は同じ番号にする
//   （build_under_regions。same_region が使う）。近接の兵・部隊は、行けない面にいる敵（届かない橋の上など）を狙わない。
// ・兵（Ex の動き方）：立つ面（橋の上か、それ以外か）が隊長と違う兵は、隊列の位置へまっすぐ歩くと橋の下・橋の横で
//   止まってしまうので、隊長の面までの道を自分で引いて歩く（follow_leader_face。30 刻みごとに引き直す）。
//   道を引き始めるのは、どちらかが橋の下にいるか、下の面の出入り口のマス（橋の横の地面）にいるときだけ。
//   橋の坂を隊長の後ろから上がる兵など、まっすぐ歩けば着く兵は今までどおり隊形の位置へ歩く。
//   引き始めた道は、面が隊長と同じになるまでたどる（橋の横から離れた所で道を捨てて戻らないように）。
// 道探し（battle_pathfind.cpp）：下の面を W×H の後ろに番号を足した「面」として、同じ A* でたどる。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

static const int UNDER_DIRS[8][2] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } };

void Battle::set_under_grid(const std::vector<int> &cells, const std::vector<int> &heights, int nm,
		const std::vector<uint8_t> &p_walk, const std::vector<int> &p_cost, const std::vector<float> &p_speed) {
	const bool had = !under_cells.empty();
	under_cells.clear();
	under_h.clear();
	under_walk.clear();
	under_cost.clear();
	under_speed.clear();
	under_nm = 0;
	const size_t n = cells.size();
	const size_t width = nm > 0 ? (size_t)nm : 0;
	const bool usable = n > 0 && width > 0 && heights.size() == n && p_walk.size() == n * width
			&& p_cost.size() == n * width && p_speed.size() == n * width;
	if (usable) {
		// マスの番号の順に並べ直す（送られた順に結果を左右させない）。同じマスが2度あれば先の物を使う。
		std::vector<int> order(n);
		for (size_t k = 0; k < n; k++) order[k] = (int)k;
		std::stable_sort(order.begin(), order.end(), [&cells](int a, int b) { return cells[a] < cells[b]; });
		under_nm = nm;
		for (int k : order) {
			const int c = cells[k];
			if (c < 0 || c >= W * H || (!under_cells.empty() && under_cells.back() == c)) continue;
			under_cells.push_back(c);
			under_h.push_back(heights[k]);
			for (size_t m = 0; m < width; m++) {
				const size_t at = (size_t)k * width + m;
				under_walk.push_back(p_walk[at] ? 1 : 0);
				under_cost.push_back(std::clamp(p_cost[at], 1, 100000));
				under_speed.push_back(std::isfinite(p_speed[at]) ? std::max(0.0f, p_speed[at]) : 1.0f);
			}
		}
	}
	if (under_cells.empty()) under_nm = 0;
	if (!had && under_cells.empty()) return;   // 前も今も無い：何も変えない（今までと同じ計算の道のまま）
	build_under();
	// 初めて下の面ができたマスにいる兵（置かれた兵）は、今までどおり橋の上に立たせる
	if (!had) {
		for (Unit &u : units) {
			if (u.alive && !u.fly && !u.fixed && u.lv == 0 && in_map(u.pos) && under_of[cidx(u.pos)] >= 0) u.lv = 1;
		}
	}
	// 前に下の面があった（橋が壊れたかもしれない）なら、次の刻みの頭で橋の上の兵の落ち方を決める
	if (had) under_fall_pending = true;
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) sq.path_tick = -1000;   // 道を引き直させる
	}
}

// 下の面の番号・道の下ごしらえを、元の値（under_cells など）と今の地図から作り直す。
void Battle::build_under() {
	const int WH = W * H;
	const int K = (int)under_cells.size();
	under_edges.clear();
	under_merges = false;   // build_under_regions が、下の面でつながった区域があれば立てる
	if (K == 0 || WH <= 0) {
		under_of.clear();
		under_near.clear();
		if ((int)a_g.size() != WH && WH > 0) {   // 道探しの入れ物を地図の大きさに戻す
			a_g.assign(WH, 0);
			a_next.assign(WH, -1);
			a_seen.assign(WH, 0);
		}
		return;
	}
	under_of.assign(WH, -1);
	for (int k = 0; k < K; k++) under_of[under_cells[k]] = k;
	under_near.assign(WH, 0);
	const int nmt = 2 + (int)extra.size();
	under_edges.resize(nmt);
	// 面 n が下を通れるマスなら下の面、そうでなければふつうの面（斜めの脇のマスに使う）
	const auto side_node = [this, WH](int c, bool low) { return low && under_of[c] >= 0 ? WH + under_of[c] : c; };
	for (int mt = 0; mt < nmt; mt++) {
		if (mt == 1) continue;   // 飛ぶユニットは下の面を使わない
		UnderEdges &E = under_edges[mt];
		E.in_nb.assign((size_t)K * 8, -1);
		E.in_cost.assign((size_t)K * 8, 0);
		for (int k = 0; k < K; k++) {
			const int c = under_cells[k], node = WH + k;
			const int cx = c % W, cy = c / W;
			for (int d = 0; d < 8; d++) {
				const int dx = UNDER_DIRS[d][0], dy = UNDER_DIRS[d][1];
				const bool diag = dx != 0 && dy != 0;
				// 入って来る：隣のマス f（下を通れるマスなら下の面）から下の面 k へ
				const int fx = cx - dx, fy = cy - dy;
				if (fx >= 0 && fy >= 0 && fx < W && fy < H) {
					const int f = fy * W + fx;
					const int from = side_node(f, true);
					if (node_step(from, node, mt) && (!diag || (node_step(from, side_node(fy * W + fx + dx, true), mt)
							&& node_step(from, side_node((fy + dy) * W + fx, true), mt)))) {
						E.in_nb[(size_t)k * 8 + d] = from;
						E.in_cost[(size_t)k * 8 + d] = node_edge_cost(from, node, mt, diag);
					}
				}
				// 出て行く：下の面 k から、下を通れない隣のマス n（ふつうの面）へ
				const int nx = cx + dx, ny = cy + dy;
				if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
				const int n = ny * W + nx;
				if (under_of[n] >= 0 || !node_step(node, n, mt)) continue;
				if (diag && (!node_step(node, side_node(cy * W + nx, true), mt) || !node_step(node, side_node(ny * W + cx, true), mt))) continue;
				E.exits.push_back({ n, node, node_edge_cost(node, n, mt, diag) });
				under_near[n] = 1;
			}
		}
		std::sort(E.exits.begin(), E.exits.end());
		build_under_regions(mt, E);
	}
	// 道探しの入れ物：ふつうのマスの後ろに下の面の分を足す
	a_g.assign(WH + K, 0);
	a_next.assign(WH + K, -1);
	a_seen.assign(WH + K, 0);
}

// 動き方 mt の区域を、下の面でつなぎ合わせる。ふつうの区域の番号 r（0〜）と下の面 k（区域の数＋k）を1つの表で束ね、
//   下の面へ入る道・下の面から出る道でつながるものを同じまとまりにする（番号の小さい方にそろえる＝送られた順に左右されない）。
void Battle::build_under_regions(int mt, UnderEdges &E) {
	const int WH = W * H, K = (int)under_cells.size();
	const MoveLayer *L = layer(mt);
	const std::vector<int> &R = L ? L->region : region;
	if ((int)R.size() != WH) {
		E.region_under.assign(K, -1);
		E.region_canon.clear();
		return;
	}
	int count = 0;
	for (int r : R) count = std::max(count, r + 1);
	std::vector<int> parent(count + K);
	for (int i = 0; i < count + K; i++) parent[i] = i;
	const auto find = [&parent](int i) {
		while (parent[i] != i) i = parent[i] = parent[parent[i]];
		return i;
	};
	const auto unite = [&](int a, int b) {
		if (a < 0 || b < 0) return;
		a = find(a);
		b = find(b);
		if (a != b) parent[std::max(a, b)] = std::min(a, b);
	};
	// 面 n の表の番号（ふつうの面は区域の番号、下の面は区域の数＋k。区域の無いマスは -1）
	const auto id_of = [&](int n) { return n >= WH ? count + (n - WH) : R[n]; };
	for (int k = 0; k < K; k++) {
		for (int d = 0; d < 8; d++) {
			const int from = E.in_nb[(size_t)k * 8 + d];
			if (from >= 0) unite(count + k, id_of(from));
		}
	}
	for (const auto &exit : E.exits) unite(id_of(exit[1]), id_of(exit[0]));
	E.region_under.assign(K, -1);
	for (int k = 0; k < K; k++) {
		if (under_walk_at(k, mt)) E.region_under[k] = find(count + k);
	}
	E.region_canon.resize(count);
	for (int r = 0; r < count; r++) {
		E.region_canon[r] = find(r);
		if (E.region_canon[r] != r) under_merges = true;
	}
}

// 動き方 mt で、ユニット u の立つ面の区域の番号（下の面でつながる区域は同じ番号）。分からないときは -1。
int Battle::face_region(int mt, const Unit &u) const {
	const int c = cidx(u.pos);
	const UnderEdges *E = mt != 1 && mt >= 0 && mt < (int)under_edges.size() ? &under_edges[mt] : nullptr;
	if (u.lv == 2 && under_of[c] >= 0) {
		return E && under_of[c] < (int)E->region_under.size() ? E->region_under[under_of[c]] : -1;
	}
	const int r = region_in(mt, c);
	if (r < 0 || !E || r >= (int)E->region_canon.size()) return r;
	return E->region_canon[r];
}

// move_in_formation_ex の、下を通れる橋のある地図の分：隊長と立つ面が違う兵は隊長の面へ、ほかは隊形の位置へ
//   面が隊長と違う兵・道をたどっている兵だけ move_to_leader_face へ。ほとんどの兵はそのまま隊形の位置へ
//   （どちらも呼び出しで終わる形にして、ほとんどの兵に余計な手間がかからないようにする）。
void Battle::move_in_formation_layered(Unit &u, Squad &sq) {
	if (sq.leader == u.id || (u.face_path.empty() && (u.lv == 1) == (units[sq.leader].lv == 1))) return move_in_formation(u, sq, 1.0f);
	return move_to_leader_face(u, sq);
}

// 隊長の面へ歩く（道が無い・着いたら隊形の位置へ）
void Battle::move_to_leader_face(Unit &u, Squad &sq) {
	if (follow_leader_face(u, sq)) return;
	move_in_formation(u, sq, 1.0f);
}

// same_region の、下を通れる橋のある地図の分（下の面の区域の番号で比べる。分からないときは真）
bool Battle::same_region_faces(const Unit &a, const Unit &b) const {
	if (!under_merges && a.lv != 2 && b.lv != 2) {   // 下の面でつながった区域が無く、どちらも橋の下でない：今までと同じ比べ方
		const int ra = region_in(a.mt, cidx(a.pos)), rb = region_in(a.mt, cidx(b.pos));
		return ra < 0 || rb < 0 || ra == rb;
	}
	const int ra = face_region(a.mt, a), rb = face_region(a.mt, b);
	return ra < 0 || rb < 0 || ra == rb;
}

// 兵（Ex の動き方）の立つ面が隊長と違う（片方だけが橋の上）とき、隊長の面までの道を歩く。歩いたら true。
//   道は 30 刻みごとに引き直す（道が無ければ次の 30 刻みまで引かない）。道が無い・着いたら false（今までどおり隊列へ）。
bool Battle::follow_leader_face(Unit &u, const Squad &sq) {
	const Unit &leader = units[sq.leader];
	if (u.fly || leader.fly || (u.lv == 1) == (leader.lv == 1)) {
		if (!u.face_path.empty()) {
			u.face_path.clear();
			u.face_path_i = 0;
		}
		return false;
	}
	// 道をたどっていない兵は、止まりやすい所（橋の下・橋の横の地面）にいるときだけ引き始める
	if (u.face_path.empty() && u.lv != 2 && leader.lv != 2 && !under_near[cidx(u.pos)] && !under_near[cidx(leader.pos)]) return false;
	const bool used_up = !u.face_path.empty() && u.face_path_i >= (int)u.face_path.size();
	if (used_up || tick - u.face_path_tick >= 30) {
		const int s = cidx(u.pos), g = cidx(leader.pos);
		u.face_path = find_path_mt(s % W, s / W, g % W, g / W, u.mt, u.team, u.lv == 2, leader.lv == 2 ? 1 : 0);
		u.face_path_i = 0;
		u.face_path_tick = tick;
	}
	while (u.face_path_i < (int)u.face_path.size() && u.pos.distance_to(u.face_path[u.face_path_i]) < 0.6f) u.face_path_i++;
	if (u.face_path_i >= (int)u.face_path.size()) return false;
	move_to(u, u.face_path[u.face_path_i], 1.25f);
	return true;
}

// 面 from から面 to へ1歩進めるか（下の面が関わるときだけ別に調べる。両方ふつうの面なら ok と同じ）。
// 面の番号：W×H 未満 = そのマスのふつうの面、W×H 以上 = 下の面（W×H を引いた番号）。
bool Battle::node_step(int from, int to, int mt) const {
	const int WH = W * H;
	if (from < WH && to < WH) return ok(from, to, mt);
	if (mt == 1) return false;
	const bool ua = from >= WH, ub = to >= WH;
	const int a = node_cell(from), b = node_cell(to);
	// 橋の上の面と下の面は直接つながない
	if (ua != ub && under_of[ua ? b : a] >= 0) return false;
	if (ub ? !under_walk_at(to - WH, mt) : (walk[b] == 2 || !walkable(b, mt))) return false;
	if (!ua && walk[a] == 2) return false;
	if (!borders.empty() && a != b) {
		const int dx = b % W - a % W, dy = b / W - a / W;
		if (!dx || !dy) {
			const int value = (borders[std::min(a, b)] >> (dy ? 2 : 0)) & 3;
			if (value) return value == 1;
		}
	}
	const MoveLayer *L = layer(mt);
	int up = L ? L->max_step : rules.max_step;
	if (mt >= 0 && mt < int(step_limit.size())) up = step_limit[mt];
	const int down = mt >= 0 && mt < int(drop_limit.size()) ? drop_limit[mt] : up;
	const int ha = ua ? under_h[from - WH] : hts[a];
	const int hb = ub ? under_h[to - WH] : hts[b];
	const int diff = hb - ha;
	return (up < 0 || diff <= up) && (down < 0 || -diff <= down);
}

// 面 from から面 to へ進む重さ（build_edges と同じ式。行き先の面の重さ、斜めは 1.4 倍、上りは重い）
int Battle::node_edge_cost(int from, int to, int mt, bool diag) const {
	const int WH = W * H;
	const int b = node_cell(to);
	const MoveLayer *L = layer(mt);
	const int base = to >= WH ? under_cost_at(to - WH, mt) : (L ? L->cost[b] : move_cost[b]);
	int c = base * (diag ? 14 : 10) / 10;
	const int ha = from >= WH ? under_h[from - WH] : hts[node_cell(from)];
	const int hb = to >= WH ? under_h[to - WH] : hts[b];
	if (hb - ha > 0) c += rules.uphill_cost * (hb - ha);
	return c;
}

// マス c からマス nc へ1歩進んだ後の lv（進めなければ -1）。下を通れる橋のある地図の、飛ばないユニットだけ。
int Battle::step_layer(const Unit &u, int c, int nc) const {
	const int kc = under_of[c], kn = under_of[nc];
	const bool below = u.lv == 2 && kc >= 0;
	if (nc == c) return below ? 2 : (kc >= 0 && !u.fixed ? 1 : 0);
	if (kc < 0 && kn < 0) return step_ok_plain(u, c, nc) ? 0 : -1;
	const int WH = W * H;
	const int from = below ? WH + kc : c;
	const bool top = !gate_blocks(u, nc) && node_step(from, nc, u.mt);
	const bool low = kn >= 0 && !u.fixed && node_step(from, WH + kn, u.mt);
	if (top && low) {
		const int hf = below ? under_h[kc] : hts[c];
		return std::abs(under_h[kn] - hf) < std::abs(hts[nc] - hf) ? 2 : 1;
	}
	if (top) return kn >= 0 && !u.fixed ? 1 : 0;
	return low ? 2 : -1;
}

// マス c からマス nc へ進むときの登る高さ（下を通れる橋のある地図用。立つ面の高さの差）
int Battle::rise_to(const Unit &u, int c, int nc) const {
	const int lv = step_layer(u, c, nc);
	const int to = lv == 2 ? under_h[under_of[nc]] : hts[nc];
	return to - floor_h(u, c);
}

// 刻みの頭（build_grid）で、ユニットのいるマスに合わせて lv を決める。prev_h は前の刻みの立つ高さ。
void Battle::settle_layer(Unit &u, int g, int prev_h) {
	const int k = under_of[g];
	if (k < 0 || u.fly || u.fixed) {
		u.lv = 0;
		return;
	}
	if (u.lv == 0) {
		// 外から（押された・技で動いた・置かれた）入った：前の高さに近い面にする（同じなら橋の上）
		u.lv = under_walk_at(k, u.mt) && std::abs(under_h[k] - prev_h) < std::abs(hts[g] - prev_h) ? 2 : 1;
	}
}

// 下の面が無くなったマスの兵の落ち方（橋が壊れた次の刻みの頭）。番号の順に決める。
void Battle::resolve_under_falls() {
	under_fall_pending = false;
	for (Unit &u : units) {
		if (!u.alive || u.lv == 0) continue;
		const int c = cidx(u.pos);
		if (has_under() && under_of[c] >= 0) continue;   // まだ下を通れる橋のマス
		const bool on_deck = u.lv == 1;
		u.lv = 0;
		u.h = hts[c];
		// 橋の上から落ちた先が歩けない（川など）なら倒れる
		if (on_deck && !u.fly && !u.fixed && (walk[c] == 2 || !walkable(c, u.mt))) {
			kill(u);
		}
	}
}

} // namespace vx
