// つなぎ役：地図・地形（歩けるマス・地形の種類・効果範囲・危ない場所・戦闘中の地形の変化）を C++ へ渡す。
// 全体の地図：docs/battle-code-map.md
#include "battle_native.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/classes/worker_thread_pool.hpp>

#include <algorithm>
#include <cmath>
#include <limits>
#include <cstring>
#include <cstdint>
#include <godot_cpp/variant/variant_internal.hpp>

using namespace godot;

void BattleNative::set_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
		const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects) {
	int n = w * h;
	std::vector<int> hs(n), mc(n);
	std::vector<uint8_t> wk(n);
	std::vector<uint32_t> fx(n);
	for (int i = 0; i < n; i++) {
		hs[i] = heights[i];
		mc[i] = move_cost[i];
		wk[i] = walk[i];
		fx[i] = (uint32_t)terrain_effects[i];
	}
	battle.set_map(w, h, hs, wk, mc, fx);
}

PackedInt32Array BattleNative::set_terrain_layers(const PackedInt32Array &ground, const PackedInt32Array &cover, const PackedInt32Array &cells) {
	auto numbers = [](const PackedInt32Array &a) {
		return a.is_empty() ? std::vector<int>() : std::vector<int>(a.ptr(), a.ptr() + a.size());
	};
	const auto selected = battle.set_terrain_layers(numbers(ground), numbers(cover), numbers(cells));
	PackedInt32Array result;
	result.resize(selected.size());
	if (!selected.empty()) std::copy(selected.begin(), selected.end(), result.ptrw());
	return result;
}

void BattleNative::add_zone_circle(float cx, float cy, float r, int effect_bit) {
	vx::Zone z;
	z.shape = 0;
	z.cx = cx;
	z.cy = cy;
	z.r = r;
	z.effect_bit = (uint32_t)effect_bit;
	battle.add_zone(z);
}

void BattleNative::add_zone_rect(int x0, int y0, int x1, int y1, int effect_bit) {
	vx::Zone z;
	z.shape = 1;
	z.x0 = x0;
	z.y0 = y0;
	z.x1 = x1;
	z.y1 = y1;
	z.effect_bit = (uint32_t)effect_bit;
	battle.add_zone(z);
}

void BattleNative::add_hazard(const Dictionary &h) {
	vx::Hazard z;
	const String shape = h.get("shape", "rect");
	z.shape = shape == "circle" ? vx::HAZARD_CIRCLE : (shape == "flow" ? vx::HAZARD_FLOW : vx::HAZARD_RECT);
	Vector2 c = h.get("center", Vector2());
	z.cx = c.x;
	z.cy = c.y;
	z.r = (float)(double)h.get("radius", 0.0);
	Rect2i r = h.get("rect", Rect2i());
	z.x0 = r.position.x;
	z.y0 = r.position.y;
	z.x1 = r.position.x + r.size.x - 1;
	z.y1 = r.position.y + r.size.y - 1;
	z.t0 = (int)h.get("t0", 0);
	z.t1 = (int)h.get("t1", 0);
	z.dps = (float)(double)h.get("dps", 0.0);
	Vector2 p = h.get("push", Vector2());
	z.push = vx::Vec2(p.x, p.y);
	z.hit_fly = (bool)h.get("hit_fly", false);
	z.walls = (bool)h.get("walls", false);   // 爆風として壁を越えない（物の爆発 break_blast、#3117 の続き）
	// 流されている間の歩き（#818）："none"（既定）・"weaken"（walk_scale 倍に弱まる）・"carry"（自分で歩けない）。
	const String sweep = h.get("sweep", "none");
	z.sweep = sweep == "carry" ? vx::SWEEP_CARRY : (sweep == "weaken" ? vx::SWEEP_WEAKEN : vx::SWEEP_NONE);
	const float walk_scale = (float)(double)h.get("walk_scale", 0.3);
	z.walk_scale = std::isfinite(walk_scale) ? std::clamp(walk_scale, 0.0f, 1.0f) : 0.3f;
	// 流れ（#817）：道筋（マス単位の点）・前線の速さ（マス/秒）・幅（マス）・押す強さ（マス/秒）・前線が通った後に当たる秒数。
	if (z.shape == vx::HAZARD_FLOW) {
		const PackedVector2Array path = h.get("path", PackedVector2Array());
		for (int i = 0; i < path.size(); i++) {
			if (std::isfinite(path[i].x) && std::isfinite(path[i].y)) z.path.push_back(vx::Vec2(path[i].x, path[i].y));
		}
		const auto finite = [](float v) { return std::isfinite(v) ? v : 0.0f; };
		z.front_speed = finite((float)(double)h.get("front_speed", 0.0));
		z.width = std::max(0.0f, finite((float)(double)h.get("width", 1.0)));
		z.strength = finite((float)(double)h.get("strength", 0.0));
		z.tail = std::max(0.0f, finite((float)(double)h.get("tail", 0.0)));
	}
	battle.add_hazard(z);
}

