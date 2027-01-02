#pragma once

#include <godot_cpp/classes/array_mesh.hpp>
#include <godot_cpp/classes/geometry2d.hpp>
#include <godot_cpp/classes/canvas_texture.hpp>
#include <godot_cpp/classes/image_texture.hpp>
#include <godot_cpp/classes/multi_mesh.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <unordered_map>
#include <vector>
#include <algorithm>

namespace godot {
// 線形補間の一枚絵。アルファ0の区画だけを落とす。画像や戦闘状態は書き換えない。
class ShotGpu {
	struct Shape {
		Ref<CanvasTexture> tex;
		Ref<ArrayMesh> mesh;
		float fraction = 1;
		bool checked = false;
	};
	struct Pass {
		std::vector<Ref<MultiMesh>> pool;
		int used = 0;
	};
	std::unordered_map<uint64_t, Shape> shapes;
	std::unordered_map<uint64_t, Pass> passes;
	RID active;
	double count = 0, area = 0, saved = 0;
	static void build(Shape &s) {
		s.checked = true;
		Ref<Texture2D> source = s.tex->get_diffuse_texture();
		if (source.is_null()) return;
		const int w = source->get_width(), h = source->get_height();
		if (w < 1 || h < 1 || w > 512 || h > 512) return;
		PackedByteArray tiles;
		if (source->has_meta("_shot_tiles") && (Object::cast_to<ImageTexture>(source.ptr()) || source->has_meta("_shot_frame_copy"))) {
			tiles = source->get_meta("_shot_tiles");
		} else if (source->has_meta("_shot_frame_copy") && source->is_class("Texture2DRD")) {
			// 一括描画の面積条件を初めて超えたコマだけを調べる。連番全体は読み戻さない。
			// CPUに残すのは以前と同じ透明区画の印だけ。別パスでも同じ印を使う。
			const Ref<Image> part = source->get_image();
			if (part.is_null() || part->get_width()!=w || part->get_height()!=h) return;
			tiles = coverage(part);
			source->set_meta("_shot_tiles",tiles);
		} else return;
		int tile = 0, covered = 0;
		PackedVector2Array points, uv;
		PackedInt32Array indices;
		const int dx = std::max(1,(w+11)/12), dy = std::max(1,(h+11)/12);
		PackedVector2Array corners;
		for (int y=0; y<h; y+=dy) for (int x=0; x<w; x+=dx) {
			const int right = std::min(x+dx,w), bottom = std::min(y+dy,h);
			if (tile >= tiles.size()) return;
			if (!tiles[tile++]) continue;
			covered += (right-x)*(bottom-y);
			corners.push_back(Vector2(x,y));
			corners.push_back(Vector2(right,y));
			corners.push_back(Vector2(right,bottom));
			corners.push_back(Vector2(x,bottom));
		}
		if (corners.is_empty()) return;
		// 不透明な区画をすべて囲む凸包を使い、区画ごとの三角形や継ぎ目をなくす。
		auto hull = Geometry2D::get_singleton()->convex_hull(corners);
		if (hull.size() < 4) return;
		float twice_area = 0;
		for (int i=0; i+1<hull.size(); ++i) {
			twice_area += hull[i].cross(hull[i+1]);
			Vector2 q = hull[i] / Vector2(w,h);
			uv.push_back(q);
			points.push_back(q-Vector2(0.5,0.5));
			if (i >= 2) {
				indices.push_back(0);
				indices.push_back(i-1);
				indices.push_back(i);
			}
		}
		s.fraction = std::abs(twice_area)/(2.f*w*h);
		// 輪や細い筋では凸包の中にも透明な空間が多い。面積差が大きい場合だけ
		// 元の区画を使う。隣接区画は同一座標の辺を共有し、重ねて描かない。
		const float grid_fraction = float(covered) / float(w*h);
		if (s.fraction - grid_fraction >= 0.18f) {
			points.clear();
			uv.clear();
			indices.clear();
			for (int j = 0; j < corners.size(); ++j) {
				Vector2 q = corners[j] / Vector2(w,h);
				uv.push_back(q);
				points.push_back(q-Vector2(0.5,0.5));
				if (j % 4 == 0)
					for (int k : {0,1,2,0,2,3}) indices.push_back(j+k);
			}
			s.fraction = grid_fraction;
		}
		if (s.fraction <= 0 || s.fraction > 0.74f) return;
		Array a;
		a.resize(Mesh::ARRAY_MAX);
		a[Mesh::ARRAY_VERTEX]=points;
		a[Mesh::ARRAY_TEX_UV]=uv;
		a[Mesh::ARRAY_INDEX]=indices;
		s.mesh.instantiate();
		s.mesh->add_surface_from_arrays(Mesh::PRIMITIVE_TRIANGLES,a);
	}

public:
	// テクスチャを転送する前の画像から最大12×12区画を記録する。
	// 連番画像から切り出したコマ用。RGBA8 のアルファが正かを1画素1ビットで保存。
	static PackedByteArray alpha_bits(const Ref<Image> &img) {
		PackedByteArray bits;
		if (img.is_null() || img->get_format()!=Image::FORMAT_RGBA8 || img->has_mipmaps()) return bits;
		const int64_t count = int64_t(img->get_width()) * img->get_height();
		if (count<=0 || count>67108864) return bits;
		const PackedByteArray data = img->get_data();
		if (data.size()!=4*count || bits.resize((count+7)/8)!=0) return bits;
		const uint8_t *src=data.ptr();
		uint8_t *dst=bits.ptrw();
		for (int64_t pos=0; pos<count; pos+=8) {
			unsigned byte=0;
			for (int bit=0;bit<8 && pos+bit<count;++bit)
				byte |= unsigned(src[(pos+bit)*4+3]!=0)<<bit;
			dst[pos/8]=uint8_t(byte);
		}
		return bits;
	}

