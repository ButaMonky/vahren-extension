// 地形の設定を小さな番号にまとめ、同じ種・同じ座標の物を再現する。
#include "auto_placement_native.h"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cmath>
#include <cstdint>

namespace godot {
namespace {
// 旧い木の描画と同じ下位16ビットを使う。符号付き乗算のオーバーフローは使わない。
double roll(int x, int y, uint64_t salt) {
	uint64_t v = uint64_t(x) * 73856093 ^ uint64_t(y) * 19349663 ^ salt * 83492791;
	v = (v ^ (v >> 13)) * 1274126177;
	return double((v ^ (v >> 16)) & 65535) / 65535.0;
}
// 種0のとき旧式と一致させ、ほかの種でも座標以外の状態に依存しない。
uint64_t salt_for(int64_t seed) {
	return uint64_t(seed) * 2654435761ULL;
}
}

// 戦闘中の再集計。通常の景物は座標の配列を作らず直接処理する。
// 状態差分・門・向き・足場は地図本体が決めたマスと通行判定を配置順に反映する。
Dictionary AutoPlacementNative::stack_battle(Object *map, const Array &objects, Vector2i extent) {
	const int w = extent.x, h = extent.y;
	const StringName detail("_stack_detail");
	if (!map || !map->has_method(detail) || w <= 0 || h <= 0 || int64_t(w)*h > INT32_MAX) return {};
	const int n = w*h;
	PackedInt32Array add, cost;
	PackedByteArray walk, blocked;
	if (add.resize(n)!=OK || cost.resize(n)!=OK || walk.resize(n)!=OK || blocked.resize(n)!=OK) return {};
	add.fill(0);
	cost.fill(0);
	walk.fill(0);
	blocked.fill(0);
	auto *heights = add.ptrw(), *weights = cost.ptrw();
	auto *floors = walk.ptrw(), *walls = blocked.ptrw();
	Dictionary decals;
	Array linked;
	bool refresh_children = false;
	const Variant connect("connect"), children("children"), prior("_children"), prior_def("_children_def"), prior_sig("_children_sig");
	const Variant def("def"), state("state"), pose("prefab_pose"), dirs("dirs"), gate("gate"), closed("closed_in_battle");
	const Variant lift("lift"), decal("decal"), ghost("ghost"), footing("footing"), walkable("walkable"), cells("cells");
	const Variant x("x"), y("y"), base("base"), passable("passable"), weight("move_cost"), zero(0), no(false), yes(true), nil;
	const String block("block"), floor("walk"), normal("normal");
	std::vector<int> positions;
	auto index = [&](int64_t cx, int64_t cy) -> int {
		return cx>=0 && cy>=0 && cx<w && cy<h ? int(cy*w+cx) : -1;
	};
	for (int64_t j=0; j<objects.size(); ++j) {
		if (objects[j].get_type()!=Variant::DICTIONARY) return {};
		Dictionary ob = objects[j];
		if (ob.is_read_only() || ob.get(def,nil).get_type()!=Variant::DICTIONARY) return {};
		const Dictionary d = ob.get(def,nil);
		if (d.has(connect)) linked.append(ob);
		// 定義から子が消えた場合も、旧参照を消すため通常の更新を行う。
		if (!refresh_children) refresh_children = d.has(children) || ob.has(prior) || ob.has(prior_def) || ob.has(prior_sig);
		const String st = ob.get(state, String());
		const bool simple = (st.is_empty() || st==normal) && !ob.has(pose) && !d.has(dirs) && !d.has(gate) &&
				!d.has(closed) && !d.has(footing) && !d.get(walkable,no).booleanize() && !d.get(decal,no).booleanize() &&
				!d.get(ghost,no).booleanize() && int64_t(ob.get(lift,d.get(lift,zero)))<=0;
		int bottom = 0;
		if (simple) {
			positions.clear();
			const int64_t px=ob.get(x,zero), py=ob.get(y,zero);
			if (px<INT32_MIN || px>INT32_MAX || py<INT32_MIN || py>INT32_MAX) return {};
			auto put = [&](int64_t cx, int64_t cy) {
				const int k=index(cx,cy);
				if (k>=0) {
					bottom=std::max(bottom, int(heights[k]));
					positions.push_back(k);
				}
			};
			if (!d.has(cells)) put(px,py);
			else {
				if (d.get(cells,nil).get_type()!=Variant::ARRAY) return {};
				const Array offsets = d.get(cells,nil);
				for (int64_t i=0; i<offsets.size(); ++i) {
					if (offsets[i].get_type()!=Variant::ARRAY) return {};
					const Array pair=offsets[i];
					if (pair.size()<2) return {};
					const int64_t dx=pair[0], dy=pair[1];
					if (dx<INT32_MIN || dx>INT32_MAX || dy<INT32_MIN || dy>INT32_MAX) return {};
					put(int32_t(px+dx), int32_t(py+dy));
				}
			}
			ob[base]=bottom;
			if (!d.get(passable,yes).booleanize()) {
				for (int k : positions) walls[k]=1;
			} else {
				const int c=int(std::clamp<int64_t>(int64_t(d.get(weight,zero)),0,200));
				if (c) for (int k : positions) weights[k]=std::max(int(weights[k]),c);
			}
			continue;
		}
		const Array info=map->call(detail,ob);
		if (info.size()!=4) return {};
		const Array area=info[0];
		const bool paint=info[1];
		for (int64_t i=0; i<area.size(); ++i) {
			const Vector2i p=area[i];
			const int k=index(p.x,p.y);
			if (k<0) continue;
			if (paint) {
				if (!decals.has(k)) decals[k]=Array();
				Array list=decals[k];
				list.append(ob);
			} else bottom=std::max(bottom,int(heights[k]));
		}
		ob[base]=bottom;
		const int c=info[2];
		const Array footprint=info[3];
		for (int64_t i=0; i<footprint.size(); ++i) {
			const Array entry=footprint[i];
			if (entry.size()!=3) return {};
			const Vector2i p=entry[0];
			const int k=index(p.x,p.y);
			if (k<0) continue;
			const String kind=entry[1];
			if (kind==block) walls[k]=1;
			else {
				weights[k]=std::max(int(weights[k]),c);
				if (kind==floor) {
					heights[k]=int32_t(int64_t(bottom)+int64_t(entry[2]));
					floors[k]=1;
					walls[k]=0;
				}
			}
		}
	}
	Dictionary result;
	result["add"]=add;
	result["walk"]=walk;
	result["cost"]=cost;
	result["blocked"]=blocked;
	result["decals"]=decals;
	result["linked"]=linked;
	result["refresh_children"]=refresh_children;
	return result;
}

void AutoPlacementNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("stack_battle","map","objects","extent"), &AutoPlacementNative::stack_battle);
	ClassDB::bind_method(D_METHOD("configure","extent","terrains","objects"), &AutoPlacementNative::configure);
	ClassDB::bind_method(D_METHOD("refresh","rect","ground","cover","holes","occupied","excluded"), &AutoPlacementNative::refresh);
	ClassDB::bind_method(D_METHOD("instance_types"), &AutoPlacementNative::instance_types);
	ClassDB::bind_method(D_METHOD("type_ids"), &AutoPlacementNative::type_ids);
	ClassDB::bind_method(D_METHOD("positions"), &AutoPlacementNative::positions);
	ClassDB::bind_method(D_METHOD("transforms"), &AutoPlacementNative::transforms);
	ClassDB::bind_method(D_METHOD("count"), &AutoPlacementNative::count);
	ClassDB::bind_method(D_METHOD("indices"), &AutoPlacementNative::indices);
	ClassDB::bind_method(D_METHOD("has_physics"), &AutoPlacementNative::has_physics);
}

