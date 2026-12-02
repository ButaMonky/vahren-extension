# ギミックの台本のうち「計算に効く部分」を、刻み（tick）に合わせて進める。
#   flood   … 川の水位が上がり、水とつながった低い土地が水につかる（地形と高さが変わる）
#   terrain … マスごとに「高さの変化」と「変わった後の地形」を決めておき、時間をかけて変える（土砂崩れなど）
#   hazard  … 時間つきの当たり判定（C++ に渡す）
# 見た目（雨・音・粒子・画面の揺れなど）は gimmick_view.gd が受け持ち、ここには書かない。
# 結果は刻みの番号だけで決まる（乱数も時刻も使わない）ので、同じ種なら同じ結果になる。
extends RefCounted

const Keyframes := preload("res://scripts/keyframes.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")
const ObjectTracks := preload("res://scripts/gimmick_object_tracks.gd")

# 計算本体がこの係を所有するので、逆向きの参照では寿命を延ばさない。
var _sim_ref: WeakRef
var sim:
	get: return _sim_ref.get_ref() if _sim_ref != null else null
	set(value): _sim_ref = weakref(value) if value != null else null
var map
var rate := 30
var gimmicks: Array = []            # {"data": 台本, "start": 始まりの刻み}
var changed: Array[Vector2i] = []   # 変わったマス（表示側が受け取って描き直したら空にする）
var flooded_recent: Array[Vector2i] = []   # 新しく水につかったマス（しぶきの演出用。表示側が空にする）
var _floods: Array = []
var _slides: Array = []
var _pending: Array[Dictionary] = []
var _object_changes: Array[Dictionary] = []
var object_track_changed := false # 下見では物の描画一覧も更新する


# base_tick：台本の「0秒」に当たる刻み（戦闘の途中で地図が切り替わったときは、その刻み）
func setup(p_sim, list: Array, base_tick := 0) -> void:
	sim = p_sim
	map = sim.map
	rate = int(sim.rules["tick_rate"])
	gimmicks.clear()
	_floods.clear()
	_slides.clear()
	_pending.clear()
	_object_changes.clear()
	object_track_changed = false
	changed.clear()
	flooded_recent.clear()
	for g: Dictionary in list:
		var delay := int(round(float(g.get("start", {}).get("t", 0)) * rate))
		var condition = g.get("trigger")
		if not condition is Dictionary or String(condition.get("lua", "")).strip_edges().is_empty():
			_activate(g, base_tick + delay)
			continue
		var area_name := String(condition.get("area", ""))
		var object_name := String(condition.get("object", ""))
		var monitor := Trigger.new()
		monitor.prepare(String(condition.lua), String(g.get("name", "台本")))
		_pending.append({"data": g, "area": area_name, "object": object_name, "monitor": monitor,
			"delay": maxi(0, delay)})


func _activate(data: Dictionary, start: int) -> void:
	gimmicks.append({"data": data, "start": start})
	for tr in data.get("tracks", []):
		match String(tr["type"]):
			"flood":
				_floods.append(_prepare_flood(tr, start))
			"terrain":
				_slides.append(_prepare_slide(tr, start))
			"hazard":
				_add_hazard(tr, start)
			"object_change":
				_object_changes.append({"track": tr, "tick": _tick_of(start, float(tr.get("at", 0.0)))})


# 台本は並び順に1回だけ発動する。対象が同じ待機台本は人数を共有する。
func _activate_pending(tick: int) -> void:
	if _pending.is_empty():
		return
	var remaining: Array[Dictionary] = []
	var counts := {}
	var buildings := {}
	for structure: Dictionary in sim.structures.list:
		buildings[structure.unit] = true
	for entry in _pending:
		var bounds: Rect2i = map.areas.get(entry.area, Rect2i())
		var object: Dictionary = map.object_by_event_name(entry.object) if entry.object != "" else {}
		var monitor = entry.monitor
		var problem: String = monitor.problem
		if problem.is_empty() and entry.area != "" and not bounds.has_area():
			problem = "区域「%s」が見つかりません" % entry.area
		if problem.is_empty() and entry.object != "" and object.is_empty():
			problem = "物「%s」を一つに決められません" % entry.object
		if problem.is_empty():
			var key: Array = [entry.area, entry.object]
			if not counts.has(key):
				counts[key] = _count_units(bounds, object, buildings)
			var count: Array = counts[key]
			if monitor.evaluate(count[0], count[1], entry.area != "", tick, rate, count[2]):
				_activate(entry.data, tick + int(entry.delay))
				continue
			problem = monitor.problem
		if problem.is_empty():
			remaining.append(entry)
		else:
			push_warning("ギミック「%s」の開始条件: %s" % [entry.data.get("name", "台本"), problem])
	_pending = remaining


