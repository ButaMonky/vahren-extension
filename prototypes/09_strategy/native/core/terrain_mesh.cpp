#include "terrain_mesh.h"

#include <algorithm>
#include <cmath>
#include <mutex>
#include <unordered_map>

namespace vx {

IRect IRect::clip(int p_w, int p_h) const {
	int x0 = std::max(x, 0), y0 = std::max(y, 0);
	int x1 = std::min(ex(), p_w), y1 = std::min(ey(), p_h);
	return IRect{ x0, y0, std::max(0, x1 - x0), std::max(0, y1 - y0) };
}

// ---------- 描く命令を集める ----------
struct TerrainMesh::Emitter {
	std::vector<DrawBatch> &out;
	// 直近の束についてのみ全頂点を囲む矩形を保持する。
	// 間のどの束にも接触しない四角だけを前の同じ素材へ移す。
	struct Bounds { float left, top, right, bottom; bool level; float height; };
	static constexpr size_t limit = 16;
	Bounds recent[limit];
	const size_t first;
	const bool depth;
	const bool raster;
	int grid = 0;
	// 各区画に最後に描く束の番号を記録する。番号は1から始まり、0は未使用。
	struct Cell {
		size_t last = 0, other = 0;
		float height = 0;
		bool flat = false;
	};
	std::vector<Cell> cells;
	std::unordered_map<int, size_t> previous;
	DrawBatch &spatial(int tex, const Bounds &r) {
		const int stride = grid;
		constexpr int step = 32;
		// 広い窓だけで使用。区画を循環させると遠い位置も同じ区画に入るが、
		// 制約が増すだけで、触れる図形が別々の区画になることはない。
		if (cells.empty()) cells.resize(stride * stride);
		// 投影範囲外の座標でも整数変換を安全にする。異常時は以後の束を分離。
		if (!(r.left >= -16777216 && r.top >= -16777216 && r.right <= 16777216 && r.bottom <= 16777216)) {
			previous.clear();
			out.emplace_back();
			out.back().tex = tex;
			return out.back();
		}
		const int x0 = int(std::floor((r.left - 1) / step));
		const int y0 = int(std::floor((r.top - 1) / step));
		const int x1 = std::min(x0 + stride - 1, int(std::floor(r.right / step)));
		const int y1 = std::min(y0 + stride - 1, int(std::floor(r.bottom / step)));
		// 同じ高さの水平面は格子の辺だけを共有する。該当する場合だけ、
		// その高さ以外で最後の束を参照する。ほかは1pxの余白込みで順序を保つ。
		size_t barrier = 0;
		for (int y = y0; y <= y1; ++y) {
			Cell *row = cells.data() + (y & (stride - 1)) * stride;
			for (int x = x0; x <= x1; ++x) {
				Cell &c = row[x & (stride - 1)];
				const bool same = r.level && c.flat && c.height == r.height;
				barrier = std::max(barrier, same ? c.other : c.last);
			}
		}
		// 同じ束の中では追加順を維持するので、制約と等しい番号も使用できる。
		size_t &index = previous[tex];
		// 隣接するだけでも区画を共有することがある。直近の束は実際の矩形で再検査。
		if (index && index < barrier && out.size() - index < limit) {
			bool clear = true;
			for (size_t j = out.size(); j > index;) {
				const Bounds &b = recent[(--j) % limit];
				if (r.level && b.level && b.height == r.height) continue;
				if (r.left > b.right + 1 || r.right + 1 < b.left || r.top > b.bottom + 1 || r.bottom + 1 < b.top) continue;
				clear = false;
				break;
			}
			if (clear) barrier = index;
		}
		if (!index || index < barrier) {
			recent[out.size() % limit] = r;
			out.emplace_back();
			out.back().tex = tex;
			index = out.size();
		} else if (out.size() - index < limit) {
			Bounds &b = recent[(index - 1) % limit];
			b.level = b.level && r.level && b.height == r.height;
			b.left = std::min(b.left, r.left);
			b.top = std::min(b.top, r.top);
			b.right = std::max(b.right, r.right);
			b.bottom = std::max(b.bottom, r.bottom);
		}
		for (int y = y0; y <= y1; ++y) {
			Cell *row = cells.data() + (y & (stride - 1)) * stride;
			for (int x = x0; x <= x1; ++x) {
				Cell &c = row[x & (stride - 1)];
				if (!r.level || !c.flat || c.height != r.height) {
					if (index < c.last) {
						c.other = std::max(c.other, index);
						continue;
					}
					c.other = c.last;
					c.flat = r.level;
					c.height = r.height;
				}
				c.last = std::max(c.last, index);
			}
		}
		return out[index - 1];
	}

