#include "sprite_batch.h"

#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

static const int FLOATS = 16;   // 1つの四角あたり：形 8 + 色 4 + 追加の値 4

void SpriteBatcher::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_battle", "battle"), &SpriteBatcher::set_battle);
	ClassDB::bind_method(D_METHOD("set_projection", "off", "hw", "hh", "step", "bias"), &SpriteBatcher::set_projection);
	ClassDB::bind_method(D_METHOD("set_ground", "w", "h", "corners"), &SpriteBatcher::set_ground);
	ClassDB::bind_method(D_METHOD("add_kind", "uv", "size", "foot"), &SpriteBatcher::add_kind);
	ClassDB::bind_method(D_METHOD("set_unit_kinds", "kinds"), &SpriteBatcher::set_unit_kinds);
	ClassDB::bind_method(D_METHOD("set_stone_kinds", "kinds"), &SpriteBatcher::set_stone_kinds);
	ClassDB::bind_method(D_METHOD("set_motion_parts", "parts"), &SpriteBatcher::set_motion_parts);
	ClassDB::bind_method(D_METHOD("set_motion_triangle_count", "count"), &SpriteBatcher::set_motion_triangle_count);
	ClassDB::bind_method(D_METHOD("supports_motion_corner_pins"), &SpriteBatcher::supports_motion_corner_pins);
	ClassDB::bind_method(D_METHOD("set_shadow_kind", "kind"), &SpriteBatcher::set_shadow_kind);
	ClassDB::bind_method(D_METHOD("static_count"), &SpriteBatcher::static_count);
	ClassDB::bind_method(D_METHOD("patch_static_frames", "count", "pairs", "positions"), &SpriteBatcher::patch_static_frames);
	ClassDB::bind_method(D_METHOD("add_static", "kind", "pos", "depth", "margin"), &SpriteBatcher::add_static);
	ClassDB::bind_method(D_METHOD("set_no_reveal_kinds", "kinds"), &SpriteBatcher::set_no_reveal_kinds);
	ClassDB::bind_method(D_METHOD("set_last_static_order", "key_depth"), &SpriteBatcher::set_last_static_order);
	ClassDB::bind_method(D_METHOD("set_last_static_under", "cells", "depth"), &SpriteBatcher::set_last_static_under);
	ClassDB::bind_method(D_METHOD("add_transformed_static", "kind", "foot", "depth", "margin", "scale", "angle"), &SpriteBatcher::add_transformed_static);
	ClassDB::bind_method(D_METHOD("set_scenery_region", "region", "width", "types", "points", "transforms", "kind_by_type"), &SpriteBatcher::set_scenery_region);
	ClassDB::bind_method(D_METHOD("clear_scenery"), &SpriteBatcher::clear_scenery);
	ClassDB::bind_method(D_METHOD("set_scenery_visible", "on"), &SpriteBatcher::set_scenery_visible);
	ClassDB::bind_method(D_METHOD("scenery_buffer", "top", "cell_size", "heights"), &SpriteBatcher::scenery_buffer);
	ClassDB::bind_method(D_METHOD("clear_statics"), &SpriteBatcher::clear_statics);
	ClassDB::bind_method(D_METHOD("add_flash", "unit", "t"), &SpriteBatcher::add_flash);
	ClassDB::bind_method(D_METHOD("set_selected", "squads"), &SpriteBatcher::set_selected);
	ClassDB::bind_method(D_METHOD("set_all_bars", "on"), &SpriteBatcher::set_all_bars);
	ClassDB::bind_method(D_METHOD("update", "cull", "delta", "sprites", "bars"), &SpriteBatcher::update);
	ClassDB::bind_method(D_METHOD("set_ground_rect", "x0", "y0", "rw", "rh", "corners"), &SpriteBatcher::set_ground_rect);
	ClassDB::bind_method(D_METHOD("consume_events"), &SpriteBatcher::consume_events);
	ClassDB::bind_method(D_METHOD("fill_minimap", "mm", "origin", "k", "scale", "pad"), &SpriteBatcher::fill_minimap);
	ClassDB::bind_method(D_METHOD("capacity"), &SpriteBatcher::capacity);
	ClassDB::bind_method(D_METHOD("bar_capacity"), &SpriteBatcher::bar_capacity);
}

void SpriteBatcher::set_battle(const Ref<BattleNative> &p_battle) {
	battle = p_battle;
	size_t n = battle.is_valid() ? battle->core().units.size() : 0;
	flash.assign(n, 0.0f);
	selected.assign(battle.is_valid() ? battle->core().squads.size() : 0, 0);
}

void SpriteBatcher::set_projection(Vector2 off, float p_hw, float p_hh, float p_step, float p_bias) {
	off_x = off.x;
	off_y = off.y;
	hw = p_hw;
	hh = p_hh;
	step_px = p_step;
	bias = p_bias;
}

void SpriteBatcher::set_ground(int w, int h, const PackedFloat32Array &p_corners) {
	if (w <= 0 || h <= 0 || int64_t(w) * h > INT32_MAX / 4 || int64_t(w) * h * 4 != p_corners.size()) {
		gw = gh = 0;
		corners.clear();
		return;
	}
	gw = w;
	gh = h;
	corners.resize(p_corners.size());
	if (!corners.empty()) std::copy_n(p_corners.ptr(), corners.size(), corners.data());
}

