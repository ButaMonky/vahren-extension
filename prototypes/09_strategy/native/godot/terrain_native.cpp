#include "terrain_native.h"
#include "shot_batch.h"
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <cstring>

#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <algorithm>
#include <vector>
#include <cmath>
#include <godot_cpp/templates/sort_array.hpp>
using namespace godot;

// 浮いた弾の影だけが続く先頭区間を元の順で処理。地面に描く画像や未確定の部品で止める。
int TerrainNative::draw_shadow_run(const RID &item, const PackedInt32Array &rows, const PackedFloat32Array &shots,
			const PackedFloat32Array &looks, const Dictionary &styles, Vector2 off, Vector3 scale, Rect2 cull, double minimum) const {
	if (!item.is_valid()) return 0;
	auto *rs = RenderingServer::get_singleton();
	const int32_t *ids = rows.ptr();
	const float *data = shots.ptr(), *appearance = looks.ptr();
	int last = -1;
	double ring = 0.0;
	bool transformed = false;
	int n = 0;
	for (; n < rows.size(); ++n) {
		const int i = ids[n];
		if (i < 0 || i >= shots.size()/8 || i >= looks.size()/4) break;
		const float *v = data + size_t(i)*8;
		const float *a = appearance + size_t(i)*4;
		if (!(v[0] >= 0 && v[0] < 2147483648.0f && a[0] > minimum)) break;
		const int part = int(v[0]);
		if (last != part) {
			const Variant value = styles.get(part, Variant());
			if (value.get_type() != Variant::DICTIONARY) break;
			const Dictionary style = value;
			if (bool(style.get("ground", true)) ||
					(bool(style.get("ground_layer", true)) && !bool(style.get("bright", false)))) break;
			if (!style.has("ring_radius")) break;
			ring = double(style["ring_radius"]);
			last = part;
		}
		// ground_at は floor 後に int に変換する。非数・範囲外ならここで止める。
		if (!(v[1] >= -2147483648.0f && v[1] < 2147483648.0f &&
				v[2] >= -2147483648.0f && v[2] < 2147483648.0f)) break;
		const double x = v[1], y = v[2], h = ground_at(v[1], v[2]);
		const Vector2 foot = Vector2((x-y)*scale.x, (x+y)*scale.y - h*scale.z) + off;
		const double reach = std::max(std::abs(double(v[5])), std::abs(double(v[6]))) * 0.5;
		if (!cull.grow(48.0 + a[0] + reach + ring).has_point(foot)) continue;
		const double alpha = std::clamp(a[1]/255.0, 0.0, 1.0);
		const double radius = std::clamp(std::max(v[5],v[6])*0.4, 3.0, 24.0);
		rs->canvas_item_add_set_transform(item, Transform2D(Vector2(1,0), Vector2(0,0.5), foot));
		rs->canvas_item_add_circle(item, Vector2(), radius, Color(0,0,0,0.28*alpha));
		transformed = true;
	}
	if (transformed) rs->canvas_item_add_set_transform(item, Transform2D());
	return n;
}



// 8項目ごとの並びを検査してから送る。失敗時は呼び出し元が従来の描画を行う。
int TerrainNative::draw_image_run(const RID &item, const Array &images) const {
	if (!item.is_valid() || images.size() % 8) return -1;
	const Variant::Type types[] = {Variant::RID, Variant::RECT2, Variant::VECTOR2, Variant::VECTOR2,
			Variant::FLOAT, Variant::COLOR, Variant::BOOL, Variant::OBJECT};
	for (int i = 0; i < images.size(); ++i) if (images[i].get_type() != types[i % 8]) return -1;
	for (int i = 0; i < images.size(); i += 8) {
		const Rect2 src = images[i+1];
		if (!RID(images[i]).is_valid() || !src.position.is_finite() || !src.size.is_finite() ||
				!Vector2(images[i+2]).is_finite() || !Vector2(images[i+3]).is_finite() ||
				!std::isfinite(double(images[i+4]))) return -1;
	}
	ShotBatch batch(item, &shot_gpu);
	for (int i = 0; i < images.size(); i += 8)
	{
		if (Rect2(images[i+1]).get_area() > 0) shot_gpu.remember(images[i+7]);
		batch.append(images[i], images[i+1], images[i+2], images[i+3], images[i+4], images[i+5], images[i+6]);
	}
	return batch.flush();
}