	explicit Emitter(std::vector<DrawBatch> &o, bool p_depth = false, bool p_raster = false) :
			out(o), first(o.size()), depth(p_depth), raster(p_raster) {}
	DrawBatch &batch(int tex, const float *p, bool level, float height) {
		// 深度面の素材は共通なので、従来の順番のまま連結する。
		if (depth) {
			if (out.empty() || out.back().tex != tex) {
				out.emplace_back();
				out.back().tex = tex;
			}
			return out.back();
		}
		Bounds r{p[0], p[1], p[0], p[1], level, height};
		for (int k = 2; k < 8; k += 2) {
			r.left = std::min(r.left, p[k]);
			r.top = std::min(r.top, p[k + 1]);
			r.right = std::max(r.right, p[k]);
			r.bottom = std::max(r.bottom, p[k + 1]);
		}
		if (grid) return spatial(tex, r);
		const size_t start = out.size() - std::min(limit, out.size() - first);
		for (size_t i = out.size(); i > start;) {
			--i;
			Bounds &b = recent[i % limit];
			if (out[i].tex == tex) {
				b.level = b.level && level && b.height == height;
				b.left = std::min(b.left, r.left);
				b.top = std::min(b.top, r.top);
				b.right = std::max(b.right, r.right);
				b.bottom = std::max(b.bottom, r.bottom);
				return out[i];
			}
			// 同じ高さの水平な地面は格子の共有辺と頂点だけで接する。
			// 側面や水際が混ざった時点で通常の矩形検査に戻す。
			if (raster && level && b.level && b.height == height) continue;
			if (!(r.left > b.right + 1 || r.right + 1 < b.left ||
				  r.top > b.bottom + 1 || r.bottom + 1 < b.top)) break;
		}
		recent[out.size() % limit] = r;
		out.emplace_back();
		out.back().tex = tex;
		return out.back();
	}
	// 4頂点を順に格納。送信時に 0-1-2 と 0-2-3 を参照して元の対角線を保つ。
	void quad(int tex, const float *p, const float *uv, const Rgba *c, bool level = false, float height = 0) {
		DrawBatch &b = batch(tex, p, level, height);
		b.pos.insert(b.pos.end(), p, p + 8);
		b.uv.insert(b.uv.end(), uv, uv + 8);
		for (int i = 0; i < 4; ++i) {
			b.col.push_back(c[i].r);
			b.col.push_back(c[i].g);
			b.col.push_back(c[i].b);
			b.col.push_back(c[i].a);
		}
	}
};

// ---------- 準備 ----------
void TerrainMesh::setup(int w, int h, int p_tw, int p_th, float p_px, int p_climb, int p_ring,
		const std::vector<int> &heights, const std::vector<int> &layers, const std::vector<uint8_t> &p_edge,
		const std::vector<uint8_t> &p_liquid, const std::vector<std::vector<uint8_t>> &p_tiles) {
	W = w;
	H = h;
	tw = p_tw;
	th = p_th;
	hw = tw / 2;
	hh = th / 2;
	px = p_px;
	climb = p_climb;
	ring = p_ring;
	hts = heights;
	lay = layers;
	shore_art.clear();
	edg = p_edge;
	liq = p_liquid;
	tiles = p_tiles;
	L = (int)liq.size();
	make_masks();
	layer_bank.assign(L, Rgba());
	for (int l = 0; l < L; l++) {
		const std::vector<uint8_t> &t = tiles[l * 16 + 15];
		int o = ((th / 2) * tw + tw / 2) * 4;
		layer_bank[l] = Rgba(t[o] / 255.0f, t[o + 1] / 255.0f, t[o + 2] / 255.0f, t[o + 3] / 255.0f);
	}
	int n = W * H;
	side_texture.assign(n, 0);
	lip_texture.assign(n, 0);
	ch.assign(n * 4, 0.0f);
	bright.assign(n, 1.0f);
	vcol.assign(n * 4, 1.0f);
	shores.assign(n, Shore());
	chunks_x = (W + CHUNK - 1) / CHUNK;
	chunks_y = (H + CHUNK - 1) / CHUNK;
	int nc = chunks_x * chunks_y;
	size_t bytes = (size_t)chunk_w() * chunk_h() * 4;
	// 上面を別合成する描画では旧模様を読まない。初回要求まで区画の画素を確保しない。
	atlas.assign(nc, {});
	shore_img.assign(nc, std::vector<uint8_t>(bytes, 0));
	smask.assign(nc, std::vector<uint8_t>(bytes, 0));
	dirty.assign(nc, 1);
	TEX_ATLAS = 1;
	TEX_SHORE = TEX_ATLAS + nc;
	TEX_SMASK = TEX_SHORE + nc;
	TEX_LIQUID = TEX_SMASK + nc;
	TEX_CLIFF = TEX_LIQUID + L;
	IRect all{ 0, 0, W, H };
	compute_corners(all);
	find_shores(all);
	build_shore_atlas(all);
}

void TerrainMesh::set_face(int cell, int side, int lip) {
	if (cell < 0 || cell >= W * H) return;
	side_texture[cell] = side;
	lip_texture[cell] = lip;
}

// 岸の形と水陸判定を保持し、指定マスの表示素材だけを変える。
void TerrainMesh::set_shore_art(const int32_t *cells, const int32_t *layers, int count, bool redraw) {
	int left = W, top = H, right = -1, bottom = -1;
	for (int k = 0; k < count; ++k) {
		const int i = cells[k];
		if (i < 0 || i >= W * H) continue;
		const int layer = layers[k] >= 0 && layers[k] < L ? layers[k] : -1;
		if (shore_art.empty()) {
			if (layer < 0) continue;
			shore_art.assign(W * H, -1);
		}
		if (shore_art[i] == layer) continue;
		shore_art[i] = layer;
		if (!redraw) continue;
		left = std::min(left,i % W);
		right = std::max(right,i % W);
		top = std::min(top,i / W);
		bottom = std::max(bottom,i / W);
	}
	if (right >= left) build_shore_atlas(IRect{left,top,right-left+1,bottom-top+1}.grow(1).clip(W,H));
}

IRect TerrainMesh::update_cells(const std::vector<int> &cells, const std::vector<int> &heights, const std::vector<int> &layers,
		const std::vector<uint8_t> &p_edge) {
	if (cells.empty()) {
		return IRect();
	}
	int x0 = W, y0 = H, x1 = -1, y1 = -1;
	for (size_t k = 0; k < cells.size(); k++) {
		int i = cells[k];
		if (i < 0 || i >= W * H) {
			continue;
		}
		hts[i] = heights[k];
		lay[i] = layers[k];
		edg[i] = p_edge[k];
		int x = i % W, y = i / W;
		x0 = std::min(x0, x);
		y0 = std::min(y0, y);
		x1 = std::max(x1, x);
		y1 = std::max(y1, y);
	}
	if (x1 < 0) {
		return IRect();
	}
	IRect b{ x0, y0, x1 - x0 + 1, y1 - y0 + 1 };
	IRect r2 = b.grow(2).clip(W, H);
	compute_corners(b);
	find_shores(b.grow(1).clip(W, H));
	build_atlas(r2);
	build_shore_atlas(r2);
	mark_dirty(r2);
	return r2;
}

void TerrainMesh::mark_dirty(const IRect &r) {
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			dirty[chunk_of(x, y)] = 1;
		}
	}
}