void SpriteBatcher::set_ground_rect(int x0, int y0, int rw, int rh, const PackedFloat32Array &p_corners) {
	// 範囲外のマスを飛ばすときも元の行幅を使う。末尾の不完全な4頂点も従来どおり転送する。
	if (rw <= 0 || rh <= 0 || gw <= 0 || gh <= 0 || p_corners.is_empty()) return;
	const int64_t left = std::max(0, x0), right = std::min<int64_t>(gw, int64_t(x0) + rw);
	const int64_t end = std::min<int64_t>(gh, int64_t(y0) + rh);
	if (left >= right) return;
	const float *src = p_corners.ptr();
	for (int64_t y = std::max(0, y0); y < end; ++y) {
		const int64_t from = (y - y0) * rw + (left - x0);
		const int64_t to = y * gw + left;
		if (from > p_corners.size() / 4 || to > int64_t(corners.size() / 4)) break;
		const int64_t n = std::min({(right - left) * 4, int64_t(p_corners.size()) - from * 4,
				int64_t(corners.size()) - to * 4});
		if (n <= 0) break;
		std::copy_n(src + from * 4, n, corners.data() + to * 4);
	}
}

int SpriteBatcher::add_kind(Rect2 uv, Vector2 size, Vector2 foot) {
	Kind k;
	k.u = uv.position.x;
	k.v = uv.position.y;
	k.uw = uv.size.x;
	k.vh = uv.size.y;
	k.w = size.x;
	k.h = size.y;
	k.fx = foot.x;
	k.fy = foot.y;
	kinds.push_back(k);
	return (int)kinds.size() - 1;
}

void SpriteBatcher::set_unit_kinds(const PackedInt32Array &k) {
	unit_kind.resize(k.size());
	for (int i = 0; i < k.size(); i++) {
		unit_kind[i] = k[i];
	}
}

// 石化した（新方式の石化の値が負の）ユニットを、この種類の絵に差し替えて描く。兵種 × 2 + 陣営の順。-1 は差し替えなし。
void SpriteBatcher::set_stone_kinds(const PackedInt32Array &k) {
	stone_kind.resize(k.size());
	for (int i = 0; i < k.size(); i++) {
		stone_kind[i] = k[i];
	}
}

void SpriteBatcher::set_no_reveal_kinds(const PackedInt32Array &k) {
	no_reveal.assign(kinds.size(), 0);
	for (int i = 0; i < k.size(); i++) {
		if (k[i] >= 0 && k[i] < (int)no_reveal.size()) no_reveal[k[i]] = 1;
	}
}

void SpriteBatcher::set_last_static_order(float key_depth) {
	if (!statics.empty()) statics.back().key = key_depth;
}

void SpriteBatcher::set_last_static_under(Rect2i cells, float depth) {
	if (statics.empty()) return;
	const uint32_t index = (uint32_t)(statics.size() - 1);
	under_of_static.resize(statics.size(), -1);
	under_of_static[index] = (int32_t)under_decks.size();
	under_decks.push_back({ index, cells.position.x, cells.position.y, cells.position.x + cells.size.x, cells.position.y + cells.size.y, depth });
}

// 同じ物の次のコマだけを差し替える。途中で失敗しても前の表示を残すため、先に全件を検査する。
bool SpriteBatcher::patch_static_frames(int count, const PackedInt32Array &pairs, const PackedVector2Array &positions) {
	const int64_t n = positions.size();
	if (count != int(statics.size()) || pairs.size() != n * 2 || n > count) return false;
	int prev = -1;
	for (int64_t i = 0; i < n; ++i) {
		const int index = pairs[2*i], kind = pairs[2*i+1];
		if (index <= prev || index >= count || kind < 0 || kind >= int(kinds.size())) return false;
		const Static &row = statics[index];
		if (row.cos_scale != 1 || row.sin_scale != 0 || !positions[i].is_finite()) return false;
		prev = index;
	}
	for (int64_t i = 0; i < n; ++i) {
		Static &row = statics[pairs[2*i]];
		row.kind = pairs[2*i+1];
		row.x = positions[i].x;
		row.y = positions[i].y;
	}
	return true;
}

void SpriteBatcher::add_static(int kind, Vector2 pos, float depth, float margin) {
	Static s;
	s.kind = kind;
	s.x = pos.x;
	s.y = pos.y;
	s.depth = depth;
	s.margin = margin;
	statics.push_back(s);
}

// 配置表のうち筆が通った矩形だけを取り込み、空いた枠には末尾の物を移す。
void SpriteBatcher::set_scenery_region(Rect2i region, int width, const PackedInt32Array &types,
		const PackedVector2Array &points, const PackedVector2Array &transforms, const PackedInt32Array &kind_by_type) {
	if (width <= 0 || types.is_empty() || types.size() != points.size() || types.size() != transforms.size()) return;
	region = region.intersection(Rect2i(0, 0, width, types.size() / width));
	const auto *ids = types.ptr();
	const auto *feet = points.ptr();
	const auto *settings = transforms.ptr();
	const auto *slots = kind_by_type.ptr();
	for (int y = region.position.y; y < region.get_end().y; ++y) {
		for (int x = region.position.x; x < region.get_end().x; ++x) {
			int cell = y * width + x, type = ids[cell];
			int kind = type > 0 && type < kind_by_type.size() ? slots[type] : -1;
			auto it = scenery_slot.find(cell);
			if (kind < 0 || kind >= (int)kinds.size()) {
				if (it != scenery_slot.end()) {
					size_t index = it->second;
					scenery[index] = scenery.back();
					scenery_slot[scenery[index].cell] = index;
					scenery_slot.erase(cell);
					scenery.pop_back();
				}
				continue;
			}
			size_t index;
			if (it == scenery_slot.end()) {
				index = scenery.size();
				scenery_slot[cell] = index;
				scenery.emplace_back();
			} else index = it->second;
			float angle = settings[cell].y * 0.01745329252f;
			scenery[index] = {cell, kind, feet[cell], settings[cell].x * std::cos(angle), settings[cell].x * std::sin(angle)};
		}
	}
}