// Godot Image::fix_alpha_edges の探索範囲と同距離時の順序を保つ。
// 各行で最も近い不透明側の点を求め、縦9行の候補だけで最終位置を決める。
static bool extend_sprite_edges(const Ref<Image> &image) {
	if (image.is_null() || image->is_empty() || image->get_format() != Image::FORMAT_RGBA8 || image->has_mipmaps()) return false;
	const int w = image->get_width(), h = image->get_height();
	const int64_t area = int64_t(w) * h;
	if (area < 256 || area > 4194304) return false;
	PackedByteArray data = image->get_data();
	if (data.size() != area * 4) return false;
	uint8_t *pixels = data.ptrw();
	std::vector<int8_t> dx(area, 9);
	for (int row = 0; row < area; row += w) {
		int last = -5;
		for (int x = 0; x < w; ++x) {
			const int i = row + x;
			if (pixels[i * 4 + 3] >= 20) last = x;
			if (x - last <= 4) dx[i] = int8_t(last - x);
		}
		int next = w + 4;
		for (int x = w - 1; x >= 0; --x) {
			const int i = row + x;
			if (dx[i] == 0) next = x;
			else if (next - x <= 4 && next - x < std::abs(int(dx[i]))) dx[i] = int8_t(next - x);
		}
	}
	for (int y = 0; y < h; ++y) {
		const int lo = std::max(-4, -y), hi = std::min(4, h - y - 1);
		for (int x = 0; x < w; ++x) {
			const int i = y * w + x;
			if (!dx[i]) continue;
			int best = 33, source = -1;
			for (int dy = lo; dy <= hi; ++dy) {
				const int j = i + dy * w, d = dx[j];
				const int distance = dy * dy + d * d;
				if (distance < best) {
					best = distance;
					source = j + d;
				}
			}
			// 読み元は常に不透明側で、書き込み先とは重ならない。
			if (source >= 0) {
				for (int c = 0; c < 3; ++c) pixels[i * 4 + c] = pixels[source * 4 + c];
			}
		}
	}
	image->set_data(w, h, false, Image::FORMAT_RGBA8, data);
	return true;
}