std::vector<int> TerrainMesh::take_dirty_chunks() {
	std::vector<int> out;
	for (size_t k = 0; k < dirty.size(); k++) {
		if (dirty[k]) {
			out.push_back((int)k);
			dirty[k] = 0;
		}
	}
	return out;
}

const std::vector<uint8_t> &TerrainMesh::chunk_pixels(int kind, int k) const {
	if (kind != 0) return kind == 1 ? shore_img[k] : smask[k];
	// const 読み出し同士が同じ区画を初期化する場合も一度だけ生成する。
	static std::mutex first_read;
	std::lock_guard<std::mutex> lock(first_read);
	if (atlas[k].empty()) {
		atlas[k].resize(size_t(chunk_w()) * chunk_h() * 4);
		const IRect area{ (k % chunks_x) * CHUNK, (k / chunks_x) * CHUNK, CHUNK, CHUNK };
		build_atlas(area.clip(W, H));
	}
	return atlas[k];
}

// ---------- つながり ----------
// 隣り合う2マスの地面をつなげるか（つなぐ＝なめらかな斜面、つながない＝段差・崖）
bool TerrainMesh::linked(int ax, int ay, int bx, int by) const {
	if ((edg[id(ax, ay)] | edg[id(bx, by)]) & 2) return false;
	int ia=id(ax,ay), ib=id(bx,by);
	if (ia!=ib) {
		int forced=(edg[std::min(ia,ib)] >> (ay==by ? 2 : 4)) & 3;
		if (forced) return forced==1;
	}
	int ha = h_at(ax, ay), hb = h_at(bx, by);
	if (ha == hb) {
		return true;
	}
	if ((edg[id(ax, ay)] | edg[id(bx, by)]) & 1) {
		return false;
	}
	if (water(ax, ay) && water(bx, by)) {
		return false;
	}
	return std::abs(ha - hb) <= climb;
}

bool TerrainMesh::step_pair(int ax, int ay, int bx, int by) const {
	bool wa = water(ax, ay), wb = water(bx, by);
	if (wa == wb) {
		return false;
	}
	int lx = wa ? bx : ax, ly = wa ? by : ay;
	int qx = wa ? ax : bx, qy = wa ? ay : by;
	int d = h_at(lx, ly) - h_at(qx, qy);
	return d > 0 && d <= SHORE_MAX && !linked(ax, ay, bx, by);
}

// ---------- 角の高さ・明るさ ----------
static const int AROUND[4][2] = { { -1, -1 }, { 0, -1 }, { -1, 0 }, { 0, 0 } };
static const int WHICH[4] = { 2, 3, 1, 0 };
static const int LINKS[4][2] = { { 0, 1 }, { 0, 2 }, { 1, 3 }, { 2, 3 } };
static const int VERTS[4][2] = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } };

static int root_of(int *g, int i) {
	while (g[i] != i) {
		i = g[i];
	}
	return i;
}