// 足元を固定して絵を回し、同じ倍率で縦横を伸ばす。
void SpriteBatcher::add_transformed_static(int kind, Vector2 foot, float depth, float margin, float scale, float angle) {
	if (kind < 0 || kind >= (int)kinds.size()) return;
	float a = angle * 0.01745329252f;
	float c = scale * std::cos(a), s = scale * std::sin(a);
	const Kind &k = kinds[kind];
	statics.push_back({kind, foot.x - c * k.fx + s * k.fy, foot.y - s * k.fx - c * k.fy, depth, margin, c, s});
}

// 編集画面は地図原点を別に与える。真上では各マスの中に絵の中心を置く。
SpriteBatcher::Static SpriteBatcher::projected(const Scenery &s, bool top, float cell_size, float height) const {
	const Kind &k = kinds[s.kind];
	float x = s.foot.x, y = s.foot.y;
	float c = s.cos_scale, sn = s.sin_scale;
	float fx = k.fx, fy = k.fy;
	float px = (x - y) * hw, py = (x + y) * hh - height * step_px;
	if (top) {
		px = x * cell_size;
		py = y * cell_size;
		float fit = cell_size / std::max(1.0f, std::max(k.w, k.h));
		c *= fit;
		sn *= fit;
		fx = k.w * 0.5f;
		fy = k.h * 0.5f;
	}
	return {s.kind, px - c * fx + sn * fy, py - sn * fx - c * fy, x + y, 0.3f, c, sn};
}

// 絵の順序は足元の奥行き、同じ奥行きならマス番号で決める。
PackedFloat32Array SpriteBatcher::scenery_buffer(bool top, float cell_size, const PackedInt32Array &heights) const {
	PackedFloat32Array result;
	if (scenery.empty() || !scenery_visible) return result;
	std::vector<const Scenery *> ordered;
	ordered.reserve(scenery.size());
	for (const auto &s : scenery) ordered.push_back(&s);
	std::sort(ordered.begin(), ordered.end(), [](const Scenery *a, const Scenery *b) {
		float da = a->foot.x + a->foot.y, db = b->foot.x + b->foot.y;
		return da == db ? a->cell < b->cell : da < db;
	});
	const int *h = heights.ptr();
	result.resize(ordered.size() * FLOATS);
	float *dst = result.ptrw();
	const float white[4] = {1, 1, 1, 1};
	for (const auto *s : ordered) {
		float height = !top && s->cell < heights.size() ? h[s->cell] : 0;
		put_static(dst, projected(*s, top, cell_size, height), white);
		dst += FLOATS;
	}
	return result;
}

void SpriteBatcher::add_flash(int unit, float t) {
	if (unit >= 0 && unit < (int)flash.size()) {
		flash[unit] = t;
	}
}

void SpriteBatcher::set_selected(const PackedInt32Array &squads) {
	if (battle.is_valid()) {
		selected.resize(battle->core().squads.size(), 0);
	}
	std::fill(selected.begin(), selected.end(), 0);
	for (int i = 0; i < squads.size(); i++) {
		int s = squads[i];
		if (s >= 0 && s < (int)selected.size()) {
			selected[s] = 1;
		}
	}
}

static constexpr int MOTION_PART_STRIDE = 7;
// 任意三角形の番号は、旧来の正負の種類番号と別の範囲で送る。
static constexpr int MOTION_TRIANGLE_BASE = 1048576;
static constexpr int MOTION_TRIANGLES_PER_ROW = 256;
static constexpr int MAX_MOTION_TRIANGLES = 65536;

bool SpriteBatcher::set_motion_triangle_count(int count) {
	if (count < 0 || count > MAX_MOTION_TRIANGLES) {
		return false;
	}
	motion_triangle_count = count;
	return true;
}

void SpriteBatcher::set_motion_parts(const Dictionary &parts) {
	motion_parts.clear();
	motion_part_count = 0;
	const Array ids = parts.keys();
	for (int i = 0; i < ids.size(); i++) {
		const int unit = ids[i];
		const PackedFloat32Array items = parts[unit];
		if (items.is_empty() || items.size() % MOTION_PART_STRIDE != 0) {
			continue;
		}
		motion_part_count += items.size() / MOTION_PART_STRIDE;
		motion_parts.emplace(unit, items);
	}
}

int SpriteBatcher::capacity() const {
	size_t n = battle.is_valid() ? battle->core().units.size() : 0;
	return (int)(statics.size() + scenery.size() + n * 2 + motion_part_count + 16);
}

static const int MAX_FX = 600;

int SpriteBatcher::bar_capacity() const {
	size_t n = battle.is_valid() ? battle->core().units.size() : 0;
	return (int)(n * 2 + MAX_FX * 2 + 16);
}

// ユニットの体の真ん中あたりの画面の位置（攻撃の線の端）
void SpriteBatcher::body_xy(const vx::Unit &u, float &x, float &y) const {
	float gh = unit_ground(u);
	x = (u.pos.x - u.pos.y) * hw + off_x;
	y = (u.pos.x + u.pos.y) * hh - gh * step_px + off_y - (u.fly ? 14.0f : 0.0f);
	int ki = unit_kind[u.type * 2 + (u.team & 1)];
	if (ki >= 0) {
		y -= kinds[ki].h * 0.45f;
	}
}