void BattleNative::switch_map(int w, int h, const PackedInt32Array &heights, const PackedByteArray &walk,
		const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects, const PackedVector2Array &positions) {
	int n = w * h;
	std::vector<int> hs(n), mc(n);
	std::vector<uint8_t> wk(n);
	std::vector<uint32_t> fx(n);
	for (int i = 0; i < n; i++) {
		hs[i] = heights[i];
		mc[i] = move_cost[i];
		wk[i] = walk[i];
		fx[i] = (uint32_t)terrain_effects[i];
	}
	std::vector<vx::Vec2> ps(positions.size());
	for (int i = 0; i < positions.size(); i++) {
		ps[i] = vx::Vec2(positions[i].x, positions[i].y);
	}
	battle.switch_map(w, h, hs, wk, mc, fx, ps);
}

void BattleNative::set_cells(const PackedInt32Array &cells, const PackedInt32Array &heights, const PackedByteArray &walk,
		const PackedInt32Array &move_cost, const PackedInt32Array &terrain_effects) {
	int n = cells.size();
	if (heights.size() != n || walk.size() != n || move_cost.size() != n || terrain_effects.size() != n) return;
	std::vector<int> cs(n), hs(n), mc(n);
	std::vector<uint8_t> wk(n);
	std::vector<uint32_t> fx(n);
	for (int i = 0; i < n; i++) {
		cs[i] = cells[i];
		hs[i] = heights[i];
		mc[i] = move_cost[i];
		wk[i] = walk[i];
		fx[i] = (uint32_t)terrain_effects[i];
	}
	battle.set_cells(cs, hs, wk, mc, fx, [](int count, const std::function<void(int)> &run) {
		auto *pool = WorkerThreadPool::get_singleton();
		if (!pool) return false;
		auto invoke = [&run](int i) { run(i); };
		const auto id = pool->add_native_group_task([](void *user, uint32_t i) {
			(*static_cast<decltype(invoke) *>(user))(int(i));
		}, &invoke, count, std::min(count, 4), true);
		if (id < 0) return false;
		pool->wait_for_group_task_completion(id);
		return true;
	});
}

int BattleNative::add_terrain_kind(const Array &applies, int tags) {
	vx::TerrainKind k;
	for (int i = 0; i < applies.size(); i++) {
		Dictionary a = applies[i];
		vx::EffectApply ap;
		ap.def = (int)a.get("def", -1);
		ap.stacks = (int)a.get("stacks", 1);
		k.applies.push_back(ap);
	}
	k.tags = (uint32_t)tags;
	return battle.add_terrain_kind(k);
}

void BattleNative::set_cell_kinds(const PackedInt32Array &kinds) {
	std::vector<int> v(kinds.size());
	for (int i = 0; i < kinds.size(); i++) v[i] = kinds[i];
	battle.set_cell_kinds(v);
}

void BattleNative::set_cell_kinds_at(const PackedInt32Array &cells, const PackedInt32Array &kinds) {
	std::vector<int> c(cells.size()), k(kinds.size());
	for (int i = 0; i < cells.size(); i++) c[i] = cells[i];
	for (int i = 0; i < kinds.size(); i++) k[i] = kinds[i];
	battle.set_cell_kinds_at(c, k);
}

void BattleNative::add_zone_effect_circle(float cx, float cy, float r, int def, int stacks) {
	vx::Zone z;
	z.shape = 0;
	z.cx = cx;
	z.cy = cy;
	z.r = r;
	z.effect_def = def;
	z.stacks = stacks;
	battle.add_zone(z);
}