void TerrainMesh::compute_corners(const IRect &rc) {
	for (int vy = rc.y; vy <= rc.ey(); vy++) {
		for (int vx = rc.x; vx <= rc.ex(); vx++) {
			int cx[4], cy[4];
			bool ok[4];
			float hs[4];
			for (int k = 0; k < 4; k++) {
				cx[k] = vx + AROUND[k][0];
				cy[k] = vy + AROUND[k][1];
				ok[k] = inb(cx[k], cy[k]);
				hs[k] = ok[k] ? (float)h_at(cx[k], cy[k]) : 0.0f;
			}
			int g[4] = { 0, 1, 2, 3 };
			for (const auto &l : LINKS) {
				int a = l[0], b = l[1];
				if (ok[a] && ok[b] && linked(cx[a], cy[a], cx[b], cy[b])) {
					int ra = root_of(g, a), rb = root_of(g, b);
					g[ra] = rb;
				}
			}
			// 組ごとの高さ（平均。水につながる組は水面の高さ）
			float group_h[4] = { 0, 0, 0, 0 };
			bool has_g[4] = { false, false, false, false };
			for (int k = 0; k < 4; k++) {
				if (!ok[k]) {
					continue;
				}
				int r = root_of(g, k);
				if (has_g[r]) {
					continue;
				}
				float sum = 0;
				int cnt = 0;
				float wl = INFINITY;
				for (int j = 0; j < 4; j++) {
					if (ok[j] && root_of(g, j) == r) {
						sum += hs[j];
						cnt++;
						if (water(cx[j], cy[j])) {
							wl = std::min(wl, hs[j]);
						}
					}
				}
				group_h[r] = wl < INFINITY ? wl : sum / cnt;
				has_g[r] = true;
			}
			for (int k = 0; k < 4; k++) {
				if (!ok[k]) {
					continue;
				}
				float hv = group_h[root_of(g, k)];
				if (water(cx[k], cy[k])) {
					hv = hs[k];
				} else {
					// 段差の出っ張った角：残り3マスが1つの低い組なら、角をその高さまで斜めに落とす
					bool chamfer = true;
					for (int j = 0; j < 4 && chamfer; j++) {
						if (!ok[j] || water(cx[j], cy[j])) {
							chamfer = false;
						}
					}
					int o = k == 0 ? 3 : 0;
					if (chamfer) {
						int r = root_of(g, o);
						for (int j = 0; j < 4; j++) {
							if (j != k && (root_of(g, j) != r || hs[j] >= hs[k])) {
								chamfer = false;
								break;
							}
						}
						if (chamfer && root_of(g, k) == r) {
							chamfer = false;
						}
						static const int ADJ[4][2] = { { 1, 2 }, { 0, 3 }, { 0, 3 }, { 1, 2 } };
						if (chamfer) {
							for (int j : ADJ[k]) {
								if (std::fabs(hs[k] - hs[j]) > climb) {
									chamfer = false;
								}
							}
						}
					}
					if (chamfer) {
						hv = group_h[root_of(g, o)];
					}
				}
				ch[id(cx[k], cy[k]) * 4 + WHICH[k]] = hv;
			}
		}
	}
	// 明るさ（光は画面の左上＝地図の -x 側から）
	IRect r1 = rc.grow(1).clip(W, H);
	for (int y = r1.y; y < r1.ey(); y++) {
		for (int x = r1.x; x < r1.ex(); x++) {
			const float *hs = &ch[id(x, y) * 4];
			float dhdx = ((hs[1] - hs[0]) + (hs[2] - hs[3])) * 0.5f;
			float dhdy = ((hs[3] - hs[0]) + (hs[2] - hs[1])) * 0.5f;
			float avg = (hs[0] + hs[1] + hs[2] + hs[3]) * 0.25f;
			float b = 1.0f + 0.045f * dhdx + 0.015f * dhdy + 0.003f * avg;
			bright[id(x, y)] = std::clamp(b, 0.6f, 1.4f);
		}
	}
	// 角ごとの明るさ：同じ高さを共有するマスの明るさの平均
	IRect r2 = rc.grow(2).clip(W, H);
	for (int y = r2.y; y < r2.ey(); y++) {
		for (int x = r2.x; x < r2.ex(); x++) {
			const float *hs = &ch[id(x, y) * 4];
			for (int k = 0; k < 4; k++) {
				int vx = x + VERTS[k][0], vy = y + VERTS[k][1];
				float sum = 0;
				int cnt = 0;
				for (int a = 0; a < 4; a++) {
					int nx = vx + AROUND[a][0], ny = vy + AROUND[a][1];
					if (!inb(nx, ny)) {
						continue;
					}
					float nh = ch[id(nx, ny) * 4 + WHICH[a]];
					if (std::fabs(nh - hs[k]) < 0.01f) {
						sum += bright[id(nx, ny)];
						cnt++;
					}
				}
				vcol[id(x, y) * 4 + k] = sum / std::max(cnt, 1);
			}
		}
	}
}

void TerrainMesh::corners(int x, int y, float out[4]) const {
	if (!inb(x, y)) {
		out[0] = out[1] = out[2] = out[3] = BASE_H;
		return;
	}
	for (int k = 0; k < 4; k++) {
		out[k] = ch[id(x, y) * 4 + k];
	}
}

float TerrainMesh::ground_at(float cx, float cy) const {
	int x = (int)std::floor(cx), y = (int)std::floor(cy);
	if (!inb(x, y)) {
		return 0.0f;
	}
	const float *hs = &ch[id(x, y) * 4];
	float u = cx - x, v = cy - y;
	if (u >= v) {
		return hs[0] + (hs[1] - hs[0]) * u + (hs[2] - hs[1]) * v;
	}
	return hs[0] + (hs[2] - hs[3]) * u + (hs[3] - hs[0]) * v;
}

// ---------- 模様（アトラス） ----------
void TerrainMesh::make_masks() {
	static const char *QS = "TRBL";
	for (int q = 0; q < 4; q++) {
		masks[q].assign(tw * th, 0);
		for (int py = 0; py < th; py++) {
			for (int pxi = 0; pxi < tw; pxi++) {
				float sx = (pxi + 0.5f - tw / 2.0f) / (tw / 2.0f);
				float sy = (py + 0.5f - th / 2.0f) / (th / 2.0f);
				float a = (sx + sy) / 2.0f;
				float b = (sy - sx) / 2.0f;
				if (std::fabs(a) > 0.52f || std::fabs(b) > 0.52f) {
					continue;
				}
				bool mine = false;
				switch (QS[q]) {
					case 'B': mine = a >= 0 && b >= 0; break;
					case 'L': mine = a < 0 && b >= 0; break;
					case 'R': mine = a >= 0 && b < 0; break;
					case 'T': mine = a < 0 && b < 0; break;
				}
				masks[q][py * tw + pxi] = mine ? 1 : 0;
			}
		}
	}
}