// 地形の設定を開いた時・直した時だけ、重みの累積値と物の占有形状を作る。
void AutoPlacementNative::configure(Vector2i extent, const Dictionary &terrains, const Dictionary &objects) {
	size = extent;
	const int n = size.x * size.y;
	total = edge_radius = footprint_radius = 0;
	physical = false;
	terrain_rules.assign(n, 0);
	candidates.assign(n, 0);
	distances.clear();
	types.resize(n);
	types.fill(0);
	feet.resize(n);
	variations.resize(n);
	ids.clear();
	ids.append("");
	kinds.assign(1, Kind{});
	rules.assign(1, Rule{});
	rule_ids.clear();
	Dictionary type_numbers;
	const Array names = terrains.keys();
	for (int j = 0; j < names.size(); ++j) {
		const Dictionary terrain = terrains[names[j]];
		const Dictionary data = terrain.get("auto_objects", Dictionary());
		const Array choices = data.get("types", Array());
		if (choices.is_empty()) continue;
		Rule rule;
		rule.density = std::clamp(double(data.get("density", 1.0)), 0.0, 1.0);
		rule.offset = double(data.get("roll_offset", 0.0));
		rule.min_scale = std::max(0.01, double(data.get("scale_min", 1.0)));
		rule.max_scale = std::max(rule.min_scale, double(data.get("scale_max", 1.0)));
		rule.min_angle = double(data.get("angle_min", 0.0));
		rule.max_angle = std::max(rule.min_angle, double(data.get("angle_max", 0.0)));
		rule.seed = salt_for(int64_t(data.get("seed", 0)));
		rule.edge = std::clamp(int(data.get("edge_distance", 0)), 0, std::max(size.x, size.y));
		double weight = 0.0;
		for (int k = 0; k < choices.size(); ++k) {
			const Dictionary entry = choices[k];
			const String id = entry.get("id", "");
			const double w = double(entry.get("weight", 1.0));
			if (w <= 0.0 || !objects.has(id)) continue;
			int type = type_numbers.get(id, 0);
			if (!type) {
				type = ids.size();
				type_numbers[id] = type;
				ids.append(id);
				const Dictionary def = objects[id];
				physical |= !bool(def.get("passable", true)) || bool(def.get("walkable", false));
				Kind kind;
				const Array anchor = def.get("anchor", Array());
				if (anchor.size() == 2) kind.anchor = Vector2(double(anchor[0]), double(anchor[1]));
				const Array cells = def.get("cells", Array());
				for (int c = 0; c < cells.size(); ++c) {
					const Array cell = cells[c];
					if (cell.size() != 2) continue;
					Vector2i offset{int(cell[0]), int(cell[1])};
					kind.cells.push_back(offset);
					footprint_radius = std::max({footprint_radius, std::abs(offset.x), std::abs(offset.y)});
				}
				if (kind.cells.empty()) kind.cells.push_back(Vector2i());
				kinds.push_back(kind);
			}
			weight += w;
			rule.choices.push_back({type, weight});
		}
		if (weight == 0.0 || rule.density == 0.0) continue;
		for (Choice &choice : rule.choices) choice.cumulative /= weight;
		rule_ids[names[j]] = int(rules.size());
		rules.push_back(rule);
		edge_radius = std::max(edge_radius, rule.edge);
	}
	if (edge_radius) distances.resize(n);
}