func _count_units(bounds: Rect2i, object: Dictionary, buildings: Dictionary) -> Array[Vector2i]:
	var by_area := Vector2i.ZERO
	var by_object := Vector2i.ZERO
	var by_footing := Vector2i.ZERO
	var object_cells := {}
	if not object.is_empty() and map.object_lift(object) == 0 and map.obj_props(object).get("walkable", false):
		var surface: int = int(object.base) + map.object_height(object)
		for cell: Vector2i in map.object_cells(object):
			if map.in_bounds(cell) and map.obj_add[map.idx(cell)] == surface:
				object_cells[cell] = true
	if not bounds.has_area() and object_cells.is_empty():
		return [by_area, by_object, by_footing]
	for i in sim.pos.size():
		var team: int = sim.team[i]
		if team < 0 or team > 1 or sim.alive[i] == 0 or buildings.has(i):
			continue
		var cell := Vector2i(Vector2(sim.pos[i]).floor())
		var grounded: bool = sim.fly[i] == 0
		if bounds.has_point(cell):
			by_area[team] += 1
			if grounded and map.in_bounds(cell) and map.obj_walk[map.idx(cell)] == 1:
				by_footing[team] += 1
		if grounded and object_cells.has(cell):
			by_object[team] += 1
	return [by_area, by_object, by_footing]


func _tick_of(start: int, sec: float) -> int:
	return start + int(round(sec * rate))


# ---------- 氾濫 ----------
# 水位を1ずつ上げる。水位 k の段で水につかるマスは、前もって「水から近い順」に並べておく
func _prepare_flood(tr: Dictionary, start: int) -> Dictionary:
	var a: Array = tr["area"]
	var area := Rect2i(int(a[0][0]), int(a[0][1]), int(a[1][0]) - int(a[0][0]) + 1, int(a[1][1]) - int(a[0][1]) + 1)
	area = area.intersection(Rect2i(0, 0, map.width, map.height))
	var surface: Array[int] = []      # 水面が上がるマス（もとの水と、つかったマス）
	var base := 255
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i: int = y * map.width + x
			if _is_liquid(i):
				surface.append(i)
				base = mini(base, map.heights[i])
	var rise := int(tr.get("rise", 1))
	var levels: Array = []
	var taken := {}
	for i in surface:
		taken[i] = true
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for k in range(1, rise + 1):
		var level := base + k
		# 今の水（taken）から、水位より低いマスへ広げる（近い順）
		var order: Array[int] = []
		var queue: Array[int] = []
		for i in taken.keys():
			queue.append(i)
		queue.sort()
		var qi := 0
		var seen := taken.duplicate()
		while qi < queue.size():
			var i: int = queue[qi]
			qi += 1
			var c := Vector2i(i % map.width, i / map.width)
			for d in dirs:
				var n: Vector2i = c + d
				if not area.has_point(n):
					continue
				var j: int = n.y * map.width + n.x
				if seen.has(j) or map.heights[j] >= level or map.blocked[j] == 1:
					continue
				seen[j] = true
				order.append(j)
				queue.append(j)
		for j in order:
			taken[j] = true
		levels.append(order)
	return {"t0": _tick_of(start, float(tr["t0"])), "t1": _tick_of(start, float(tr["t1"])),
		"ease": String(tr.get("ease", "linear")), "rise": rise, "base": base, "terrain": String(tr.get("terrain", "shallow")),
		"surface": surface, "levels": levels, "level": 0, "done": []}


func _is_liquid(i: int) -> bool:
	var id: String = map.effective_terrain_at(Vector2i(i % map.width, i / map.width))
	var td: Dictionary = map.terrain_defs.get(id, {})
	return id in ["water", "shallow", "magma", "poison"] or bool(td.get("liquid", false))


func _step_flood(f: Dictionary, tick: int, out: Dictionary) -> void:
	if tick < f["t0"]:
		return
	var p := Keyframes.ease_t(f["ease"], float(tick - f["t0"]) / maxf(1.0, float(f["t1"] - f["t0"])))
	var x: float = p * float(f["rise"])           # 0 〜 rise
	var k := mini(int(f["rise"]), int(ceil(x - 0.0001)))   # 今の段（1〜rise。0 はまだ）
	var levels: Array = f["levels"]
	var done: Array = f["done"]
	while done.size() < levels.size():
		done.append(0)
	while f["level"] < k:
		# 前の段のマスを残らずつからせてから、水面を1つ上げる
		var prev: int = f["level"]
		if prev >= 1:
			_flood_cells(f, prev, levels[prev - 1].size(), out)
		f["level"] = prev + 1
		var h: int = f["base"] + f["level"]
		for i in f["surface"]:
			out[i] = [h, ""]
	if k >= 1:
		var frac := clampf(x - float(k - 1), 0.0, 1.0)
		_flood_cells(f, k, int(floor(frac * levels[k - 1].size())), out)