void SpriteBatcher::consume_events() {
	if (battle.is_null()) {
		return;
	}
	const vx::Battle &b = battle->core();
	if (flash.size() != b.units.size()) {
		flash.resize(b.units.size(), 0.0f);
	}
	for (const vx::Event &e : b.events) {
		if (e.type == vx::EV_HAZARD) {
			if (e.b >= 0 && e.b < (int)flash.size()) {
				flash[e.b] = 0.12f;
			}
			continue;
		}
		if (e.type != vx::EV_HIT) {
			continue;
		}
		if (e.b >= 0 && e.b < (int)flash.size()) {
			flash[e.b] = 0.12f;
		}
		if ((e.flags & vx::HIT_IMPACT_ONLY) != 0 || (int)fx.size() >= MAX_FX) {
			continue;
		}
		Fx f;
		body_xy(b.units[e.a], f.ax, f.ay);
		body_xy(b.units[e.b], f.bx, f.by);
		f.ranged = (e.flags & 1) != 0;
		f.high = (e.flags & 2) != 0;
		f.ttl = f.ranged ? 0.25f : 0.12f;
		fx.push_back(f);
	}
}

// 太さ width の線を、向きのついた四角1つで描く
void SpriteBatcher::put_line(float *w, float ax, float ay, float bx, float by, float width, const float col[4]) const {
	float dx = bx - ax, dy = by - ay;
	float len = std::sqrt(dx * dx + dy * dy);
	if (len < 0.001f) {
		len = 0.001f;
	}
	float px = -dy / len * width, py = dx / len * width;   // 線に直角な向き（長さ = 太さ）
	w[0] = dx;
	w[1] = px;
	w[2] = 0.0f;
	w[3] = ax - px * 0.5f;
	w[4] = dy;
	w[5] = py;
	w[6] = 0.0f;
	w[7] = ay - py * 0.5f;
	w[8] = col[0];
	w[9] = col[1];
	w[10] = col[2];
	w[11] = col[3];
	w[12] = 0.0f;
	w[13] = 0.0f;
	w[14] = 0.0f;
	w[15] = 0.0f;
}

int SpriteBatcher::fill_minimap(RID mm, Vector2 origin, float k, float scale, Vector2 pad) {
	if (battle.is_null()) {
		return 0;
	}
	const vx::Battle &b = battle->core();
	if (mini_buf.size() != (int64_t)b.units.size() * FLOATS) {
		mini_buf.resize(b.units.size() * FLOATS);
	}
	float *w = mini_buf.ptrw();
	int count = 0;
	const Kind empty;
	for (const vx::Unit &u : b.units) {
		if (!u.alive || u.fixed) {
			continue;
		}
		float x = ((u.pos.x - u.pos.y) * k + origin.x) * scale + pad.x;
		float y = ((u.pos.x + u.pos.y) * k * 0.5f + origin.y) * scale + pad.y;
		float r = std::max(1.5f, u.radius * k * scale * 0.9f);
		float col[4];
		if (u.team == 0) {
			col[0] = 0.36f; col[1] = 0.61f; col[2] = 1.0f; col[3] = 1.0f;
		} else {
			col[0] = 1.0f; col[1] = 0.35f; col[2] = 0.31f; col[3] = 1.0f;
		}
		put(w + count * FLOATS, x - r, y - r * 0.6f, r * 2.0f, r * 1.2f, col, empty);
		count++;
	}
	RenderingServer *rs = RenderingServer::get_singleton();
	rs->multimesh_set_buffer(mm, mini_buf);
	rs->multimesh_set_visible_instances(mm, count);
	return count;
}

// ユニットの足元の高さ。橋の下（#49、lv 2）にいるときは橋の上の面ではなく下の面の高さ（平ら）
float SpriteBatcher::unit_ground(const vx::Unit &u) const {
	if (u.lv == 2 && battle.is_valid()) {
		const int h = battle->core().under_height_at(u.pos);
		if (h >= 0) return (float)h;
	}
	return ground_at(u.pos.x, u.pos.y);
}

// 橋の下の兵（lv 2）の見せ方（#49）。城壁・家の奥の兵と同じ「影絵」をそのまま使い、兵より手前の板の所だけを影絵にする：
//  ・影絵は「物より後に描かれ、画素ごとの奥行き（深度の絵）で物の方が手前」の所に出る（sprite_batch.gdshader の種類 0）。
//  ・下を通れる板は、深度の絵に画素ごとの奥行きで書かれている（battle_view.gd の draw_object_depth、object_depth.gdshader の
//    「板」の書き方）：その画素に見える板の上の面の地図の x + y。板の手前の横の面の所は、その面の奥行き。
//    そのため兵はふつうの兵と同じく自分の奥行き（x + y、余裕 0.5）で比べるだけで、兵より手前の板の所だけが影絵になり、
//    兵の横や奥の板・板の外（地面）にはみ出した所はふつうの色で描かれる。
//  ・描く順：兵は自分のマスの奥の角の少し前に置き、兵に掛かる板の絵（兵のマスか、それより手前か真横のマスを含み、
//    画面で兵の絵と重なる板）だけを兵の前へ回す。兵より手前の兵・木・橋の上の兵は今までどおり兵の後に描かれるので、
//    影絵が上に重ならない。
//  ・前へ回した板より後になった橋の上の兵（lv 1、今まではその板に足元を少し塗られていた）は、
//    その板より手前として比べる（足元が影絵にならず、ふつうの色で板の上に立つ）。
//  ・lv 2 の兵がいないとき（下を通れる橋の無い地図も）は、この関数は呼ばれず、何も変わらない。
void SpriteBatcher::sort_under(uint32_t ns, size_t first_unit) {
	const vx::Battle &b = battle->core();
	for (UnderUnit &uu : under_units_) {
		const vx::Unit &u = b.units[uu.unit];
		const int cx = (int)std::floor(u.pos.x), cy = (int)std::floor(u.pos.y);
		float r[4];
		unit_rect(uu.unit, r);
		// 兵の描く順：自分のマスの奥の角の1つ前（同じマスに立つ橋の上の兵より必ず先）
		const uint64_t cell = (uint64_t)std::max(0.0f, (float)(cx + cy) * 64.0f);
		const uint64_t q = cell > 0 ? cell - 1 : 0;
		bool covered = false;
		for (const UnderKey &k : under_keys_) {
			const UnderDeck &d = under_decks[k.deck];
			if (d.x1 < cx || d.y1 < cy) continue;   // 兵より奥にだけある板は、もともと兵より先に描かれる
			if (k.x1 <= r[0] || k.x0 >= r[2] || k.y1 <= r[1] || k.y0 >= r[3]) continue;   // 画面で重ならない
			covered = true;
			uint64_t &key = keys[k.pos];
			if ((key >> 24) > q) key = (q << 24) | (key & 0xFFFFFF);   // 板は兵より先に描く（同じ値なら動かない物が先）
		}
		uu.covered = covered;
		if (covered) {
			keys[uu.pos] = (q << 24) | (uint64_t)(ns + uu.unit);
			under_qs_.push_back(q);
		}
	}
	// 前へ回した板と、その板より後になった橋の上の兵（lv 1）で、画面で重なるもの
	under_lifts_.clear();
	for (const UnderKey &k : under_keys_) {
		const uint64_t now = keys[k.pos] >> 24;
		if (now == k.q) continue;   // 回していない板
		for (size_t n = first_unit; n < keys.size(); n++) {   // ユニットの分だけ（動かない物の後に並んでいる）
			const uint64_t key = keys[n];
			const uint32_t i = (uint32_t)(key & 0xFFFFFF);
			if (i < ns || b.units[i - ns].lv != 1) continue;
			const uint64_t uq = key >> 24;
			if (uq < now || uq >= k.q) continue;   // 前から板より後の兵・回した後も板より先の兵は変わらない
			float r[4];
			unit_rect(i - ns, r);
			if (k.x1 <= r[0] || k.x0 >= r[2] || k.y1 <= r[1] || k.y0 >= r[3]) continue;
			under_lifts_.push_back({ i - ns, under_decks[k.deck].value });
		}
	}
}

