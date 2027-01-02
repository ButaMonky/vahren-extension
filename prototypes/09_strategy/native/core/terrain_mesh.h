// 地形の「作り直し」と「描く三角形づくり」（C++）。Godot に頼らない普通の C++ で書く。
// もとは scripts/slope_renderer.gd（GDScript）。中身の考え方は同じで、速さのために C++ に移した。
//
//  - 角の高さ：角（頂点）ごとに、集まる4マスを「登れる差でつながっている組」に分け、組ごとに高さを1つ決める
//  - 明るさ：斜面の向きで明るさを変え、角ごとに平均してなめらかにする
//  - 段差の岸：「段差を残す」の陸と液体の境目は、波打った水際の形を下へ押し出して段にする
//  - 模様（アトラス）：角ごとに4マスの地形を見て、16枚形式のタイルの4分の1を重ねる。16×16 マスずつの小さな絵に分ける
//  - 描く三角形：マスの上面・手前の面・岸の段を、テクスチャごとにまとめて出す
// 座標：画面の位置 = ((x - y) * hw, (x + y) * hh - 高さ * px) + off
#pragma once

#include <cstdint>
#include <vector>

namespace vx {

struct Rgba {
	float r = 0, g = 0, b = 0, a = 1;
	Rgba() = default;
	Rgba(float p_r, float p_g, float p_b, float p_a = 1) : r(p_r), g(p_g), b(p_b), a(p_a) {}
	Rgba darkened(float k) const { return Rgba(r * (1 - k), g * (1 - k), b * (1 - k), a); }
};

struct IRect {
	int x = 0, y = 0, w = 0, h = 0;
	int ex() const { return x + w; }
	int ey() const { return y + h; }
	bool has(int px, int py) const { return px >= x && py >= y && px < x + w && py < y + h; }
	IRect grow(int k) const { return IRect{ x - k, y - k, w + 2 * k, h + 2 * k }; }
	IRect clip(int W, int H) const;
};

// 描く三角形のまとまり（同じテクスチャが続く間は1つにまとめる）
struct DrawBatch {
	int tex = 0;                     // テクスチャの番号（TEX_* を参照）
	std::vector<float> pos;          // x, y の並び
	std::vector<float> uv;           // u, v の並び
	std::vector<float> col;          // r, g, b, a の並び
};

// 滝（段の違う水面の間の面）。表示側が動く絵として描く
struct Waterfall {
	float pts[8];                    // 四角の4点（画面の位置）
	int x = 0, y = 0;
	float shade = 1, da = 0, db = 0;
	int layer = 0;
};

class TerrainMesh {
public:
	// テクスチャの番号：0 = なし、ATLAS + k、SHORE + k、SMASK + k（k = 区画）、LIQUID + 層、CLIFF
	int TEX_ATLAS = 1, TEX_SHORE = 0, TEX_SMASK = 0, TEX_LIQUID = 0, TEX_CLIFF = 0;
	static constexpr int CHUNK = 16;
	static constexpr float BASE_H = -6.0f;
	static constexpr float DEPTH_BIAS = 16.0f;
	static constexpr int SHORE_MAX = 12;
	static constexpr float UV_INSET = 0.75f;

	// ---- 準備 ----
	// tiles: 層ごとに16枚 × (tw*th*4) バイト（RGBA8）
	void setup(int w, int h, int tw, int th, float px, int climb, int ring,
			const std::vector<int> &heights, const std::vector<int> &layers, const std::vector<uint8_t> &edge,
			const std::vector<uint8_t> &liquid, const std::vector<std::vector<uint8_t>> &tiles);
	// マスの中身を入れ直してから、まわりを作り直す。戻り値：見た目が変わり得るマスの範囲
	IRect update_cells(const std::vector<int> &cells, const std::vector<int> &heights, const std::vector<int> &layers,
			const std::vector<uint8_t> &edge);
	void set_face(int cell, int side, int lip);
	void set_shore_art(const int32_t *cells, const int32_t *layers, int count, bool redraw);
	std::vector<int> take_dirty_chunks();

	// ---- 読む ----
	int chunks_x = 1, chunks_y = 1;
	const std::vector<uint8_t> &chunk_pixels(int kind, int k) const;   // kind 0 = 模様 1 = 岸の模様 2 = 岸の形
	int chunk_w() const { return CHUNK * tw; }
	int chunk_h() const { return CHUNK * th; }
	void corners(int x, int y, float out[4]) const;
	float ground_at(float cx, float cy) const;
	// マスの範囲 r が画面のどこを占めるか（x, y, w, h）
	void screen_rect(const IRect &r, float offx, float offy, float out[4]) const;
	// 滝を集める（範囲 r の中のマス）
	std::vector<Waterfall> waterfalls(const IRect &r, float offx, float offy) const;