// 地形・空白・手置き・禁止印の差分を取り込み、境目と占有形状に届く範囲だけ更新する。
Rect2i AutoPlacementNative::refresh(Rect2i rect, const Array &ground, const Dictionary &cover,
		const PackedByteArray &holes, const Dictionary &occupied, const Dictionary &excluded) {
	const Rect2i bounds(Vector2i(), size);
	rect = rect.intersection(bounds);
	if (!rect.has_area() || ground.size() != types.size()) return Rect2i();
	const uint8_t *voids = holes.size() == types.size() ? holes.ptr() : nullptr;
	const bool overlay = !cover.is_empty(), authored = !occupied.is_empty(), exclusions = !excluded.is_empty();
	const int w = size.x;
	const Variant none = 0;
	for (int y = rect.position.y; y < rect.get_end().y; ++y) {
		for (int x = rect.position.x; x < rect.get_end().x; ++x) {
			const int i = y * w + x;
			const Variant &id = ground[i];
			terrain_rules[i] = voids && voids[i] ? 0 : int(rule_ids.get(overlay ? cover.get(i, id) : id, none));
		}
	}
	const Rect2i changed = rect.grow(std::max(edge_radius, footprint_radius)).intersection(bounds);
	if (edge_radius) {
		// 4方向の距離変換。境目の近くは密度を徐々に落とす。
		const Rect2i field = changed.grow(edge_radius + 1).intersection(bounds);
		for (int y = field.position.y; y < field.get_end().y; ++y) {
			for (int x = field.position.x; x < field.get_end().x; ++x) {
				const int i = y*w + x, r = terrain_rules[i];
				const int left = x == 0 || terrain_rules[i-1] != r ? 0 :
						(x == field.position.x ? edge_radius : distances[i-1]+1);
				const int up = y == 0 || terrain_rules[i-w] != r ? 0 :
						(y == field.position.y ? edge_radius : distances[i-w]+1);
				distances[i] = std::min({edge_radius, left, up});
			}
		}
		for (int y = field.get_end().y - 1; y >= field.position.y; --y) {
			for (int x = field.get_end().x - 1; x >= field.position.x; --x) {
				const int i = y*w + x, r = terrain_rules[i];
				const int right = x+1 == w || terrain_rules[i+1] != r ? 0 :
						(x+1 == field.get_end().x ? edge_radius : distances[i+1]+1);
				const int down = y+1 == size.y || terrain_rules[i+w] != r ? 0 :
						(y+1 == field.get_end().y ? edge_radius : distances[i+w]+1);
				distances[i] = std::min({distances[i], right, down});
			}
		}
	}
	for (int y = changed.position.y; y < changed.get_end().y; ++y) {
		for (int x = changed.position.x; x < changed.get_end().x; ++x) {
			const int i = y*w + x;
			candidates[i] = 0;
			if (!terrain_rules[i] || (exclusions && excluded.has(i)) || (authored && occupied.has(i))) continue;
			const Rule &rule = rules[terrain_rules[i]];
			const double density = rule.edge ? rule.density * std::min(1.0, double(distances[i]+1)/(rule.edge+1)) : rule.density;
			const double pick = roll(x, y, rule.seed+1) - rule.offset;
			if (pick < 0 || (pick >= density && !(density == 1.0 && pick == 1.0))) continue;
			int type = rule.choices.back().type;
			for (const Choice &c : rule.choices) {
				if (pick < density * c.cumulative) { type = c.type; break; }
			}
			if (footprint_radius) {
				for (Vector2i offset : kinds[type].cells) {
					const Vector2i p = Vector2i(x,y) + offset;
					const int c = p.y*w + p.x;
					if (!bounds.has_point(p) || (voids && voids[c]) || (authored && occupied.has(c))) { type = 0; break; }
				}
			}
			candidates[i] = type;
		}
	}
	const Rect2i affected = changed.grow(2*footprint_radius).intersection(bounds);
	const Rect2i claimed = affected.grow(footprint_radius).intersection(bounds);
	std::vector<int> owners;
	if (footprint_radius) {
		// 複数マスの候補が重なった所は、座標固有の優先順位で決める。塗った順に依存しない。
		owners.assign(claimed.size.x * claimed.size.y, -1);
		const Rect2i nearby = claimed.grow(footprint_radius).intersection(bounds);
		for (int y = nearby.position.y; y < nearby.get_end().y; ++y) {
			for (int x = nearby.position.x; x < nearby.get_end().x; ++x) {
				const int i = y*w + x, type = candidates[i];
				if (!type) continue;
				for (Vector2i offset : kinds[type].cells) {
					const Vector2i p = Vector2i(x,y) + offset;
					if (!claimed.has_point(p)) continue;
					const Vector2i local = p - claimed.position;
					int &owner = owners[local.y*claimed.size.x + local.x];
					if (owner < 0 || roll(x,y,7) < roll(owner%w,owner/w,7)) owner = i;
				}
			}
		}
	}
	int32_t *out = types.ptrw();
	Vector2 *pos = feet.ptrw(), *transform = variations.ptrw();
	for (int y = affected.position.y; y < affected.get_end().y; ++y) {
		for (int x = affected.position.x; x < affected.get_end().x; ++x) {
			const int i = y*w+x;
			int type = candidates[i];
			if (type && footprint_radius) {
				for (Vector2i offset : kinds[type].cells) {
					const Vector2i p = Vector2i(x,y) + offset - claimed.position;
					if (owners[p.y*claimed.size.x+p.x] != i) { type = 0; break; }
				}
			}
			total += int(type != 0) - int(out[i] != 0);
			out[i] = type;
			if (!type) continue;
			const Rule &r = rules[terrain_rules[i]];
			pos[i] = Vector2(x + kinds[type].anchor.x - 0.25 + roll(x,y,r.seed+2)*0.5,
					y + kinds[type].anchor.y - 0.25 + roll(x,y,r.seed+3)*0.5);
			transform[i] = Vector2(r.min_scale + (r.max_scale-r.min_scale)*roll(x,y,r.seed+4),
					r.min_angle + (r.max_angle-r.min_angle)*roll(x,y,r.seed+5));
		}
	}
	return affected;
}

// 地図順で選択・戦闘に渡す。配置順は編集履歴に依存しない。
PackedInt32Array AutoPlacementNative::indices() const {
	PackedInt32Array result;
	result.resize(total);
	if (!total) return result;
	int32_t *dest = result.ptrw();
	const int32_t *source = types.ptr();
	for (int i = 0; i < types.size(); ++i) if (source[i]) *dest++ = i;
	return result;
}
}