void BattleNative::add_zone_effect_rect(int x0, int y0, int x1, int y1, int def, int stacks) {
	vx::Zone z;
	z.shape = 1;
	z.x0 = x0;
	z.y0 = y0;
	z.x1 = x1;
	z.y1 = y1;
	z.effect_def = def;
	z.stacks = stacks;
	battle.add_zone(z);
}

void BattleNative::set_traversal(const PackedByteArray &flags, const PackedInt32Array &up, const PackedInt32Array &down) {
	if (up.size() != down.size()) return;
	std::vector<uint8_t> bytes(flags.size());
	for (int i=0; i<flags.size(); ++i) bytes[i]=flags[i];
	std::vector<int> rise(up.size()), drop(up.size());
	for (int i=0; i<up.size(); ++i) { rise[i]=up[i]; drop[i]=down[i]; }
	battle.set_traversal(bytes,rise,drop);
}

void BattleNative::set_move_layer(int mt, int max_step, const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed) {
	std::vector<uint8_t> w(walk.size());
	std::vector<int> c(cost.size());
	std::vector<float> sp(speed.size());
	for (int i = 0; i < walk.size(); i++) w[i] = walk[i];
	for (int i = 0; i < cost.size(); i++) c[i] = cost[i];
	for (int i = 0; i < speed.size(); i++) sp[i] = speed[i];
	battle.set_move_layer(mt, max_step, w, c, sp);
}

// 配列の確認とコピーは呼出側で済ませる。ワーカーに Godot の配列や辞書を持ち込まない。
// 全層をまとめて扱えない場合は、何も反映せず従来の順次更新を依頼する。
bool BattleNative::set_layer_group(const PackedInt32Array &cells, const Array &layers) {
	return set_layer_samples(cells, layers, PackedInt32Array());
}

// 地形分類ごとの値を、変更マス順に展開して従来の並列更新に渡す。
bool BattleNative::set_layer_samples(const PackedInt32Array &cells, const Array &layers, const PackedInt32Array &groups) {
	const int n = cells.size(), count = layers.size() / 3;
	WorkerThreadPool *pool = WorkerThreadPool::get_singleton();
	if (!pool || n <= 0 || (n < 32 && (count < 12 || !groups.is_empty())) || count < 3 || count * 3 != layers.size() || !battle.independent_layers(count)) return false;
	struct Input {
		std::vector<uint8_t> walk;
		std::vector<int> cost;
		std::vector<float> speed;
	};
	struct Work {
		vx::Battle *owner;
		std::vector<int> cells;
		std::vector<Input> inputs;
	};
	const bool sampled = !groups.is_empty();
	if (sampled && groups.size() != n) return false;
	int max_group = -1;
	const auto *indices = groups.ptr();
	if (sampled) {
		for (int i = 0; i < n; ++i) {
			if (indices[i] < 0 || indices[i] >= n) return false;
			max_group = std::max(max_group, int(indices[i]));
		}
	}
	Work work{&battle, {}, {}};
	const int32_t *ids = cells.ptr();
	work.cells.assign(ids, ids + n);
	work.inputs.resize(count);
	for (int i = 0; i < count; ++i) {
		const int at = i * 3;
		if (layers[at].get_type() != Variant::PACKED_BYTE_ARRAY || layers[at+1].get_type() != Variant::PACKED_INT32_ARRAY ||
				layers[at+2].get_type() != Variant::PACKED_FLOAT32_ARRAY) return false;
		const PackedByteArray walk = layers[at];
		const PackedInt32Array cost = layers[at+1];
		const PackedFloat32Array speed = layers[at+2];
		Input &input = work.inputs[i];
		if (sampled) {
			if (walk.size() <= max_group || cost.size() != walk.size() || speed.size() != walk.size()) return false;
			input.walk.resize(n);
			input.cost.resize(n);
			input.speed.resize(n);
			const auto *w = walk.ptr();
			const auto *c = cost.ptr();
			const auto *s = speed.ptr();
			for (int j = 0; j < n; ++j) {
				const int k = indices[j];
				input.walk[j] = w[k];
				input.cost[j] = c[k];
				input.speed[j] = s[k];
			}
			continue;
		}
		if (walk.size() != n || cost.size() != n || speed.size() != n) return false;
		input.walk.assign(walk.ptr(), walk.ptr() + n);
		input.cost.assign(cost.ptr(), cost.ptr() + n);
		input.speed.assign(speed.ptr(), speed.ptr() + n);
	}
	// 小範囲で区域の再計算が少なければ、ワーカーを起こさず同じ順序で適用する。
	if (n < 32) {
		int changes = 0;
		for (int i = 0; i < count && changes < 3; ++i)
			changes += battle.layer_walk_changes(i + 2, work.cells, work.inputs[i].walk);
		if (changes < 3) {
			for (int i = 0; i < count; ++i) {
				const Input &p = work.inputs[i];
				battle.update_layer_only(i + 2, work.cells, p.walk, p.cost, p.speed);
			}
			battle.finish_layer_changes();
			return true;
		}
	}
	const auto job = pool->add_native_group_task([](void *data, uint32_t i) {
		const Work &w = *static_cast<const Work *>(data);
		const Input &p = w.inputs[i];
		w.owner->update_layer_only(int(i) + 2, w.cells, p.walk, p.cost, p.speed);
	}, &work, count, std::min(count, 4), true);
	if (job < 0) return false;
	pool->wait_for_group_task_completion(job);
	battle.finish_layer_changes();
	return true;
}