	// ---- 描く ----
	// 地図全体（外周 → 地図、奥から手前）
	void emit_all(float offx, float offy, bool depth, std::vector<DrawBatch> &out) const;
	// 画面の四角に重なるマスだけ。GPU転送時のみ、内部が交わらない同じ高さの水平面をまとめる。
	void emit_rect(float rx, float ry, float rw, float rh, float offx, float offy, bool depth, std::vector<DrawBatch> &out, bool raster = false) const;

private:
	int W = 0, H = 0, tw = 32, th = 16, hw = 16, hh = 8, climb = 6, ring = 6, L = 0;
	float px = 2.0f;
	std::vector<int> hts, lay, side_texture, lip_texture;
	std::vector<int> shore_art;         // 岸の色だけを差し替える素材番号。-1 は従来の絵
	std::vector<uint8_t> edg, liq;
	std::vector<std::vector<uint8_t>> tiles;   // [層 * 16 + 番号]
	std::vector<uint8_t> masks[4];             // T, R, B, L の4分の1（1 = 使う）
	std::vector<Rgba> layer_bank;              // 層ごとの土手の色（全面タイルの真ん中の色）
	std::vector<float> ch;                     // マスごとの角の高さ（上・右・下・左）
	std::vector<float> bright;
	std::vector<float> vcol;                   // マスごとの角の明るさ（4つ）
	struct Shore {
		bool on = false;
		float low = 0, high = 0;
		int liquid = 0;
		int liquid_cell = -1;
		Rgba bank;
	};
	std::vector<Shore> shores;
	mutable std::vector<std::vector<uint8_t>> atlas;
	std::vector<std::vector<uint8_t>> shore_img, smask;
	std::vector<uint8_t> dirty;

	bool inb(int x, int y) const { return x >= 0 && y >= 0 && x < W && y < H; }
	int id(int x, int y) const { return y * W + x; }
	int h_at(int x, int y) const { return inb(x, y) ? hts[id(x, y)] : 0; }
	bool water(int x, int y) const { return inb(x, y) && liq[lay[id(x, y)]]; }
	bool linked(int ax, int ay, int bx, int by) const;
	bool step_pair(int ax, int ay, int bx, int by) const;
	int eff_layer(int cx, int cy, int nx, int ny, int vx, int vy, float mine) const;
	int shore_layer(int cx, int cy, int nx, int ny, int vx, int vy, float mine) const;
	void make_masks();
	void compute_corners(const IRect &rc);
	void find_shores(const IRect &r);
	void build_atlas(const IRect &r) const;
	void build_shore_atlas(const IRect &r);
	void mark_dirty(const IRect &r);
	void blend_quarter(std::vector<uint8_t> &img, const std::vector<uint8_t> &tile, int q, int ax, int ay,
			const std::vector<uint8_t> *paint = nullptr) const;
	void box_of(int x, int y, int &bx, int &by) const { bx = (x % CHUNK) * tw; by = (y % CHUNK) * th; }
	int chunk_of(int x, int y) const { return (y / CHUNK) * chunks_x + x / CHUNK; }
	void proj(float cx, float cy, float h, float offx, float offy, float &sx, float &sy) const {
		sx = (cx - cy) * hw + offx;
		sy = (cx + cy) * hh - h * px + offy;
	}
	void cell_uvs(int x, int y, float uv[8]) const;
	void cell_points(int x, int y, const float hs[4], float offx, float offy, float p[8]) const;

	// 描く命令を足す
	struct Emitter;
	void draw_cell(Emitter &e, int x, int y, float offx, float offy, bool depth, std::vector<Waterfall> *falls) const;
	void draw_shore(Emitter &e, int x, int y, const float hs[4], float offx, float offy, const Rgba vc[4]) const;
	void draw_face(Emitter &e, int x, int y, const float hs[4], int ka, int kb, int nx, int ny, int na, int nb,
			float offx, float offy, float shade, bool depth, std::vector<Waterfall> *falls) const;
	void draw_ring(Emitter &e, int x, int y, float offx, float offy, bool depth) const;
	int max_height() const;
};

} // namespace vx
