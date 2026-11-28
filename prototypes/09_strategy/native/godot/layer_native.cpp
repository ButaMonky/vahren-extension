#include "../core/filter_core.h"
#include "../core/transform_core.h"
#include "../core/noise_core.h"
#include "layer_native.h"
#include "../core/layer_core.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/typed_array.hpp>
#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>

namespace godot {
namespace {

vx::PaintMode read_mode(const String &name) {
	if (name == "lighten") return vx::PaintMode::Lighten;
	if (name == "darken") return vx::PaintMode::Darken;
	if (name == "add") return vx::PaintMode::Add;
	if (name == "subtract") return vx::PaintMode::Subtract;
	if (name == "multiply") return vx::PaintMode::Multiply;
	return vx::PaintMode::Normal;
}

// 指定した範囲だけ一時的に小数で合成し、最後に丸めて地図と画像用の配列へ書く。
void compose(const Array &layers, Rect2i rect, int sea, int stride, int32_t *out,
		Array *terrain, int first_terrain, uint8_t *bytes) {
	const int count = rect.size.x * rect.size.y;
	std::vector<double> heights(count, std::clamp(sea, 0, 255));
	if (terrain) {
		const Variant blank = String();
		for (int y = 0; y < rect.size.y; ++y) {
			for (int x = 0; x < rect.size.x; ++x) (*terrain)[first_terrain + y * stride + x] = blank;
		}
	}
	for (int64_t index = 0; index < layers.size(); ++index) {
		const Dictionary layer = layers[index];
		if (!bool(layer.get("visible", true))) continue;
		const double opacity = std::clamp(double(layer.get("opacity", 1.0)), 0.0, 1.0);
		if (opacity <= 0.0) continue;
		const Vector2i offset = layer.get("offset", Vector2i());
		const Vector2i size = layer.get("size", Vector2i());
		const Rect2i overlap = rect.intersection(Rect2i(offset, size));
		if (!overlap.has_area()) continue;
		const int64_t pixels = int64_t(size.x) * size.y;
		const PackedFloat32Array values = layer.get("heights", PackedFloat32Array());
		const PackedFloat32Array influence = layer.get("influence", PackedFloat32Array());
		if (values.size() != pixels || (!influence.is_empty() && influence.size() != pixels)) continue;
		const Array ids = terrain ? Array(layer.get("terrain", Array())) : Array();
		const bool has_ids = terrain && ids.size() == pixels;
		const float *source = values.ptr();
		const float *mask = influence.is_empty() ? nullptr : influence.ptr();
		const vx::PaintMode mode = read_mode(layer.get("mode", "normal"));
		const Vector2i first = overlap.position - offset;
		const Vector2i dest = overlap.position - rect.position;
		for (int y = 0; y < overlap.size.y; ++y) {
			const int64_t i = int64_t(first.y + y) * size.x + first.x;
			double *row = heights.data() + (dest.y + y) * rect.size.x + dest.x;
			const int label_start = first_terrain + (dest.y + y) * stride + dest.x;
			for (int x = 0; x < overlap.size.x; ++x) {
				const double a = mask ? mask[i + x] * opacity : opacity;
				if (a <= 0.0) continue;
				row[x] = vx::compose_height(mode, row[x], source[i + x], sea, a);
				if (has_ids && vx::covers_terrain(a) && (index == 0 || !String(ids[i + x]).is_empty())) {
					(*terrain)[label_start + x] = ids[i + x];
				}
			}
		}
	}
	for (int y = 0; y < rect.size.y; ++y) {
		for (int x = 0; x < rect.size.x; ++x) {
			const int cell = y * rect.size.x + x;
			const int level = static_cast<int>(std::lround(heights[cell]));
			out[y * stride + x] = level;
			if (bytes) bytes[cell] = static_cast<uint8_t>(level);
		}
	}
}

}

PackedFloat32Array LayerNative::noise_field(Rect2i rect,const Dictionary &settings) const {
	const height_noise::Options options{
		height_noise::Kind(std::clamp(int(settings.get("kind", 1)),0,6)),
		uint32_t(int64_t(settings.get("seed", 1))),
		std::max(1.0,double(settings.get("scale", 32.0))),
		std::clamp(double(settings.get("lacunarity", 2.0)),1.0,3.0),
		std::clamp(double(settings.get("persistence", 0.5)),0.0,1.0),
		std::clamp(double(settings.get("warp", 2.0)),0.0,16.0),
		std::clamp(int(settings.get("octaves", 3)),1,8)};
	PackedFloat32Array values;
	if(rect.size.x<=0 || rect.size.y<=0) return values;
	values.resize(int64_t(rect.size.x)*rect.size.y);
	float *data=values.ptrw();
	for(int y=0;y<rect.size.y;++y) for(int x=0;x<rect.size.x;++x)
		data[y*rect.size.x+x]=float(height_noise::sample(rect.position.x+x+0.5,rect.position.y+y+0.5,options));
	return values;
}

PackedVector2Array LayerNative::project_handles(const PackedVector2Array &source,const PackedVector2Array &target,const PackedVector2Array &points) const {
	if(source.size()!=4 || target.size()!=4) return {};
	transform_core::Quad a,b;
	for(int i=0;i<4;++i) { a[i]={source[i].x,source[i].y}; b[i]={target[i].x,target[i].y}; }
	transform_core::Projection forward;
	if(!forward.solve(a,b)) return {};
	PackedVector2Array result;
	for(int i=0;i<points.size();++i) {
		transform_core::Point p;
		if(!forward.apply({points[i].x,points[i].y},p)) return {};
		result.push_back(Vector2(p.x,p.y));
	}
	return result;
}

Dictionary LayerNative::warp_layer(const Dictionary &layer,const PackedVector2Array &corners,Rect2i bounds,int method) const {
	const Vector2i size=layer["size"];
	const int w=size.x,h=size.y;
	if(corners.size()!=4 || w<=0 || h<=0 || bounds.size.x<=0 || bounds.size.y<=0 || int64_t(bounds.size.x)*bounds.size.y>16777216) return {};
	transform_core::Quad dest,src{{{0,0},{double(w),0},{double(w),double(h)},{0,double(h)}}};
	for(int i=0;i<4;++i) dest[i]={corners[i].x,corners[i].y};
	transform_core::Projection inverse;
	if(!inverse.solve(dest,src)) return {};
	const PackedFloat32Array heights=layer["heights"],influence=layer["influence"];
	const Array terrain=layer["terrain"];
	if(heights.size()!=int64_t(w)*h || (!influence.is_empty() && influence.size()!=heights.size()) || terrain.size()!=heights.size()) return {};
	PackedFloat32Array out_h,out_w;
	Array out_t=terrain.duplicate();
	const int n=bounds.size.x*bounds.size.y;
	out_h.resize(n);out_w.resize(n);out_t.resize(n);out_t.fill(String());
	out_h.fill(64);
	for(int y=0;y<bounds.size.y;++y) for(int x=0;x<bounds.size.x;++x) {
		transform_core::Point p;
		if(!inverse.apply({bounds.position.x+x+0.5,bounds.position.y+y+0.5},p) || p.x<0 || p.x>=w || p.y<0 || p.y>=h) continue;
		const int i=y*bounds.size.x+x;
		out_t[i]=terrain[int(p.y)*w+int(p.x)];
		out_h.set(i,float(std::clamp(transform_core::sample(heights.ptr(),w,h,p.x-0.5,p.y-0.5,method),0.0,255.0)));
		out_w.set(i,influence.is_empty()?1.0f:float(std::clamp(transform_core::sample(influence.ptr(),w,h,p.x-0.5,p.y-0.5,method),0.0,1.0)));
	}
	Dictionary out=layer.duplicate();
	out["size"]=bounds.size;out["offset"]=bounds.position;out["heights"]=out_h;out["influence"]=out_w;out["terrain"]=out_t;
	return out;
}

void LayerNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("project_handles","source","target","points"),&LayerNative::project_handles);
	ClassDB::bind_method(D_METHOD("warp_layer","layer","corners","bounds","method"),&LayerNative::warp_layer);
	ClassDB::bind_method(D_METHOD("noise_field","rect","settings"),&LayerNative::noise_field);
	ClassDB::bind_method(D_METHOD("compose_rect", "layers", "rect", "sea"), &LayerNative::compose_rect);
	ClassDB::bind_method(D_METHOD("terrain_runs","height","size","rect"), &LayerNative::terrain_runs);
	ClassDB::bind_method(D_METHOD("filter_heights","kind","size","values","options","first","count"), &LayerNative::filter_heights);
	ClassDB::bind_method(D_METHOD("compose_into", "layers", "rect", "sea", "map_size", "map_heights", "map_terrain", "update_terrain"), &LayerNative::compose_into);
	ClassDB::bind_method(D_METHOD("apply_layer_patch", "layer", "rect", "patch"), &LayerNative::apply_layer_patch);
}