// 兵の前へ回した板は、どれも同じ描く順（兵のマスの奥の角の1つ前）になり、そのままでは物の並び（地図に置いた順）で描かれる。
// 幅の広い橋をいくつもの物で作ったとき、手前の板が奥の板より先に描かれて奥の板の横の面に塗られないよう、
// その順の中だけを元の描く順（奥から）に並べ直す。兵は板の後のまま。並べた後の keys に対して呼ぶ（板を回したときだけ）。
void SpriteBatcher::order_moved_decks(uint32_t ns) {
	std::sort(under_qs_.begin(), under_qs_.end());
	under_qs_.erase(std::unique(under_qs_.begin(), under_qs_.end()), under_qs_.end());
	under_orig_.assign(under_decks.size(), 0);
	for (const UnderKey &k : under_keys_) under_orig_[k.deck] = k.q;
	auto rank = [&](uint64_t key) -> uint64_t {
		const uint32_t i = (uint32_t)(key & 0xFFFFFF);
		if (i >= ns) return std::numeric_limits<uint64_t>::max();   // 兵（同じ順の兵は板の後）
		const int32_t d = i < under_of_static.size() ? under_of_static[i] : -1;
		return d >= 0 ? std::max(under_orig_[d], key >> 24) : (key >> 24);
	};
	for (uint64_t q : under_qs_) {
		auto lo = std::lower_bound(keys.begin(), keys.end(), q << 24);
		auto hi = std::lower_bound(lo, keys.end(), (q + 1) << 24);
		if (hi - lo < 3) continue;   // 板1枚と兵だけなら並びは変わらない
		std::sort(lo, hi, [&](uint64_t a, uint64_t c) {
			const uint64_t ra = rank(a), rc = rank(c);
			return ra != rc ? ra < rc : a < c;
		});
	}
}

// ユニットの絵が画面で占める四角。1枚の絵の大きさ（鏡写しの両方を含む）と、動きの部品の四角を合わせる（少し大きめでよい）
void SpriteBatcher::unit_rect(size_t ui, float r[4]) const {
	const vx::Unit &u = battle->core().units[ui];
	const float gx = px_[ui], footy = py_[ui] - (u.fly ? 14.0f : 0.0f);
	r[0] = r[2] = gx;
	r[1] = r[3] = footy;
	auto add = [&](float x, float y) {
		r[0] = std::min(r[0], x); r[2] = std::max(r[2], x);
		r[1] = std::min(r[1], y); r[3] = std::max(r[3], y);
	};
	const size_t index = (size_t)u.type * 2 + (u.team & 1);
	for (int ki : { index < unit_kind.size() ? unit_kind[index] : -1, index < stone_kind.size() ? stone_kind[index] : -1 }) {
		if (ki < 0 || ki >= (int)kinds.size()) continue;
		const Kind &k = kinds[ki];
		add(gx - k.fx, footy - k.fy);
		add(gx - k.fx + k.w, footy - k.fy + k.h);
		add(gx + k.fx - k.w, footy - k.fy);   // 鏡写し
		add(gx + k.fx, footy - k.fy + k.h);
	}
	auto motion = motion_parts.find((int)ui);
	if (motion == motion_parts.end()) return;
	const PackedFloat32Array &parts = motion->second;
	const float *p = parts.ptr();
	for (int j = 0; j + 6 < parts.size(); j += MOTION_PART_STRIDE) {
		float sx = 1.0f, sy = 1.0f;
		if (p[j] > -MOTION_TRIANGLE_BASE) {
			const int encoded = (int)p[j];
			if (encoded < -2 * (int)kinds.size() || encoded >= (int)kinds.size()) continue;
			const Kind &part = kinds[encoded < 0 ? (-encoded - 1) / 2 : encoded];
			sx = part.w;
			sy = part.h;
		}
		bool finite = true;
		for (int m = 1; m <= 6; m++) finite = finite && std::isfinite(p[j + m]);
		if (!finite) continue;
		const float ox = gx + p[j + 1], oy = footy + p[j + 2];
		const float ax = p[j + 3] * sx, ay = p[j + 4] * sx, bx = p[j + 5] * sy, by = p[j + 6] * sy;
		add(ox, oy);
		add(ox + ax, oy + ay);
		add(ox + bx, oy + by);
		add(ox + ax + bx, oy + ay + by);
	}
}