// Godot の Image.blend_rect_mask と同じ重ね方（Color.blend → 8bit に切り捨て）
void TerrainMesh::blend_quarter(std::vector<uint8_t> &img, const std::vector<uint8_t> &tile, int q, int ax, int ay,
		const std::vector<uint8_t> *paint) const {
	int iw = chunk_w(), ih = chunk_h();
	for (int sy = 0; sy < th; sy++) {
		int dy = ay + sy;
		if (dy < 0 || dy >= ih) {
			continue;
		}
		for (int sx = 0; sx < tw; sx++) {
			int dx = ax + sx;
			if (dx < 0 || dx >= iw || !masks[q][sy * tw + sx]) {
				continue;
			}
			const uint8_t *s = &tile[(sy * tw + sx) * 4];
			if (s[3] == 0) {
				continue;
			}
			uint8_t *d = &img[(dy * iw + dx) * 4];
			float sa = s[3] / 255.0f, da = d[3] / 255.0f;
			// 透明度は元の16枚の岸の形、色はそのマスに選ばれた絵から取る。
			if (paint && (*paint)[(sy * tw + sx) * 4 + 3]) s = &(*paint)[(sy * tw + sx) * 4];
			float inv = 1.0f - sa;
			float ra = da * inv + sa;
			if (ra == 0.0f) {
				d[0] = d[1] = d[2] = d[3] = 0;
				continue;
			}
			for (int c = 0; c < 3; c++) {
				float v = ((d[c] / 255.0f) * da * inv + (s[c] / 255.0f) * sa) / ra;
				d[c] = (uint8_t)std::clamp(v * 255.0f, 0.0f, 255.0f);
			}
			d[3] = (uint8_t)std::clamp(ra * 255.0f, 0.0f, 255.0f);
		}
	}
}

// 角 v のまわりの模様を混ぜるとき、隣のマス n の地形を使うか（その角で地面の高さが同じときだけ）
int TerrainMesh::eff_layer(int cx, int cy, int nx, int ny, int vx, int vy, float mine) const {
	if (!inb(nx, ny)) {
		return lay[id(cx, cy)];
	}
	int dx = vx - nx, dy = vy - ny;
	int k = (dx == 1 && dy == 1) ? 0 : (dx == 0 && dy == 1) ? 1 : (dx == 1 && dy == 0) ? 2 : 3;
	static const int MAP[4] = { 2, 3, 1, 0 };
	float theirs = ch[id(nx, ny) * 4 + MAP[k]];
	if (std::fabs(theirs - mine) > 0.01f) {
		return lay[id(cx, cy)];
	}
	return lay[id(nx, ny)];
}

// 角ごとのタイルの置き場所（マスの箱の左上から）と、使う4分の1（T=0 R=1 B=2 L=3）
static const int CQ_V[4][2] = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } };
static const int CQ_Q[4] = { 2, 3, 0, 1 };

void TerrainMesh::build_atlas(const IRect &r) const {
	const int off[4][2] = { { 0, -th / 2 }, { tw / 2, 0 }, { 0, th / 2 }, { -tw / 2, 0 } };
	int iw = chunk_w();
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			std::vector<uint8_t> &img = atlas[chunk_of(x, y)];
			if (img.empty()) continue;
			int bx, by;
			box_of(x, y, bx, by);
			for (int yy = 0; yy < th; yy++) {
				std::fill(img.begin() + ((by + yy) * iw + bx) * 4, img.begin() + ((by + yy) * iw + bx + tw) * 4, 0);
			}
			const float *hs = &ch[id(x, y) * 4];
			for (int ci = 0; ci < 4; ci++) {
				int vx = x + CQ_V[ci][0], vy = y + CQ_V[ci][1];
				float mine = hs[ci];
				// 角に集まる4マスの層を先に1回だけ調べる
				int l0 = eff_layer(x, y, vx - 1, vy - 1, vx, vy, mine);
				int l1 = eff_layer(x, y, vx, vy - 1, vx, vy, mine);
				int l2 = eff_layer(x, y, vx - 1, vy, vx, vy, mine);
				int l3 = eff_layer(x, y, vx, vy, vx, vy, mine);
				// いちばん低い層より下は、その層の全面の模様で隠れるので描かない
				int lo = std::min(std::min(l0, l1), std::min(l2, l3));
				int hi = std::max(std::max(l0, l1), std::max(l2, l3));
				for (int p = lo; p <= hi; p++) {
					int bits = (l0 >= p ? 1 : 0) | (l1 >= p ? 2 : 0) | (l2 >= p ? 4 : 0) | (l3 >= p ? 8 : 0);
					if (bits) {
						blend_quarter(img, tiles[p * 16 + bits], CQ_Q[ci], bx + off[ci][0], by + off[ci][1]);
					}
				}
			}
		}
	}
}

// ---------- 段差の岸 ----------
void TerrainMesh::find_shores(const IRect &r) {
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			shores[id(x, y)] = Shore();
		}
	}
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			Shore info;
			info.low = INFINITY;
			info.high = -INFINITY;
			bool has_liq = false;
			for (int dy = -1; dy <= 1; dy++) {
				for (int dx = -1; dx <= 1; dx++) {
					int nx = x + dx, ny = y + dy;
					if ((dx == 0 && dy == 0) || !inb(nx, ny) || !step_pair(x, y, nx, ny)) {
						continue;
					}
					bool wc = water(x, y);
					int qx = wc ? x : nx, qy = wc ? y : ny;
					int lx = wc ? nx : x, ly = wc ? ny : y;
					info.low = std::min(info.low, (float)h_at(qx, qy));
					info.high = std::max(info.high, (float)h_at(lx, ly));
					if (!has_liq || (float)h_at(qx, qy) <= info.low) {
						info.liquid = lay[id(qx, qy)];
						info.liquid_cell = id(qx,qy);
						has_liq = true;
					}
					info.bank = layer_bank[lay[id(lx, ly)]];
					info.on = true;
				}
			}
			if (info.on) {
				shores[id(x, y)] = info;
			}
		}
	}
}

int TerrainMesh::shore_layer(int cx, int cy, int nx, int ny, int vx, int vy, float mine) const {
	if (!inb(nx, ny)) {
		return lay[id(cx, cy)];
	}
	if ((nx != cx || ny != cy) && (step_pair(cx, cy, nx, ny) || (shores[id(nx, ny)].on && water(cx, cy) && water(nx, ny)))) {
		return lay[id(nx, ny)];
	}
	return eff_layer(cx, cy, nx, ny, vx, vy, mine);
}