Dictionary LayerNative::compose_rect(const Array &layers, Rect2i rect, int sea) const {
	PackedInt32Array levels;
	TypedArray<String> terrain;
	const int64_t count = int64_t(rect.size.x) * rect.size.y;
	if (rect.has_area() && count <= std::numeric_limits<int>::max()) {
		levels.resize(count);
		terrain.resize(count);
		compose(layers, rect, sea, rect.size.x, levels.ptrw(), &terrain, 0, nullptr);
	}
	Dictionary result;
	result["heights"] = levels;
	result["terrain"] = terrain;
	return result;
}

Dictionary LayerNative::compose_into(const Array &layers, Rect2i rect, int sea, Vector2i map_size,
		PackedInt32Array map_heights, Array map_terrain, bool update_terrain) const {
	PackedByteArray bytes;
	const int64_t count = int64_t(map_size.x) * map_size.y;
	rect = rect.intersection(Rect2i(Vector2i(), map_size));
	if (rect.has_area() && count <= std::numeric_limits<int>::max() && map_heights.size() == count &&
			(!update_terrain || map_terrain.size() == count)) {
		const int first = rect.position.y * map_size.x + rect.position.x;
		bytes.resize(int64_t(rect.size.x) * rect.size.y);
		compose(layers, rect, sea, map_size.x, map_heights.ptrw() + first,
				update_terrain ? &map_terrain : nullptr, first, bytes.ptrw());
	}
	Dictionary result;
	result["heights"] = map_heights;
	result["bytes"] = bytes;
	return result;
}