// 描画側（battle_view.gd の renderer.ground_at）と同じ計算：上の角と下の角を結ぶ線で2枚の三角形に分ける
float SpriteBatcher::ground_at(float cx, float cy) const {
	int x = (int)std::floor(cx), y = (int)std::floor(cy);
	if (x < 0 || y < 0 || x >= gw || y >= gh) {
		return 0.0f;
	}
	const float *hs = &corners[(y * gw + x) * 4];
	float u = cx - x, v = cy - y;
	if (u >= v) {
		return hs[0] + (hs[1] - hs[0]) * u + (hs[2] - hs[1]) * v;
	}
	return hs[0] + (hs[2] - hs[3]) * u + (hs[3] - hs[0]) * v;
}

// r = 奥行きの整数部分 / 255、g = 小数部分、b = (種類×4 + 陣営×2 + 光る) / 16、a = 余裕 / 4
// 種類：0 = ユニット（隠れた所は影絵）、1 = 飾り・オブジェクト（隠れた所は描かない）、2 = 足元の影
void SpriteBatcher::pack(float out[4], float depth, int kind_code, int team, bool lit, float margin) const {
	float d = depth + bias;
	float fl = std::floor(d);
	int code = kind_code * 4 + team * 2 + (lit ? 1 : 0);
	out[0] = fl / 255.0f;
	out[1] = d - fl;
	out[2] = ((float)code + 0.5f) / 16.0f;
	out[3] = std::clamp(margin / 4.0f, 0.0f, 1.0f);
}

// 四角1つ：形（x 方向の大きさ sx・y 方向の大きさ sy・左上 tx, ty）・色・アトラスの場所
void SpriteBatcher::put(float *w, float tx, float ty, float sx, float sy, const float col[4], const Kind &k) const {
	w[0] = sx;
	w[1] = 0.0f;
	w[2] = 0.0f;
	w[3] = tx;
	w[4] = 0.0f;
	w[5] = sy;
	w[6] = 0.0f;
	w[7] = ty;
	w[8] = col[0];
	w[9] = col[1];
	w[10] = col[2];
	w[11] = col[3];
	w[12] = k.u;
	w[13] = k.v;
	w[14] = k.uw;
	w[15] = k.vh;
}

// 絵の大きさと回転をインスタンスの二つの軸に書く。
void SpriteBatcher::put_static(float *w, const Static &s, const float col[4]) const {
	const Kind &k = kinds[s.kind];
	put(w, s.x, s.y, s.cos_scale * k.w, s.cos_scale * k.h, col, k);
	w[1] = -s.sin_scale * k.h;
	w[4] = s.sin_scale * k.w;
}