void BattleNative::set_layer_cells(int mt, const PackedInt32Array &cells, const PackedByteArray &walk, const PackedInt32Array &cost, const PackedFloat32Array &speed) {
	std::vector<int> cl(cells.size()), c(cost.size());
	std::vector<uint8_t> w(walk.size());
	std::vector<float> sp(speed.size());
	for (int i = 0; i < cells.size(); i++) cl[i] = cells[i];
	for (int i = 0; i < walk.size(); i++) w[i] = walk[i];
	for (int i = 0; i < cost.size(); i++) c[i] = cost[i];
	for (int i = 0; i < speed.size(); i++) sp[i] = speed[i];
	battle.set_layer_cells(mt, cl, w, c, sp);
}

// 同じ地形変更の中で門・射線・橋下の候補を一度だけ分類。状態と高さは従来の処理で確定する。
// 空になった場合も送信側で以前の値を消すため、各用途の配列は必ず返す。
Array BattleNative::object_grid_candidates(const Array &objects) const {
	const Variant key("def"), gate("gate"), shots("blocks_shots"), cover("cover"), under("under");
	const Variant states("states"), broken("broken");
	// この呼び出しの間だけ、同じ定義辞書を参照する物の分類を共有する。
	// objects が辞書を保持する。結果は必ず物の順に追加し、状態の実判定は呼び出し元で行う。
	// 定義がすべて異なる地図でも追加の動的確保をしない。衝突時は再判定する。
	struct Flags { uintptr_t id; bool gate, wall, deck; };
	Flags known[256] = {};
	const Variant nil;
	Array gates, walls, decks;
	const int count = objects.size();
	for (int i = 0; i < count; ++i) {
		const Variant &item = objects[i];
		if (item.get_type() != Variant::DICTIONARY) continue;
		const Dictionary &ob = *VariantInternal::get_dictionary(&item);
		const Variant value = ob.get(key, nil);
		if (value.get_type() != Variant::DICTIONARY) continue;
		const Dictionary &def = *VariantInternal::get_dictionary(&value);
		uintptr_t id;
		static_assert(sizeof(id) == sizeof(Dictionary));
		std::memcpy(&id, def._native_ptr(), sizeof(id));
		Flags &f = known[((id >> 4) ^ (id >> 12)) & 255];
		if (!id || f.id != id) {
			f = {id, def.has(gate), def.has(shots) || def.has(cover), def.has(under)};
			if (def.has(states)) {
				f.wall = f.deck = true;
			} else if (def.has(broken) && def[broken].get_type() == Variant::DICTIONARY) {
				const Dictionary after = def[broken];
				f.wall = f.wall || after.has(shots) || after.has(cover);
				f.deck = f.deck || after.has(under);
			}
		}
		if (f.gate) gates.append(item);
		if (f.wall) walls.append(item);
		if (f.deck) decks.append(item);
	}
	Array result;
	result.append(gates);
	result.append(walls);
	result.append(decks);
	return result;
}