func _flood_cells(f: Dictionary, k: int, upto: int, out: Dictionary) -> void:
	var list: Array = f["levels"][k - 1]
	var done: Array = f["done"]
	var h: int = f["base"] + k
	for n in range(done[k - 1], mini(upto, list.size())):
		var i: int = list[n]
		out[i] = [h, f["terrain"]]
		(f["surface"] as Array).append(i)
		flooded_recent.append(Vector2i(i % map.width, i / map.width))
	done[k - 1] = maxi(done[k - 1], mini(upto, list.size()))


# ---------- 地形の変化（土砂崩れなど） ----------
func _prepare_slide(tr: Dictionary, start: int) -> Dictionary:
	var cells: Array = []
	for c in tr["cells"]:
		var i: int = int(c[1]) * map.width + int(c[0])
		cells.append({"i": i, "h0": map.heights[i], "dh": int(c[2]), "terrain": String(c[3]),
			"delay": int(round(float(c[4]) * rate)) if c.size() > 4 else 0, "switched": false, "finished": false})
	return {"t0": _tick_of(start, float(tr["t0"])), "dur": maxi(1, int(round(float(tr.get("duration", 1.0)) * rate))),
		"ease": String(tr.get("ease", "linear")), "cells": cells}


func _step_slide(sl: Dictionary, tick: int, out: Dictionary) -> void:
	for c in sl["cells"]:
		var t: int = tick - sl["t0"] - c["delay"]
		if t < 0 or c["finished"]:
			continue
		c["finished"] = t >= sl["dur"]
		var p := Keyframes.ease_t(sl["ease"], float(t) / float(sl["dur"]))
		var i: int = c["i"]
		var h: int = c["h0"] + int(round(float(c["dh"]) * p))
		var ter := ""
		if p >= 0.5 and not c["switched"] and c["terrain"] != "":
			ter = c["terrain"]
			c["switched"] = true
		if h != map.heights[i] or ter != "":
			out[i] = [h, ter]


# ---------- 当たり判定 ----------
func _add_hazard(tr: Dictionary, start: int) -> void:
	var h := {"shape": String(tr.get("shape", "rect")), "t0": _tick_of(start, float(tr["t0"])), "t1": _tick_of(start, float(tr["t1"])),
		"dps": float(tr.get("dps", 0)), "hit_fly": bool(tr.get("hit_fly", false))}
	if tr.has("push"):
		h["push"] = Vector2(float(tr["push"][0]), float(tr["push"][1]))
	if h["shape"] == "circle":
		h["center"] = Vector2(float(tr["center"][0]), float(tr["center"][1]))
		h["radius"] = float(tr["radius"])
	else:
		var r: Array = tr["rect"]
		h["rect"] = Rect2i(int(r[0][0]), int(r[0][1]), int(r[1][0]) - int(r[0][0]) + 1, int(r[1][1]) - int(r[0][1]) + 1)
	sim.native.add_hazard(h)
	sim.scenery.add_hazard(h)


# 物の通行・足場の変更を地形変更と同じ通知に混ぜる。複数の道具が同じマスに触れても一度だけ送る。
func _step_object_changes(tick: int, out: Dictionary) -> void:
	if _object_changes.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for entry in _object_changes:
		if tick < int(entry.tick):
			remaining.append(entry)
			continue
		var cells := ObjectTracks.apply(map, entry.track)
		if cells.is_empty():
			continue
		object_track_changed = true
		sim.object_cells_changed.append_array(cells)
		for cell in cells:
			var i: int = map.idx(cell)
			out[i] = [map.heights[i], ""]
	_object_changes = remaining


# ---------- 毎刻み ----------
# 刻み tick の地形の変化を求めて、地図と C++ の計算の両方に入れる
func step(tick: int) -> void:
	_activate_pending(tick)
	var out := {}   # マスの番号 → [高さ, 地形（空なら変えない）]
	_step_object_changes(tick, out)
	for f in _floods:
		_step_flood(f, tick, out)
	for sl in _slides:
		_step_slide(sl, tick, out)
	if out.is_empty():
		return
	var keys: Array = out.keys()
	keys.sort()   # 番号の順に入れる（辞書の並び順に頼らない）
	var cells := PackedInt32Array()
	for i in keys:
		var v: Array = out[i]
		map.heights[i] = int(v[0])
		if String(v[1]) != "":
			map.terrain[i] = String(v[1])
		cells.append(i)
		changed.append(Vector2i(i % map.width, i / map.width))
	sim.update_cell_kinds(cells)