PackedInt32Array SpriteBatcher::update(Rect2 cull, float delta, RID sprites, RID bars) {
	PackedInt32Array result;
	result.resize(2);
	if (battle.is_null()) {
		return result;
	}
	const vx::Battle &b = battle->core();
	const size_t n = b.units.size();
	if (flash.size() != n) {
		flash.resize(n, 0.0f);
	}
	for (float &f : flash) {
		if (f > 0.0f) {
			f = std::max(0.0f, f - delta);
		}
	}
	const float cx0 = cull.position.x, cy0 = cull.position.y;
	const float cx1 = cx0 + cull.size.x, cy1 = cy0 + cull.size.y;
	const uint32_t fixed_count = (uint32_t)statics.size();
	const uint32_t ns = fixed_count + (scenery_visible ? (uint32_t)scenery.size() : 0);
	auto sprite_at = [&](uint32_t i) -> Static {
		if (i < fixed_count) return statics[i];
		const Scenery &s = scenery[i - fixed_count];
		Static p = projected(s, false, 0, ground_at(s.foot.x, s.foot.y));
		p.x += off_x;
		p.y += off_y;
		return p;
	};
	keys.clear();
	const bool track_under = !under_decks.empty();   // 下を通れる橋の板がある地図だけ（無ければ何もしない）
	under_keys_.clear();
	under_units_.clear();
	under_lifts_.clear();
	for (uint32_t i = 0; i < ns; i++) {
		const Static s = sprite_at(i);
		const Kind &k = kinds[s.kind];
		float ax = s.cos_scale * k.w, bx = -s.sin_scale * k.h;
		float ay = s.sin_scale * k.w, by = s.cos_scale * k.h;
		if (s.x + std::max(0.f, ax) + std::max(0.f, bx) < cx0 || s.x + std::min(0.f, ax) + std::min(0.f, bx) > cx1 ||
			s.y + std::max(0.f, ay) + std::max(0.f, by) < cy0 || s.y + std::min(0.f, ay) + std::min(0.f, by) > cy1) {
			continue;
		}
		float kd = std::max(0.0f, s.key > -1e29f ? s.key : s.depth);
		if (track_under && i < under_of_static.size() && under_of_static[i] >= 0) {
			under_keys_.push_back({ keys.size(), s.x + std::min(0.f, ax) + std::min(0.f, bx), s.y + std::min(0.f, ay) + std::min(0.f, by),
					s.x + std::max(0.f, ax) + std::max(0.f, bx), s.y + std::max(0.f, ay) + std::max(0.f, by), under_of_static[i],
					(uint64_t)(kd * 64.0f) });
		}
		keys.push_back(((uint64_t)(kd * 64.0f) << 24) | i);
	}
	const size_t first_unit = keys.size();
	// ユニットの足元の画面の位置はここで一度だけ計算して覚えておく（入れ物はメンバーの px_・py_ を使い回す）
	px_.resize(n);
	py_.resize(n);
	for (size_t i = 0; i < n; i++) {
		const vx::Unit &u = b.units[i];
		// 倒れる動きの部品が届いている間だけ、死亡したユニットも奥行き順に描く。
		if (!u.alive && motion_parts.find((int)i) == motion_parts.end()) {
			continue;
		}
		float gh = unit_ground(u);
		px_[i] = (u.pos.x - u.pos.y) * hw + off_x;
		py_[i] = (u.pos.x + u.pos.y) * hh - gh * step_px + off_y;
		if (px_[i] < cx0 - 64 || px_[i] > cx1 + 64 || py_[i] < cy0 - 32 || py_[i] > cy1 + 140) {
			continue;
		}
		if (u.fixed) {
			continue;   // 建物のユニットは絵を持たない（物の絵が表示される）。体力バーだけ出す
		}
		if (u.lv == 2 && track_under) {
			under_units_.push_back({ keys.size(), (uint32_t)i, false });   // 橋の下の兵（#49）。順と比べる奥行きは sort_under で決める
		}
		keys.push_back(((uint64_t)((u.pos.x + u.pos.y) * 64.0f) << 24) | (uint64_t)(ns + i));
	}
	under_qs_.clear();
	if (!under_units_.empty() && !under_keys_.empty()) {
		sort_under(ns, first_unit);
	}
	std::sort(keys.begin(), keys.end());
	if (!under_qs_.empty()) {
		order_moved_decks(ns);
	}

	// ---- 絵の四角 ----
	int cap = capacity();
	if (buf.size() < cap * FLOATS) {
		buf.resize(cap * FLOATS);
	}
	float *w = buf.ptrw();
	int count = 0;
	float col[4];
	const Kind empty;
	for (uint64_t key : keys) {
		uint32_t i = (uint32_t)(key & 0xFFFFFF);
		if (i < ns) {
			const Static s = sprite_at(i);
			// 動かない物では「陣営」の印を「網点で抜かない」の印に使う
			int keep = (s.kind >= 0 && s.kind < (int)no_reveal.size()) ? no_reveal[s.kind] : 0;
			pack(col, s.depth, 1, keep, false, s.margin);
			put_static(w + count * FLOATS, s, col);
			count++;
			continue;
		}
		size_t ui = i - ns;
		const vx::Unit &u = b.units[ui];
		float depth = u.pos.x + u.pos.y;
		float body_depth = depth;   // 絵の比べる奥行き（足元の影は depth のまま）
		bool under = false;
		for (const UnderLift &l : under_lifts_) {
			if (l.unit == ui) body_depth = std::max(body_depth, l.value + 0.01f - 0.5f);   // 余裕 0.5 を足して、その板の奥行きより手前
		}
		if (u.lv == 2) {
			for (const UnderUnit &uu : under_units_) {
				// 板が掛かる兵は足元の影を描かない（橋の下は暗い）。比べる奥行きはふつうの兵と同じ（板の奥行きは画素ごと）
				if (uu.unit == ui && uu.covered) {
					under = true;
					break;
				}
			}
		}
		int ki = unit_kind[u.type * 2 + (u.team & 1)];
		// 石化（原作どおり、石の絵を体の大きさに伸ばして描く）：差し替えの絵があれば、動きの部品も鏡写しもやめて1枚だけ描く。
		bool stoned = false;
		const size_t stone_index = (size_t)u.type * 2 + (u.team & 1);
		if (u.alive && stone_index < stone_kind.size() && stone_kind[stone_index] >= 0 &&
				u.vt_status[vx::VT_ST_STONE] < 0.0f) {
			ki = stone_kind[stone_index];
			stoned = true;
		}
		const Kind &k = ki >= 0 ? kinds[ki] : empty;
		float gx = px_[ui], gy = py_[ui];
		// 足元の影（戦場で占める広さに合わせただ円）
		if (u.alive && shadow_kind >= 0 && !under) {
			const Kind &sk = kinds[shadow_kind];
			float sw = u.radius * hw * 2.0f * 1.41f;
			float sh = u.radius * hh * 2.0f * 1.41f;
			pack(col, depth, 2, u.team & 1, false, 0.5f + u.radius);
			put(w + count * FLOATS, gx - sw * 0.5f, gy - sh * 0.5f, sw, sh, col, sk);
			count++;
		}
		float footy = gy - (u.fly ? 14.0f : 0.0f);
		auto motion = motion_parts.find((int)ui);
		if (!stoned && motion != motion_parts.end()) {
			pack(col, body_depth, 0, u.team & 1, u.alive && flash[ui] > 0.0f, 0.5f);
			const PackedFloat32Array &parts = motion->second;
			const float *p = parts.ptr();
			for (int j = 0; j < parts.size(); j += MOTION_PART_STRIDE) {
				// 任意の三角形は原点と二辺、アトラス上の UV は別の表の番号で渡す。
				const float code = p[j];
				if (code <= -MOTION_TRIANGLE_BASE) {
					if (code < -(MOTION_TRIANGLE_BASE + motion_triangle_count - 1)) {
						continue;
					}
					const int face = -(int)code - MOTION_TRIANGLE_BASE;
					if (code != (float)(-MOTION_TRIANGLE_BASE - face)
							|| !std::isfinite(p[j + 1]) || !std::isfinite(p[j + 2])
							|| !std::isfinite(p[j + 3]) || !std::isfinite(p[j + 4])
							|| !std::isfinite(p[j + 5]) || !std::isfinite(p[j + 6])) {
						continue;
					}
					float *record = w + count * FLOATS;
					put(record, gx + p[j + 1], footy + p[j + 2], p[j + 3], p[j + 6], col, Kind{});
					record[1] = p[j + 5];
					record[4] = p[j + 4];
					record[12] = (float)(face % MOTION_TRIANGLES_PER_ROW);
					record[13] = (float)(face / MOTION_TRIANGLES_PER_ROW);
					record[14] = -1.0f;
					record[15] = -1.0f;
					count++;
					continue;
				}
				// 旧来の負の番号は、四角を対角線で割った左右どちらかの三角形。
				const int encoded = (int)code;
				if (encoded < -2 * (int)kinds.size() || encoded >= (int)kinds.size()) {
					continue;
				}
				const int triangle = encoded < 0 ? 1 + (-encoded - 1) % 2 : 0;
				const int kind = encoded < 0 ? (-encoded - 1) / 2 : encoded;
				if (triangle != 0 && (kinds[kind].uw <= 0 || kinds[kind].vh <= 0)) {
					continue;
				}
				const Kind &part = kinds[kind];
				float *record = w + count * FLOATS;
				put(record, gx + p[j + 1], footy + p[j + 2], p[j + 3] * part.w,
						p[j + 6] * part.h, col, part);
				record[1] = p[j + 5] * part.h;
				record[4] = p[j + 4] * part.w;
				if (triangle != 0) {
					// アトラスの幅か高さの符号で、シェーダーに描く三角形を伝える。
					record[13 + triangle] = -record[13 + triangle];
				}
				count++;
			}
			continue;
		}
		float tlx = gx - k.fx;
		float tly = footy - k.fy;
		pack(col, body_depth, 0, u.team & 1, flash[ui] > 0.0f, 0.5f);
		// 画面上で左向きなら、足元を通る縦の線で鏡に映す（横の大きさをマイナスにして、左上をずらす）
		if (!stoned && u.sprite_mirrored()) {
			put(w + count * FLOATS, 2.0f * gx - tlx, tly, -k.w, k.h, col, k);
		} else {
			put(w + count * FLOATS, tlx, tly, k.w, k.h, col, k);
		}
		count++;
	}
	RenderingServer *rs = RenderingServer::get_singleton();
	rs->multimesh_set_buffer(sprites, buf);
	rs->multimesh_set_visible_instances(sprites, count);

	// ---- 体力バー：減ったユニットと、選んだ部隊だけ ----
	int bcap = bar_capacity();
	if (bar_buf.size() < bcap * FLOATS) {
		bar_buf.resize(bcap * FLOATS);
	}
	float *bw_ptr = bar_buf.ptrw();
	int bars_n = 0;
	for (size_t i = 0; i < n && bars_n + 2 <= bcap; i++) {
		const vx::Unit &u = b.units[i];
		if (!u.alive) {
			continue;
		}
		bool sel = u.squad >= 0 && u.squad < (int)selected.size() && selected[u.squad];
		if (u.hp >= u.max_hp && !sel && !all_bars) {
			continue;
		}
		if (px_[i] < cx0 || px_[i] > cx1 || py_[i] < cy0 || py_[i] > cy1 + 120) {
			continue;
		}
		int ki = unit_kind[u.type * 2 + (u.team & 1)];
		const Kind &k = ki >= 0 ? kinds[ki] : empty;
		float footy = py_[i] - (u.fly ? 14.0f : 0.0f);
		float top = footy - k.fy - 4.0f;
		float bw = std::max(12.0f, k.w * 0.6f);
		float left = px_[i] - bw * 0.5f;
		float ratio = std::clamp(u.hp / u.max_hp, 0.0f, 1.0f);
		float back[4] = { 0.0f, 0.0f, 0.0f, 0.6f };
		put(bw_ptr + bars_n * FLOATS, left, top, bw, 2.0f, back, empty);
		bars_n++;
		float fill[4];
		if (ratio > 0.4f) {
			fill[0] = 0.37f; fill[1] = 0.88f; fill[2] = 0.37f; fill[3] = 1.0f;
		} else {
			fill[0] = 0.88f; fill[1] = 0.75f; fill[2] = 0.25f; fill[3] = 1.0f;
		}
		put(bw_ptr + bars_n * FLOATS, left, top, bw * ratio, 2.0f, fill, empty);
		bars_n++;
	}
	// 攻撃の線（近接はまっすぐ、飛び道具は山なり）
	size_t keep = 0;
	for (size_t i = 0; i < fx.size(); i++) {
		Fx &f = fx[i];
		f.ttl -= delta;
		if (f.ttl <= 0.0f) {
			continue;
		}
		fx[keep++] = f;
		if (bars_n + 2 > bcap || f.bx < cx0 || f.bx > cx1 || f.by < cy0 || f.by > cy1) {
			continue;
		}
		float col[4] = { 1.0f, 1.0f, f.high ? 0.6f : 1.0f, 0.85f };
		if (f.ranged) {
			float mx = (f.ax + f.bx) * 0.5f, my = (f.ay + f.by) * 0.5f - 18.0f;
			put_line(bw_ptr + bars_n * FLOATS, f.ax, f.ay, mx, my, 1.0f, col);
			bars_n++;
			put_line(bw_ptr + bars_n * FLOATS, mx, my, f.bx, f.by, 1.0f, col);
			bars_n++;
		} else {
			put_line(bw_ptr + bars_n * FLOATS, f.ax, f.ay, f.bx, f.by, 2.0f, col);
			bars_n++;
		}
	}
	fx.resize(keep);
	rs->multimesh_set_buffer(bars, bar_buf);
	rs->multimesh_set_visible_instances(bars, bars_n);
	result.set(0, count);
	result.set(1, bars_n);
	return result;
}