void TerrainMesh::build_shore_atlas(const IRect &r) {
	const int off[4][2] = { { 0, -th / 2 }, { tw / 2, 0 }, { 0, th / 2 }, { -tw / 2, 0 } };
	int iw = chunk_w();
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			int k = chunk_of(x, y);
			int bx, by;
			box_of(x, y, bx, by);
			for (int yy = 0; yy < th; yy++) {
				size_t a = ((size_t)(by + yy) * iw + bx) * 4;
				std::fill(shore_img[k].begin() + a, shore_img[k].begin() + a + tw * 4, 0);
				std::fill(smask[k].begin() + a, smask[k].begin() + a + tw * 4, 0);
			}
		}
	}
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			if (!shores[id(x, y)].on) {
				continue;
			}
			int k = chunk_of(x, y);
			std::vector<uint8_t> &img = shore_img[k];
			int bx, by;
			box_of(x, y, bx, by);
			const float *hs = &ch[id(x, y) * 4];
			for (int p = 0; p < L; p++) {
				if (liq[p]) {
					continue;
				}
				for (int ci = 0; ci < 4; ci++) {
					int vx = x + CQ_V[ci][0], vy = y + CQ_V[ci][1];
					float mine = hs[ci];
					int bits = 0;
					int donor = lay[id(x,y)] == p ? id(x,y) : -1;
					for (int a = 0; a < 4; a++) {
						int nx = vx + AROUND[a][0], ny = vy + AROUND[a][1];
						int l = shore_layer(x, y, nx, ny, vx, vy, mine);
						if (l >= p && !liq[l]) {
							bits |= 1 << a;
							if (donor < 0 && l == p && inb(nx,ny) && lay[id(nx,ny)] == p) donor = id(nx,ny);
						}
					}
					if (bits) {
						const int art = !shore_art.empty() && donor >= 0 ? shore_art[donor] : -1;
						blend_quarter(img, tiles[p * 16 + bits], CQ_Q[ci], bx + off[ci][0], by + off[ci][1],
								art >= 0 ? &tiles[art * 16 + 15] : nullptr);
					}
				}
			}
			for (int yy = by; yy < by + th; yy++) {
				for (int xx = bx; xx < bx + tw; xx++) {
					size_t o = ((size_t)yy * iw + xx) * 4;
					if (img[o + 3] > 0) {
						smask[k][o] = smask[k][o + 1] = smask[k][o + 2] = smask[k][o + 3] = 255;
					}
				}
			}
		}
	}
}

// ---------- 画面の位置 ----------
void TerrainMesh::cell_uvs(int x, int y, float uv[8]) const {
	int bx, by;
	box_of(x, y, bx, by);
	float aw = (float)chunk_w(), ah = (float)chunk_h();
	float i = UV_INSET;
	float ox = (float)bx, oy = (float)by;
	uv[0] = (ox + tw / 2.0f) / aw;
	uv[1] = (oy + i) / ah;
	uv[2] = (ox + tw - i * 2.0f) / aw;
	uv[3] = (oy + th / 2.0f) / ah;
	uv[4] = (ox + tw / 2.0f) / aw;
	uv[5] = (oy + th - i) / ah;
	uv[6] = (ox + i * 2.0f) / aw;
	uv[7] = (oy + th / 2.0f) / ah;
}

void TerrainMesh::cell_points(int x, int y, const float hs[4], float offx, float offy, float p[8]) const {
	for (int k = 0; k < 4; k++) {
		proj((float)(x + VERTS[k][0]), (float)(y + VERTS[k][1]), hs[k], offx, offy, p[k * 2], p[k * 2 + 1]);
	}
}

int TerrainMesh::max_height() const {
	int m = 0;
	for (int v : hts) {
		m = std::max(m, v);
	}
	return m;
}

void TerrainMesh::screen_rect(const IRect &r, float offx, float offy, float out[4]) const {
	bool first = true;
	float x0 = 0, y0 = 0, x1 = 0, y1 = 0;
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			float hs[4];
			corners(x, y, hs);
			float top = std::max(std::max(hs[0], hs[1]), std::max(hs[2], hs[3]));
			float low = std::min(std::min(hs[0], hs[1]), std::min(hs[2], hs[3]));
			for (int k = 0; k < 2; k++) {
				float nh[4];
				corners(x + (k == 0 ? 1 : 0), y + (k == 0 ? 0 : 1), nh);
				low = std::min(low, std::min(std::min(nh[0], nh[1]), std::min(nh[2], nh[3])));
			}
			if (shores[id(x, y)].on) {
				low = std::min(low, shores[id(x, y)].low);
			}
			float sx, sy;
			proj((float)x, (float)y, 0.0f, offx, offy, sx, sy);
			float cx0 = sx - hw - 1, cy0 = sy - top * px - 1;
			float cx1 = cx0 + hw * 2 + 2, cy1 = cy0 + hh * 2 + (top - low) * px + 2;
			if (first) {
				x0 = cx0;
				y0 = cy0;
				x1 = cx1;
				y1 = cy1;
				first = false;
			} else {
				x0 = std::min(x0, cx0);
				y0 = std::min(y0, cy0);
				x1 = std::max(x1, cx1);
				y1 = std::max(y1, cy1);
			}
		}
	}
	out[0] = x0;
	out[1] = y0;
	out[2] = x1 - x0;
	out[3] = y1 - y0;
}