void TerrainNative::_bind_methods() {
	ClassDB::bind_static_method("TerrainNative", D_METHOD("extend_sprite_edges", "image"), &extend_sprite_edges);
	ClassDB::bind_static_method("TerrainNative",D_METHOD("shot_coverage","image"), &ShotGpu::coverage);
	ClassDB::bind_static_method("TerrainNative",D_METHOD("shot_alpha_bits","image"), &ShotGpu::alpha_bits);
	ClassDB::bind_static_method("TerrainNative",D_METHOD("shot_frame_coverage","bits","size","frame"), &ShotGpu::frame_coverage);
	ClassDB::bind_method(D_METHOD("begin_gpu_images","item","enabled"), &TerrainNative::begin_gpu_images);
	ClassDB::bind_method(D_METHOD("gpu_texture","texture"), &TerrainNative::gpu_texture);
	ClassDB::bind_method(D_METHOD("gpu_image_stats"), &TerrainNative::gpu_image_stats);
	ClassDB::bind_method(D_METHOD("draw_shadow_run", "item", "rows", "shots", "looks", "styles", "off", "scale", "cull", "minimum"), &TerrainNative::draw_shadow_run);
	ClassDB::bind_method(D_METHOD("draw_image_run", "item", "images"), &TerrainNative::draw_image_run);
	ClassDB::bind_method(D_METHOD("floor_opaque", "image"), &TerrainNative::floor_opaque);
	ClassDB::bind_method(D_METHOD("decal_block", "cells", "width", "rect", "lookup"), &TerrainNative::decal_block);
	ClassDB::bind_method(D_METHOD("setup", "w", "h", "tw", "th", "px", "climb", "ring", "heights", "layers", "edge", "liquid", "tiles"), &TerrainNative::setup);
	ClassDB::bind_method(D_METHOD("update_cells", "cells", "heights", "layers", "edge"), &TerrainNative::update_cells);
	ClassDB::bind_method(D_METHOD("take_dirty_chunks"), &TerrainNative::take_dirty_chunks);
	ClassDB::bind_method(D_METHOD("chunk_data", "kind", "k"), &TerrainNative::chunk_data);
	ClassDB::bind_method(D_METHOD("chunk_size"), &TerrainNative::chunk_size);
	ClassDB::bind_method(D_METHOD("chunk_count"), &TerrainNative::chunk_count);
	ClassDB::bind_method(D_METHOD("tex_base"), &TerrainNative::tex_base);
	ClassDB::bind_method(D_METHOD("set_faces", "cells", "sides", "lips"), &TerrainNative::set_faces);
	ClassDB::bind_method(D_METHOD("set_shore_art", "cells", "layers", "redraw"), &TerrainNative::set_shore_art);
	ClassDB::bind_method(D_METHOD("set_textures", "rids"), &TerrainNative::set_textures);
	ClassDB::bind_method(D_METHOD("corners", "x", "y"), &TerrainNative::corners);
	ClassDB::bind_method(D_METHOD("walk_corners_rect", "r", "size", "levels", "added"), &TerrainNative::walk_corners_rect);
	ClassDB::bind_method(D_METHOD("corners_rect", "r"), &TerrainNative::corners_rect);
	ClassDB::bind_method(D_METHOD("compact_dense", "rows", "shots", "looks", "frames", "families", "waves", "off", "scale"), &TerrainNative::compact_dense);
	ClassDB::bind_method(D_METHOD("ground_at", "cx", "cy"), &TerrainNative::ground_at);
	ClassDB::bind_method(D_METHOD("ordered_depth_items", "items"), &TerrainNative::ordered_depth_items);
	ClassDB::bind_method(D_METHOD("screen_rect", "r", "off"), &TerrainNative::screen_rect);
	ClassDB::bind_method(D_METHOD("waterfalls", "r", "off"), &TerrainNative::waterfalls);
	ClassDB::bind_method(D_METHOD("draw_all", "item", "off", "depth"), &TerrainNative::draw_all);
	ClassDB::bind_method(D_METHOD("draw_rect", "item", "rect", "off", "depth"), &TerrainNative::draw_rect);
}

void TerrainNative::setup(int w, int h, int tw, int th, float px, int climb, int ring, const PackedInt32Array &heights,
		const PackedInt32Array &layers, const PackedByteArray &edge, const PackedByteArray &liquid, const Array &tiles) {
	int n = w * h;
	std::vector<int> hs(n), ls(n);
	std::vector<uint8_t> es(n), lq(liquid.size());
	for (int i = 0; i < n; i++) {
		hs[i] = heights[i];
		ls[i] = layers[i];
		es[i] = edge[i];
	}
	for (int i = 0; i < liquid.size(); i++) {
		lq[i] = liquid[i];
	}
	std::vector<std::vector<uint8_t>> ts(tiles.size());
	for (int i = 0; i < tiles.size(); i++) {
		PackedByteArray b = tiles[i];
		ts[i].assign(b.ptr(), b.ptr() + b.size());
	}
	ground_size = Vector2i(w, h);
	mesh.setup(w, h, tw, th, px, climb, ring, hs, ls, es, lq, ts);
}

Rect2i TerrainNative::update_cells(const PackedInt32Array &cells, const PackedInt32Array &heights, const PackedInt32Array &layers,
		const PackedByteArray &edge) {
	int n = cells.size();
	std::vector<int> cs(n), hs(n), ls(n);
	std::vector<uint8_t> es(n);
	for (int i = 0; i < n; i++) {
		cs[i] = cells[i];
		hs[i] = heights[i];
		ls[i] = layers[i];
		es[i] = edge[i];
	}
	vx::IRect r = mesh.update_cells(cs, hs, ls, es);
	return Rect2i(r.x, r.y, r.w, r.h);
}