// 行内の平らな天面を一枚にする。崖が生じる手前・右端は一マスのまま描く。
PackedFloat32Array LayerNative::terrain_runs(const PackedByteArray &height,Vector2i size,Rect2i rect) const {
	PackedFloat32Array result;
	if (size.x<=0 || size.y<=0 || height.size()!=int64_t(size.x)*size.y) return result;
	rect=rect.intersection(Rect2i(Vector2i(),size));
	const uint8_t *h=height.ptr();
	std::vector<float> instances;
	for (int y=rect.position.y;y<rect.get_end().y;++y) {
		for (int x=rect.position.x;x<rect.get_end().x;) {
			const int begin=x, level=h[y*size.x+x];
			while (x<rect.get_end().x && y+1<size.y && x+1<size.x &&
					h[y*size.x+x]==level && h[y*size.x+x+1]==level && h[(y+1)*size.x+x]==level) ++x;
			if (x==begin) ++x;
			instances.insert(instances.end(),{1,0,0,0,0,1,0,0,float(begin),float(y),float(x-begin),0});
		}
	}
	result.resize(instances.size());
	if (!instances.empty()) std::copy(instances.begin(),instances.end(),result.ptrw());
	return result;
}

PackedFloat32Array LayerNative::filter_heights(int kind, Vector2i size, PackedFloat32Array values,
		const Dictionary &o, int first, int count) const {
	if (size.x<=0 || size.y<=0 || int64_t(size.x)*size.y!=values.size()) return {};
	const int radius = o.get("radius",1);
	const float limit = o.get("threshold",6);
	const uint32_t seed = int64_t(o.get("seed",1));
	if (kind==6) {
		height_filter::Rain rain;
		rain.erosion=o.get("erosion",.25); rain.deposition=o.get("deposition",.25);
		rain.evaporation=o.get("evaporation",.06); rain.inertia=o.get("inertia",.25);rain.radius=radius;
		height_filter::rain(values.ptrw(),size.x,size.y,first,count,seed,rain);
	} else if (kind==7) {
		height_filter::thermal(values.ptrw(),size.x,size.y,limit,count);
	} else if (kind>=0 && kind<6) {
		auto out=height_filter::apply(values.ptr(), size.x,size.y,static_cast<height_filter::Kind>(kind),radius,limit,float(o.get("amount",1.0)),seed);
		std::copy(out.begin(),out.end(),values.ptrw());
	}
	return values;
}

void LayerNative::apply_layer_patch(Dictionary layer, Rect2i rect, const Dictionary &patch) const {
	const Vector2i size = layer.get("size", Vector2i());
	const int64_t n = int64_t(size.x) * size.y;
	const int64_t count = int64_t(rect.size.x) * rect.size.y;
	if (!rect.has_area() || !Rect2i(Vector2i(), size).encloses(rect)) return;
	for (const char *key : {"heights", "influence"}) {
		if (!patch.has(key)) continue;
		const PackedFloat32Array source = patch[key];
		PackedFloat32Array target = layer.get(key, PackedFloat32Array());
		if (source.size() != count || target.size() != n) continue;
		const float *src = source.ptr();
		float *dst = target.ptrw() + int64_t(rect.position.y) * size.x + rect.position.x;
		for (int y = 0; y < rect.size.y; ++y) {
			std::copy_n(src + y * rect.size.x, rect.size.x, dst + int64_t(y) * size.x);
		}
		layer[key] = target;
	}
	if (patch.has("terrain")) {
		const Array source = patch["terrain"];
		Array target = layer.get("terrain", Array());
		if (source.size() != count || target.size() != n) return;
		for (int y = 0; y < rect.size.y; ++y) {
			const int64_t first = int64_t(rect.position.y + y) * size.x + rect.position.x;
			for (int x = 0; x < rect.size.x; ++x) target[first + x] = source[y * rect.size.x + x];
		}
	}
}

}