// ---------- 描く ----------
void TerrainMesh::draw_cell(Emitter &e, int x, int y, float offx, float offy, bool depth, std::vector<Waterfall> *falls) const {
	if (edg[id(x,y)] & 2) return;
	float hs[4];
	corners(x, y, hs);
	float pts[8], uv[8];
	cell_points(x, y, hs, offx, offy, pts);
	cell_uvs(x, y, uv);
	const float *v = &vcol[id(x, y) * 4];
	Rgba vc[4] = { Rgba(v[0], v[0], v[0]), Rgba(v[1], v[1], v[1]), Rgba(v[2], v[2], v[2]), Rgba(v[3], v[3], v[3]) };
	if (falls == nullptr) {
		if (depth) {
			float b = (float)(x + y) + DEPTH_BIAS;
			float d[8] = { b, 0, b + 1, 0, b + 2, 0, b + 1, 0 };
			Rgba w[4];
			e.quad(0, pts, d, w);
		} else if (shores[id(x, y)].on) {
			draw_shore(e, x, y, hs, offx, offy, vc);
		} else {
			int t = TEX_ATLAS + chunk_of(x, y);
			e.quad(t, pts, uv, vc, hs[0] == hs[1] && hs[0] == hs[2] && hs[0] == hs[3], hs[0]);
		}
	}
	// 手前左の辺（左の角3・下の角2）と、手前の (x, y+1) の上の角0・右の角1
	draw_face(e, x, y, hs, 3, 2, x, y + 1, 0, 1, offx, offy, 0.82f, depth, falls);
	// 手前右の辺（右の角1・下の角2）と、手前の (x+1, y) の上の角0・左の角3
	draw_face(e, x, y, hs, 1, 2, x + 1, y, 0, 3, offx, offy, 0.62f, depth, falls);
}

// 段差の岸：陸の部分の形を、水面から陸の高さまで1ピクセルずつ押し出す（下ほど暗く）
void TerrainMesh::draw_shore(Emitter &e, int x, int y, const float hs[4], float offx, float offy, const Rgba vc[4]) const {
	const Shore &info = shores[id(x, y)];
	float low = info.low;
	float uv[8];
	cell_uvs(x, y, uv);
	int k = chunk_of(x, y);
	float top[4] = { hs[0], hs[1], hs[2], hs[3] };
	if (water(x, y)) {
		for (float &t : top) {
			t = info.high;
		}
		float pts[8];
		cell_points(x, y, hs, offx, offy, pts);
		e.quad(TEX_ATLAS + k, pts, uv, vc);
	} else {
		// 足元に水を敷く
		float lw[4] = { low, low, low, low };
		float wpts[8];
		cell_points(x, y, lw, offx, offy, wpts);
		float luv[8] = { 0.5f, 0, 1, 0.5f, 0.5f, 1, 0, 0.5f };
		Rgba wc(0.92f, 0.92f, 0.92f);
		Rgba wcs[4] = { wc, wc, wc, wc };
		int art = !shore_art.empty() && info.liquid_cell >= 0 ? shore_art[info.liquid_cell] : -1;
		e.quad(TEX_LIQUID + (art >= 0 ? art : info.liquid), wpts, luv, wcs);
	}
	float depthv = 0.0f;
	for (float t : top) {
		depthv = std::max(depthv, t - low);
	}
	int slices = (int)std::ceil(depthv * px);
	for (int i = slices; i > 0; i--) {
		float drop = (float)i / px;
		float hh2[4];
		for (int j = 0; j < 4; j++) {
			hh2[j] = std::max(low, top[j] - drop);
		}
		float t = (float)i / std::max(1.0f, (float)slices);
		Rgba col = info.bank.darkened(0.30f + 0.30f * t);
		if (i == slices) {
			col = info.bank.darkened(0.75f);   // 水際の線
		}
		Rgba cs[4] = { col, col, col, col };
		float spts[8];
		cell_points(x, y, hh2, offx, offy, spts);
		e.quad(TEX_SMASK + k, spts, uv, cs);
	}
	float tpts[8];
	cell_points(x, y, top, offx, offy, tpts);
	e.quad(TEX_SHORE + k, tpts, uv, vc);
}

