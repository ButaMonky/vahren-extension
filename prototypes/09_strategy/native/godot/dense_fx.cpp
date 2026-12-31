#include "terrain_native.h"
#include <array>
#include <cmath>
#include <cstring>
#include <algorithm>
#include <unordered_map>

namespace godot {
namespace {
// 整数のキーをそのまま比較する。辞書を列挙せず元の描画順で判定する。
using Cell = std::array<int, 6>;
struct Hash {
	size_t operator()(const Cell &key) const {
		size_t h = 0;
		for (int v : key) h = (h ^ unsigned(v)) * 16777619u;
		return h;
	}
};
// 同一フレームの同じ部品番号だけ照会結果を再利用する。衝突時は辞書を引き直す。
// compact_dense の入力検査で番号は ±10億以内。未登録の 0 も結果として保存する。
struct PartLookup {
	struct Entry { int part = -1000000001; int value = 0; };
	std::array<Entry, 512> entries;
	int get(const Dictionary &table, int part) {
		Entry &entry = entries[unsigned(part) % entries.size()];
		if (entry.part != part) {
			entry.value = int(table.get(part, 0));
			entry.part = part;
		}
		return entry.value;
	}
};
struct Wave {
	int count = 0, outer = -1, strong = -1;
	double area = 0;
};
}

int TerrainNative::compact_dense(Array rows, const PackedFloat32Array &shots, const PackedFloat32Array &looks,
		const PackedInt32Array &frames, const Dictionary &families, const Dictionary &waves, Vector2 off, Vector3 scale) const {
	if (shots.size()>2147483647) return -1;
	const int n = shots.size() / 8;
	if (rows.size() != 5 || n < 256 || shots.size()%8 || rows.is_read_only()) return -1;
	std::array<PackedInt32Array,5> lists;
	std::array<bool,5> packed;
	for (int layer=0;layer<5;++layer) {
		packed[layer] = rows[layer].get_type()==Variant::PACKED_INT32_ARRAY;
		if (!packed[layer] && rows[layer].get_type()!=Variant::ARRAY) return -1;
		lists[layer] = PackedInt32Array(rows[layer]);
		for (int i : lists[layer]) if (i<0 || i>=n) return -1;
	}
	const float *s=shots.ptr(), *a=looks.ptr();
	// 不正な整数変換や地形参照の前に、出力を書き換えず従来処理へ戻す。
	for (int i=0;i<n;++i) {
		const float *p=s+i*8;
		for (int k : {0,1,2,5,6,7}) if (!(std::abs(p[k])<=1e9f)) return -1;
		if (looks.size()>=i*4+4 && !(std::abs(a[i*4+2])<=1e9f)) return -1;
	}
	std::vector<unsigned char> skip(n);
	int removed=0;
	if (!waves.is_empty()) {
		PartLookup wave_ids;
		std::unordered_map<Cell,Wave,Hash> groups;
		std::vector<std::pair<int,Wave *>> candidates;
		for (int i : lists[0]) {
			const float *p=s+i*8;
			if (p[5]<256 || p[6]<256 || p[7]<0 || looks.size()<=i*4+1 || a[i*4]!=0 || a[i*4+1]<=0) continue;
			int wave=wave_ids.get(waves, int(p[0]));
			if (!wave) continue;
			// 位置は丸めない。正負のゼロだけを同一にする。
			Cell key={wave,0,0,0,0,0};
			for (int k : {1,2,7}) {
				float v=p[k]==0 ? 0.f : p[k];
				std::memcpy(&key[k==7?3:k],&v,sizeof(v));
			}
			auto &g=groups[key];
			const double area=double(p[5])*p[6];
			if (!g.count || area>g.area || (area==g.area && a[i*4+1]>a[g.outer*4+1])) {g.outer=i;g.area=area;}
			if (!g.count || a[i*4+1]>a[g.strong*4+1]) g.strong=i;
			++g.count;
			candidates.emplace_back(i,&g);
		}
		for (auto [i,g] : candidates) if (g->count>=3 && i!=g->outer && i!=g->strong) {skip[i]=1;++removed;}
	}
	PartLookup family_ids;
	for (int layer : {0,1,3,4,2}) {
		auto &list=lists[layer];
		std::unordered_map<Cell,int,Hash> counts;
		int kept=0;
		const int total=list.size();
		const int *src=list.ptr();
		int *dst=nullptr;
		for (int j=0;j<total;++j) {
			const int i=src[j];
			if (skip[i]) continue;
			const float *p=s+i*8;
			const int id=family_ids.get(families, int(p[0]));
			if (id && p[5]>=8 && p[6]>=8 && (id<0 || looks.size()<=i*4+1 || (a[i*4]==0 && a[i*4+1]>=254))) {
				const double x=p[1], y=p[2];
				if (!std::isfinite(x) || !std::isfinite(y) || p[5]>1e8 || p[6]>1e8) return -1;
				Vector2 pt=Vector2((x-y)*scale.x,(x+y)*scale.y-ground_at(x,y)*double(scale.z))+off;
				if (looks.size()>=i*4+4 && a[i*4]!=0) {
					const float *v=a+i*4;
					if (int(v[2])==1 && v[3]!=0) {
						const double d=double(v[3])*(3.14159265358979323846/180.);
						pt+=Vector2(std::sin(d),-std::cos(d))*v[0];
					} else pt.y-=v[0];
				}
				const int w=id<0 ? int(p[5]/8)*8 : int(std::round(p[5]));
				const int h=id<0 ? int(p[6]/8)*8 : int(std::round(p[6]));
				const double size=std::min(64.,std::min(w,h)*(id<0?.35:.25));
				if (!pt.is_finite() || std::abs(pt.x)>1e9 || std::abs(pt.y)>1e9) return -1;
				const Cell key={id,w,h,(id<0 || i>=frames.size())?0:frames[i],int(std::floor(pt.x/size)),int(std::floor(pt.y/size))};
				if (++counts[key]>(id<0?1:2)) {skip[i]=1;++removed;continue;}
			}
			if (kept!=j) {
				if (!dst) {dst=list.ptrw();src=dst;}
				dst[kept]=i;
			}
			++kept;
		}
		if (kept!=total) list.resize(kept);
	}
	if (removed) for (int k=0;k<5;++k) {
		if (packed[k]) rows[k]=lists[k];
		else rows[k]=Array(lists[k]);
	}
	return removed;
}
}
