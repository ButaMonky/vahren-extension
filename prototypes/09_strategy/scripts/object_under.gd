# 橋の上と下の足場（#49）：下を通れる橋（物の定義の under）のマスに「下の面」を作って C++ へ送る係。
# ・定義の書き方：  "under": {"clearance": 16}   （true だけでもよい。clearance を省くと DEFAULT_CLEARANCE）
#   clearance は、橋の上の面と地面の間に要る高さ（高さの単位。1 = 画面で 2px）。足りないマス（橋の端の坂など）は下を通れない。
#   書かない物（今あるすべての物）は今までどおりで、計算は何も変わらない。
# ・下の面のあるマス：その物の足場のマス（walk）のうち、物の上の面が地面から clearance 以上高いマス。
# ・下の面の高さはそのマスの地面の高さ。入れるか・進む重さ・速さは、その物が無いものとして地形から決める
#   （道・浅い川など。動き方ごと。ほかの物が通れなくしているマスは入れない）。
# ・壊れた物は壊れた後の性質（定義の broken・states）で決める。壊れた橋は既定では足場でなくなるので、下の面も無くなる。
#   下の面が無くなったときの兵の落ち方などの決まりは native/core/battle_under.cpp の頭に書いてある。
extends RefCounted

const BattleMap := preload("res://scripts/battle_map.gd")

const DEFAULT_CLEARANCE := 16   # 32px（兵1人の背の高さくらい）


# 定義の under の値から clearance を読む。下を通れない物なら -1
static func clearance_of(value: Variant) -> int:
	if value is bool:
		return DEFAULT_CLEARANCE if value else -1
	if value is Dictionary:
		var c: Variant = (value as Dictionary).get("clearance", DEFAULT_CLEARANCE)
		if (c is int or c is float) and is_finite(float(c)):
			return clampi(int(c), 0, 255)
		return DEFAULT_CLEARANCE
	return -1


# 物の今の状態で下を通れるなら clearance、通れないなら -1
static func object_clearance(ob: Dictionary) -> int:
	if BattleMap.is_decal(ob) or BattleMap.object_lift(ob) > 0 or BattleMap.is_ghost(ob):
		return -1
	return clearance_of(BattleMap.obj_props(ob).get("under"))


# 通行と描画で同じ足場を判定する。描画では最初の1マスで終了する。
static func has_under_cell(map: BattleMap, ob: Dictionary) -> bool:
	return _collect_under(map, ob, {}, true)


static func _collect_under(map: BattleMap, ob: Dictionary, seen: Dictionary, first_only: bool) -> bool:
	var clearance := object_clearance(ob)
	if clearance < 0: return false
	for e: Array in map.object_footprint(ob):
		var c: Vector2i = e[0]
		if String(e[1]) != "walk" or not map.in_bounds(c): continue
		var i := map.idx(c)
		if i < map.obj_walk.size() and map.obj_walk[i] == 1 and map.obj_add[i] >= clearance:
			if first_only: return true
			seen[i] = true
	return false


# 下の面のあるマスの番号の一覧（昇順）。物の無い地図ではすぐ空を返す
static func under_cells(map: BattleMap, candidates = null) -> PackedInt32Array:
	var seen := {}
	for ob: Dictionary in (map.objects if candidates == null else candidates):
		_collect_under(map, ob, seen, false)
	var out := PackedInt32Array(seen.keys())
	out.sort()
	return out


# 下の面のあるマスで、下を通れる物のほかに通れなくしている物があるマス（橋脚など）
static func _blocked_below(map: BattleMap, cells: PackedInt32Array) -> Dictionary:
	var want := {}
	for i in cells: want[i] = true
	var out := {}
	for ob: Dictionary in map.objects:
		if object_clearance(ob) >= 0 or BattleMap.is_decal(ob) or BattleMap.object_lift(ob) > 0 or BattleMap.is_ghost(ob):
			continue
		for e: Array in map.object_footprint(ob):
			var c: Vector2i = e[0]
			if String(e[1]) == "block" and map.in_bounds(c) and want.has(map.idx(c)):
				out[map.idx(c)] = true
	return out


# C++ へ送る値：[マス, 高さ, 動き方の数, 入れるか, 重さ, 速さ]（並びは battle_core.h の set_under_grid）
static func grid(sim, candidates = null) -> Array:
	var map: BattleMap = sim.map
	var cells := under_cells(map, candidates)
	var nm: int = 2 + sim.move_ids.size()
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	var speed := PackedFloat32Array()
	if cells.is_empty():
		return [cells, heights, nm, walk, cost, speed]
	var below := _blocked_below(map, cells)
	for i in cells:
		heights.append(map.heights[i])
		var tid: String = sim._terrain_ids[sim._selected[i]]
		# 橋が無いものとして地形から決める（見るあいだだけ、そのマスの足場の印を外す）
		var keep_walk: int = map.obj_walk[i]
		var keep_block: int = map.blocked[i]
		map.obj_walk[i] = 0
		map.blocked[i] = 1 if below.has(i) else 0
		var foot: Array = sim.cell_props(i, tid)
		walk.append(1 if int(foot[0]) == 1 else 0)
		cost.append(int(foot[1]))
		speed.append(1.0)
		walk.append(0)    # 飛ぶ（使わない）
		cost.append(10)
		speed.append(1.0)
		for k in sim.move_ids.size():
			var v: Array = sim.move_cell(sim.move_defs[sim.move_ids[k]], i, tid)
			walk.append(1 if int(v[0]) == 1 else 0)
			cost.append(int(v[1]))
			speed.append(float(v[2]))
		map.obj_walk[i] = keep_walk
		map.blocked[i] = keep_block
	return [cells, heights, nm, walk, cost, speed]


# 今の地図の値を C++ へ送る（戦闘の準備・地図の切り替え・物が壊れてマスが変わったとき）。
# 前も今も下を通れる物が無ければ送らない（今までと同じ計算の道のまま）。
static func send(sim, candidates = null) -> void:
	if sim.native == null or sim.map == null: return
	var g := grid(sim, candidates)
	var cells: PackedInt32Array = g[0]
	if cells.is_empty() and int(sim.native.get_under_count()) == 0: return
	sim.native.set_under_grid(g[0], g[1], g[2], g[3], g[4], g[5])