PackedInt32Array TerrainNative::take_dirty_chunks() {
	PackedInt32Array out;
	for (int k : mesh.take_dirty_chunks()) {
		out.push_back(k);
	}
	return out;
}

PackedByteArray TerrainNative::chunk_data(int kind, int k) const {
	const std::vector<uint8_t> &src = mesh.chunk_pixels(kind, k);
	PackedByteArray out;
	out.resize((int64_t)src.size());
	memcpy(out.ptrw(), src.data(), src.size());
	return out;
}

Dictionary TerrainNative::tex_base() const {
	Dictionary d;
	d["atlas"] = mesh.TEX_ATLAS;
	d["shore"] = mesh.TEX_SHORE;
	d["smask"] = mesh.TEX_SMASK;
	d["liquid"] = mesh.TEX_LIQUID;
	d["cliff"] = mesh.TEX_CLIFF;
	return d;
}

void TerrainNative::set_faces(const PackedInt32Array &cells, const PackedInt32Array &sides, const PackedInt32Array &lips) {
	ERR_FAIL_COND(cells.size() != sides.size() || cells.size() != lips.size());
	for (int i = 0; i < cells.size(); i++) mesh.set_face(cells[i], sides[i], lips[i]);
}

void TerrainNative::set_textures(const Array &rids) {
	textures.resize(rids.size());
	for (int i = 0; i < rids.size(); i++) {
		textures[i] = rids[i];
	}
}

// 元の地形の種類とは別に、岸に見せる素材の番号を渡す。
void TerrainNative::set_shore_art(const PackedInt32Array &cells, const PackedInt32Array &layers, bool redraw) {
	ERR_FAIL_COND(cells.size() != layers.size());
	mesh.set_shore_art(cells.ptr(),layers.ptr(),cells.size(),redraw);
}

PackedFloat32Array TerrainNative::corners(int x, int y) const {
	float c[4];
	mesh.corners(x, y, c);
	PackedFloat32Array out;
	out.resize(4);
	for (int k = 0; k < 4; k++) {
		out.set(k, c[k]);
	}
	return out;
}

// 地形と足場を一度に読む。高さと上乗せは整数のまま加算し、最後に頂点の精度に変換する。
// 範囲の検査で終端の加算を避け、巨大な入力でも地図外を参照しない。
PackedFloat32Array TerrainNative::walk_corners_rect(const Rect2i &r, Vector2i size, const PackedInt32Array &levels, const PackedInt32Array &added) const {
	const int w = size.x, h = size.y;
	const int64_t count = int64_t(w) * h;
	if (size != ground_size || w <= 0 || h <= 0 || count > INT32_MAX / 4 ||
			count != levels.size() || count != added.size() ||
			r.position.x < 0 || r.position.y < 0 || r.size.x <= 0 || r.size.y <= 0 ||
			r.size.x > w - r.position.x || r.size.y > h - r.position.y) return {};
	PackedFloat32Array out;
	if (out.resize(int64_t(r.size.x) * r.size.y * 4) != OK) return {};
	float *dst = out.ptrw();
	const int32_t *height = levels.ptr(), *extra = added.ptr();
	for (int y = r.position.y; y < r.position.y + r.size.y; ++y) {
		for (int x = r.position.x; x < r.position.x + r.size.x; ++x) {
			const int i = y * w + x;
			if (extra[i] > 0) {
				const float top = static_cast<float>(int64_t(height[i]) + extra[i]);
				for (int j = 0; j < 4; ++j) dst[j] = top;
			} else {
				mesh.corners(x, y, dst);
			}
			dst += 4;
		}
	}
	return out;
}