	static PackedByteArray frame_coverage(const PackedByteArray &bits, Vector2i size, Rect2i frame) {
		PackedByteArray out;
		const int w=frame.size.x, h=frame.size.y;
		const int64_t count=int64_t(size.x)*size.y;
		if (size.x<1 || size.y<1 || count>67108864 || bits.size()!=(count+7)/8 ||
				w<1 || h<1 || w>512 || h>512 || frame.position.x<0 || frame.position.y<0 ||
				frame.position.x>size.x-w || frame.position.y>size.y-h) return out;
		const uint8_t *data=bits.ptr();
		const int dx=(w+11)/12, dy=(h+11)/12;
		if (out.resize(((w+dx-1)/dx)*((h+dy-1)/dy))!=0) return out;
		uint8_t *dst=out.ptrw();
		for (int y=0;y<h;y+=dy) for (int x=0;x<w;x+=dx) {
			// 隣接コマを混ぜず、切り出した絵の中だけで線形補間の余白を取る。
			bool ink=false;
			for (int v=std::max(0,y-1);v<std::min(h,y+dy+1) && !ink;++v) {
				const int row=(frame.position.y+v)*size.x+frame.position.x;
				for (int u=std::max(0,x-1);u<std::min(w,x+dx+1);++u) {
					const int k=row+u;
					if (data[k>>3] & (1u<<(k&7))) { ink=true; break; }
				}
			}
			*dst++=ink?1:0;
		}
		return out;
	}