void TerrainMesh::draw_face(Emitter &e, int x, int y, const float hs[4], int ka, int kb, int nx, int ny, int na, int nb,
		float offx, float offy, float shade, bool depth, std::vector<Waterfall> *falls) const {
	if (inb(nx, ny) && step_pair(x, y, nx, ny)) {
		return;   // 段差の岸の面は、波打った縁を押し出して描く（draw_shore）
	}
	float hn[4];
	corners(nx, ny, hn);
	float ha = hs[ka], hb = hs[kb];
	float la = std::min(hn[na], ha), lb = std::min(hn[nb], hb);
	if (ha - la < 0.25f && hb - lb < 0.25f) {
		return;
	}
	int vax = x + VERTS[ka][0], vay = y + VERTS[ka][1];
	int vbx = x + VERTS[kb][0], vby = y + VERTS[kb][1];
	float q[8];
	proj((float)vax, (float)vay, ha, offx, offy, q[0], q[1]);
	proj((float)vbx, (float)vby, hb, offx, offy, q[2], q[3]);
	proj((float)vbx, (float)vby, lb, offx, offy, q[4], q[5]);
	proj((float)vax, (float)vay, la, offx, offy, q[6], q[7]);
	float diff = std::max(ha - la, hb - lb);
	bool inside = inb(nx, ny);
	if (falls != nullptr) {
		if (water(x, y) && inside && !side_texture[id(x, y)]) {
			Waterfall w;
			std::copy(q, q + 8, w.pts);
			w.x = x;
			w.y = y;
			w.shade = shade;
			w.layer = lay[id(x, y)];
			w.da = vax + vay + DEPTH_BIAS;
			w.db = vbx + vby + DEPTH_BIAS;
			falls->push_back(w);
		}
		return;
	}
	if (depth) {
		float da = vax + vay + DEPTH_BIAS, db = vbx + vby + DEPTH_BIAS;
		float uv[8] = { da, 0, db, 0, db, 0, da, 0 };
		Rgba w[4];
		e.quad(0, q, uv, w);
		return;
	}
	if (water(x, y) && inside && !side_texture[id(x, y)]) {
		return;   // 滝は表示側が動く絵として描く
	}
	int cell = id(x, y);
	if (diff > climb || !inside || side_texture[cell]) {
		float uv[8];
		for (int i = 0; i < 8; i++) {
			uv[i] = q[i] / 16.0f;
		}
		Rgba s(shade, shade, shade);
		Rgba c[4] = { s, s, s, s };
		e.quad(side_texture[cell] ? side_texture[cell] : TEX_CLIFF, q, uv, c);
	} else {
		Rgba bc = layer_bank[lay[id(x, y)]];
		Rgba top = bc.darkened(1.0f - shade + 0.15f);
		Rgba bot = bc.darkened(1.0f - shade + 0.35f);
		Rgba c[4] = { top, top, bot, bot };
		float uv[8] = { 0, 0, 0, 0, 0, 0, 0, 0 };
		e.quad(0, q, uv, c);
	}
	if (lip_texture[cell]) {
		// 縁の帯を段差の高さで切り詰め、坂や隣の地面に垂らさない。
		float strip = 4.0f;
		float drop_a = std::min(strip, q[7] - q[1]);
		float drop_b = std::min(strip, q[5] - q[3]);
		q[5] = q[3] + drop_b;
		q[7] = q[1] + drop_a;
		float uv[8] = {0, 0, 1, 0, 1, drop_b / strip, 0, drop_a / strip};
		Rgba tint(shade, shade, shade);
		Rgba colors[4] = {tint, tint, tint, tint};
		e.quad(lip_texture[cell], q, uv, colors);
	}
}

void TerrainMesh::draw_ring(Emitter &e, int x, int y, float offx, float offy, bool depth) const {
	int cx = std::clamp(x, 0, W - 1), cy = std::clamp(y, 0, H - 1);
	int dist = std::max(std::max(-x, x - W + 1), std::max(-y, y - H + 1));
	float k = std::clamp(0.55f - 0.06f * dist, 0.12f, 0.55f);
	float hs[4] = { BASE_H, BASE_H, BASE_H, BASE_H };
	float pts[8];
	cell_points(x, y, hs, offx, offy, pts);
	if (depth) {
		float b = (float)(x + y) + DEPTH_BIAS;
		float d[8] = { b, 0, b + 1, 0, b + 2, 0, b + 1, 0 };
		Rgba w[4];
		e.quad(0, pts, d, w);
		return;
	}
	float uv[8];
	cell_uvs(cx, cy, uv);
	Rgba c(k, k, k);
	Rgba cs[4] = { c, c, c, c };
	e.quad(TEX_ATLAS + chunk_of(cx, cy), pts, uv, cs, true, BASE_H);
}

void TerrainMesh::emit_all(float offx, float offy, bool depth, std::vector<DrawBatch> &out) const {
	Emitter e(out, depth);
	int R = ring;
	for (int d = -2 * R; d < W + H + 2 * R - 1; d++) {
		for (int x = -R; x < W + R; x++) {
			int y = d - x;
			if (y < -R || y >= H + R || inb(x, y)) {
				continue;
			}
			draw_ring(e, x, y, offx, offy, depth);
		}
	}
	for (int d = 0; d < W + H - 1; d++) {
		for (int x = std::max(0, d - H + 1); x <= std::min(d, W - 1); x++) {
			draw_cell(e, x, d - x, offx, offy, depth, nullptr);
		}
	}
}

void TerrainMesh::emit_rect(float rx, float ry, float rw, float rh, float offx, float offy, bool depth, std::vector<DrawBatch> &out, bool raster) const {
	Emitter e(out, depth, raster);
	if (raster && !depth && rw * rh > 393216.0f) e.grid = rw * rh > 8388608.0f ? 256 : 64;
	int R = ring;
	float maxh = (float)max_height();
	int u0 = (int)std::floor((rx - offx) / hw) - 2;
	int u1 = (int)std::ceil((rx + rw - offx) / hw) + 2;
	int d0 = (int)std::floor((ry - offy + BASE_H * px) / hh) - 4;
	int d1 = (int)std::ceil((ry + rh - offy + maxh * px) / hh) + 2;
	for (int pass = 0; pass < 2; pass++) {
		for (int d = std::max(d0, -2 * R); d <= std::min(d1, W + H + 2 * R - 1); d++) {
			for (int u = u0; u <= u1; u++) {
				if (((d + u) % 2 + 2) % 2 != 0) {
					continue;
				}
				int x = (d + u) / 2;
				int y = d - x;
				bool inside = inb(x, y);
				if (pass == 0) {
					if (inside || x < -R || y < -R || x >= W + R || y >= H + R) {
						continue;
					}
					draw_ring(e, x, y, offx, offy, depth);
				} else if (inside) {
					draw_cell(e, x, y, offx, offy, depth, nullptr);
				}
			}
		}
	}
}

std::vector<Waterfall> TerrainMesh::waterfalls(const IRect &r, float offx, float offy) const {
	std::vector<Waterfall> out;
	std::vector<DrawBatch> dummy;
	Emitter e(dummy);
	for (int y = r.y; y < r.ey(); y++) {
		for (int x = r.x; x < r.ex(); x++) {
			draw_cell(e, x, y, offx, offy, false, &out);
		}
	}
	return out;
}

} // namespace vx