PackedFloat32Array TerrainNative::corners_rect(const Rect2i &r) const {
	PackedFloat32Array out;
	out.resize((int64_t)r.size.x * r.size.y * 4);
	float *w = out.ptrw();
	int k = 0;
	for (int y = r.position.y; y < r.position.y + r.size.y; y++) {
		for (int x = r.position.x; x < r.position.x + r.size.x; x++) {
			mesh.corners(x, y, w + k);
			k += 4;
		}
	}
	return out;
}

// Godot 4.7.2 の sort_custom と同じ比較・並べ替え。等深度に別の優先順位を足さない。
// 行全体を交換せず、比較に使う奥行きと参照元の番号だけを並べる。
Array TerrainNative::ordered_depth_items(const Array &items) const {
	struct Entry {
		double depth;
		int64_t index;
		bool operator<(const Entry &other) const { return depth < other.depth; }
	};
	const int64_t count = items.size();
	std::vector<Entry> order;
	order.reserve(count);
	for (int64_t i = 0; i < count; ++i) {
		if (items[i].get_type() != Variant::ARRAY) return {};
		const Array row = items[i];
		if (row.is_empty() || row[0].get_type() != Variant::FLOAT) return {};
		const double depth = row[0];
		if (!std::isfinite(depth)) return {};
		order.push_back({depth, i});
	}
	godot::SortArray<Entry>().sort(order.data(), count);
	Array sorted;
	if (sorted.resize(count) != OK) return {};
	for (int64_t i = 0; i < count; ++i) sorted[i] = items[order[i].index];
	return sorted;
}

Rect2 TerrainNative::screen_rect(const Rect2i &r, Vector2 off) const {
	float o[4];
	mesh.screen_rect(vx::IRect{ r.position.x, r.position.y, r.size.x, r.size.y }, off.x, off.y, o);
	return Rect2(o[0], o[1], o[2], o[3]);
}

Array TerrainNative::waterfalls(const Rect2i &r, Vector2 off) const {
	Array out;
	for (const vx::Waterfall &w : mesh.waterfalls(vx::IRect{ r.position.x, r.position.y, r.size.x, r.size.y }, off.x, off.y)) {
		Dictionary d;
		PackedVector2Array pts;
		for (int k = 0; k < 4; k++) {
			pts.push_back(Vector2(w.pts[k * 2], w.pts[k * 2 + 1]));
		}
		d["pts"] = pts;
		d["x"] = w.x;
		d["y"] = w.y;
		d["shade"] = w.shade;
		d["layer"] = w.layer;
		d["da"] = w.da;
		d["db"] = w.db;
		out.push_back(d);
	}
	return out;
}

void TerrainNative::submit(const RID &item, const std::vector<vx::DrawBatch> &batches) const {
	RenderingServer *rs = RenderingServer::get_singleton();
	for (const vx::DrawBatch &b : batches) {
		int n = (int)b.pos.size() / 2;
		if (n == 0) {
			continue;
		}
		ERR_FAIL_COND(n % 4 != 0);
		PackedInt32Array idx;
		PackedVector2Array pts, uvs;
		PackedColorArray cols;
		idx.resize(n / 4 * 6);
		pts.resize(n);
		uvs.resize(n);
		cols.resize(n);
		int32_t *ip = idx.ptrw();
		for (int i = 0, k = 0; i < n; i += 4, k += 6) {
			ip[k] = i;
			ip[k + 1] = i + 1;
			ip[k + 2] = i + 2;
			ip[k + 3] = i;
			ip[k + 4] = i + 2;
			ip[k + 5] = i + 3;
		}
		Vector2 *pp = pts.ptrw();
		Vector2 *up = uvs.ptrw();
		Color *cp = cols.ptrw();
		for (int i = 0; i < n; i++) {
			pp[i] = Vector2(b.pos[i * 2], b.pos[i * 2 + 1]);
			up[i] = Vector2(b.uv[i * 2], b.uv[i * 2 + 1]);
			cp[i] = Color(b.col[i * 4], b.col[i * 4 + 1], b.col[i * 4 + 2], b.col[i * 4 + 3]);
		}
		RID tex = (b.tex > 0 && b.tex < (int)textures.size()) ? textures[b.tex] : RID();
		rs->canvas_item_add_triangle_array(item, idx, pts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), tex);
	}
}