	static PackedByteArray coverage(const Ref<Image> &img) {
		PackedByteArray out;
		if (img.is_null() || img->is_empty() || img->is_compressed() || img->has_mipmaps()) return out;
		const int w = img->get_width(), h = img->get_height();
		if (w < 1 || h < 1 || w > 512 || h > 512) return out;
		const int dx = std::max(1,(w+11)/12), dy = std::max(1,(h+11)/12);
		for (int y=0; y<h; y+=dy) for (int x=0; x<w; x+=dx) {
			const int right = std::min(x+dx,w), bottom = std::min(y+dy,h);
			bool ink = false;
			// 線形補間は境界の隣の画素も読む。
			for (int v=std::max(0,y-1); v<std::min(h,bottom+1) && !ink; ++v)
				for (int u=std::max(0,x-1); u<std::min(w,right+1); ++u)
					if (img->get_pixel(u,v).a > 0) { ink = true; break; }
			out.push_back(ink ? 1 : 0);
		}
		return out;
	}

	void remember(const Ref<Texture2D> &tex) {
		if (tex.is_null() || shapes.size() >= 512) return;
		uint64_t key = tex->get_rid().get_id();
		if (shapes.count(key)) return;
		Ref<CanvasTexture> filtered = tex;
		if (filtered.is_null() || filtered->get_texture_filter()!=CanvasItem::TEXTURE_FILTER_LINEAR) return;
		shapes[key].tex = filtered;
	}
	void begin(RID item, bool enabled) {
		active = RID();
		if (!enabled || !item.is_valid()) return;
		if (passes.size() >= 16 && !passes.count(item.get_id())) return;
		active = item;
		passes[item.get_id()].used = 0;
	}
	void reset() { shapes.clear(); passes.clear(); }
	Vector3 stats() const { return Vector3(count, area, saved); }

	template <typename Command>
	bool draw(RID item, RID texture, const Command *commands, const int *order, int n) {
		if (item != active || !active.is_valid()) return false;
		auto it = shapes.find(texture.get_id());
		if (it == shapes.end()) return false;
		auto &shape = it->second;
		double pixels = 0;
		for (int i=0; i<n; ++i) {
			const auto &c = commands[order[i]];
			if (c.src.position != Vector2() || c.src.size != shape.tex->get_size() ||
					c.dst.size.x <= 0 || c.dst.size.y <= 0) return false;
			pixels += c.dst.get_area();
		}
		if (pixels < 240000) return false;
		if (!shape.checked) build(shape);
		if (shape.mesh.is_null() || pixels*(1-shape.fraction) < 140000) return false;
		auto &pass = passes[item.get_id()];
		if (pass.used >= 128) return false;
		if (pass.used == int(pass.pool.size())) {
			Ref<MultiMesh> mm;
			mm.instantiate();
			mm->set_transform_format(MultiMesh::TRANSFORM_2D);
			mm->set_use_colors(true);
			mm->set_use_custom_data(true);
			mm->set_instance_count(64);
			pass.pool.push_back(mm);
		}
		auto &mm = pass.pool[pass.used++];
		if (mm->get_mesh().ptr() != shape.mesh.ptr()) mm->set_mesh(shape.mesh);
		PackedFloat32Array data;
		data.resize(16*64);
		float *p = data.ptrw();
		Rect2 bounds;
		for (int i=0; i<n; ++i) {
			const auto &c = commands[order[i]];
			bounds = i ? bounds.merge(c.bounds) : c.bounds;
			// 2D変換2行、色、頂点シェーダー用の幅・高さ・角度・識別値。
			*p++=1; *p++=0; *p++=0; *p++=c.center.x;
			*p++=0; *p++=1; *p++=0; *p++=c.center.y;
			*p++=c.color.r; *p++=c.color.g; *p++=c.color.b; *p++=c.color.a;
			*p++=c.width; *p++=c.dst.size.y; *p++=c.angle; *p++=-127;
		}
		mm->set_custom_aabb(AABB(Vector3(bounds.position.x,bounds.position.y,-1),Vector3(bounds.size.x,bounds.size.y,2)));
		mm->set_visible_instance_count(n);
		mm->set_buffer(data);
		RenderingServer::get_singleton()->canvas_item_add_multimesh(item,mm->get_rid(),texture);
		count += n;
		area += pixels;
		saved += pixels*(1-shape.fraction);
		return true;
	}
};
}