void TerrainNative::draw_all(const RID &item, Vector2 off, bool depth) const {
	std::vector<vx::DrawBatch> batches;
	mesh.emit_all(off.x, off.y, depth, batches);
	submit(item, batches);
}

void TerrainNative::draw_rect(const RID &item, const Rect2 &rect, Vector2 off, bool depth) const {
	std::vector<vx::DrawBatch> batches;
	mesh.emit_rect(rect.position.x, rect.position.y, rect.size.x, rect.size.y, off.x, off.y, depth, batches, true);
	submit(item, batches);
}

bool TerrainNative::floor_opaque(const Ref<Image> &image) const {
	if (image.is_null() || image->get_format() != Image::FORMAT_RGBA8) {
		return false;
	}
	const int64_t count = (int64_t)image->get_width() * image->get_height();
	const uint8_t *p = image->ptr();
	for (int64_t i = 0; i < count; i++) {
		if (p[i * 4 + 3] != 255) {
			return false;
		}
	}
	return true;
}

// 不透明な床一枚だけのマスを区画の画素列へ直接転写。ほかは従来の重ね順で合成する。
Array TerrainNative::decal_block(const Dictionary &cells, int width, Rect2i rect, const Callable &lookup) const {
	const int w = rect.size.x, h = rect.size.y;
	if (w <= 0 || h <= 0 || w > 64 || h > 64 || width <= 0 || !lookup.is_valid()) return Array();
	PackedByteArray bytes;
	bytes.resize(w * h * 32 * 16 * 4);
	bytes.fill(0);
	uint8_t *out = bytes.ptrw();
	PackedInt32Array missing;
	Variant prev;
	Ref<Image> top;
	int64_t ox = 0, oy = 0;
	const StringName xkey("x"), ykey("y");
	for (int y = 0; y < h; ++y) {
		for (int x = 0; x < w; ++x) {
			const int64_t cx = int64_t(rect.position.x) + x, cy = int64_t(rect.position.y) + y;
			const Variant row = cells.get(cy * width + cx, Variant());
			if (row.get_type() != Variant::ARRAY || Array(row).size() != 1) {
				missing.append(y*w+x);
				continue;
			}
			const Variant ob = Array(row)[0];
			if (ob.get_type() != Variant::DICTIONARY) return Array();
			if (!UtilityFunctions::is_same(prev, ob)) {
				prev = ob;
				Dictionary item = ob;
				ox = int(item.get(xkey, 0));
				oy = int(item.get(ykey, 0));
				Ref<Image> image = lookup.call(ob);
				top = image;
			}
			const int64_t sx = (cx-ox)*16, sy = (cy-oy)*16;
			if (top.is_null() || top->get_format() != Image::FORMAT_RGBA8 || sx < 0 || sy < 0 ||
					sx+16 > top->get_width() || sy+16 > top->get_height()) {
				missing.append(y*w+x);
				continue;
			}
			const int stride = top->get_width();
			const uint8_t *in = top->ptr() + (sy*stride+sx)*4;
			// terrain_blend の画素中心 (x+.5,y+.5) と同じ逆投影。分母64で丸め誤差を避ける。
			for (int py=0; py<16; ++py) {
				uint8_t *dst = out + ((y*16+py)*w*32+x*32)*4;
				for (int px=0; px<32; ++px) {
					const int u = 2*px+4*py-29, v = 4*py-2*px+33;
					if (u >= 0 && v >= 0 && u < 64 && v < 64)
						memcpy(dst+px*4, in+((v/4)*stride+u/4)*4, 4);
				}
			}
		}
	}
	Array result;
	result.append(Image::create_from_data(w*32,h*16,false,Image::FORMAT_RGBA8,bytes));
	result.append(missing);
	return result;
}
