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
const Data := preload("res://scripts/data_loader.gd")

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
var _person_orders: Dictionary[int, Array] = {}
var _first_order_tick := 1
var _result_signals: Dictionary[String, int] = {}
var object_track_changed := false # 下見では物の描画一覧も更新する
var _preview_floods: Array = []
var _preview_slides: Array = []
var _preview_objects: Array[Dictionary] = []
var _preview_changes: Dictionary[int, bool] = {}
var _preview_intervals: Array[Vector2i] = []
var last_preview_flood_tick := -1 # しぶきを出す秒を、表示フレームの到着時刻から独立させる。


# base_tick：台本の「0秒」に当たる刻み（戦闘の途中で地図が切り替わったときは、その刻み）
func setup(p_sim, list: Array, base_tick := 0) -> void:
	sim = p_sim
	map = sim.map
	rate = int(sim.rules["tick_rate"])
	_reset_tracks(list, base_tick)


# 地図の下見にも実戦と同じ地形・物の更新を使う。部隊と戦闘の経路は作らない。
func setup_preview(p_map, list: Array, tick_rate: int) -> void:
	sim = null
	map = p_map
	rate = tick_rate
	_reset_tracks(list, 0)
	_preview_floods = _floods
	_preview_slides = _slides
	_preview_objects = _object_changes
	_set_preview_intervals()
	rewind_preview()


# 入り口で計算した洪水の広がり方を残し、途中経過だけを開き直す。
func rewind_preview() -> void:
	last_preview_flood_tick = -1
	_floods = []
	for prepared: Dictionary in _preview_floods:
		var flood := prepared.duplicate()
		flood.surface = prepared.surface.duplicate()
		flood.done = []
		_floods.append(flood)
	_slides = _preview_slides.duplicate(true)
	_object_changes = _preview_objects.duplicate()
	_preview_changes.clear()
	flooded_recent.clear()
	object_track_changed = false


# 地面や物が変わる区間だけを進める。途中の刻みは順番どおりに適用する。
func advance_preview(first: int, last: int) -> void:
	for interval: Vector2i in _preview_intervals:
		if interval.x > last:
			break
		for tick in range(maxi(first, interval.x), mini(last, interval.y) + 1):
			var flooded_before := flooded_recent.size()
			step(tick)
			if flooded_recent.size() > flooded_before:
				last_preview_flood_tick = tick


# 複数の台本が同じマスを触っても、画面へは最後に一度だけ渡す。
func take_preview_changes() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var indices := _preview_changes.keys()
	indices.sort()
	for i: int in indices:
		cells.append(Vector2i(i % map.width, i / map.width))
	_preview_changes.clear()
	return cells


# 遠い再生位置へ飛んでも、変化のない空白時間を順に調べなくてよい。
func _set_preview_intervals() -> void:
	var intervals: Array[Vector2i] = []
	for flood: Dictionary in _preview_floods:
		intervals.append(Vector2i(flood.t0, maxi(flood.t1, flood.t0 + 1)))
	for slide: Dictionary in _preview_slides:
		if not slide.cells.is_empty():
			intervals.append(Vector2i(slide.first, slide.last))
	for entry: Dictionary in _preview_objects:
		intervals.append(Vector2i(entry.tick, entry.tick))
	intervals.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	_preview_intervals.clear()
	for interval: Vector2i in intervals:
		if _preview_intervals.is_empty() or interval.x > _preview_intervals[-1].y + 1:
			_preview_intervals.append(interval)
		else:
			var previous: Vector2i = _preview_intervals[-1]
			_preview_intervals[-1] = Vector2i(previous.x, maxi(previous.y, interval.y))


func _reset_tracks(list: Array, base_tick: int) -> void:
	_person_orders.clear()
	_first_order_tick = base_tick + 1
	gimmicks.clear()
	_result_signals.clear()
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
		if sim == null:
			continue
		var area_name := String(condition.get("area", ""))
		var object_name := String(condition.get("object", ""))
		var monitor := Trigger.new()
		monitor.prepare(String(condition.lua), String(g.get("name", "台本")))
		_pending.append({"data": g, "area": area_name, "object": object_name, "monitor": monitor,
			"delay": maxi(0, delay)})


func _activate(data: Dictionary, start: int) -> void:
	gimmicks.append({"data": data, "start": start})
	if sim != null:
		_queue_person_orders(data, start, _first_order_tick)
		_queue_result_signal(data, start)
	for tr in data.get("tracks", []):
		match String(tr["type"]):
			"flood":
				_floods.append(_prepare_flood(tr, start))
			"terrain":
				_slides.append(_prepare_slide(tr, start))
			"hazard":
				if sim != null:
					_add_hazard(tr, start)
			"object_change":
				_object_changes.append({"track": tr, "tick": _tick_of(start, float(tr.get("at", 0.0)))})


# まだ発火していない台本の差し替え先も先に画像を用意できるようにする。
func object_change_art_targets() -> Array[String]:
	var targets: Array[String] = []
	for entries: Array in [gimmicks, _pending]:
		for entry: Dictionary in entries:
			for track: Dictionary in entry.data.get("tracks", []):
				if track.get("type") == "object_change":
					var id: Variant = track.get("to", "")
					if id is String and not id.is_empty():
						targets.append(id)
	return targets


# 開始済みの台本だけから、未実行の戦闘命令を組み立て直す。
func restore_person_orders(after_tick: int, base_tick: int) -> void:
	_person_orders.clear()
	_first_order_tick = base_tick + 1
	for entry: Dictionary in gimmicks:
		_queue_person_orders(entry.data, entry.start, after_tick + 1)


# 勝敗を指定する作品だけ、開始時の攻守と人材の対応を保存照合に加える。
static func has_battle_result(programs: Array) -> bool:
	for program: Dictionary in programs:
		for track: Dictionary in program.get("tracks", []):
			if track.get("type") in ["battle_finish", "person_withdraw", "person_follow", "person_release", "person_hold", "person_control"]:
				return true
			if track.get("awakening_persistent") == true and not preload("battle_cutscene.gd").awakening(track).is_empty():
				return true
	return false


static func reserve_requests(programs: Array, areas: Dictionary) -> Dictionary:
	var people := {}
	for program: Dictionary in programs:
		for track: Dictionary in program.get("tracks", []):
			if track.get("type") == "person_arrival" and _valid_person_order(track) and areas.has(track.area):
				var area: Rect2i = areas[track.area]
				if area.has_area():
					people[track.person] = true
	return people


static func _valid_person_order(track: Dictionary) -> bool:
	var time: Variant = track.get("at")
	var person: Variant = track.get("person")
	var area: Variant = track.get("area")
	return ((time is float or time is int) and is_finite(float(time)) and time >= 0 and time <= 9999
		and person is String and not person.is_empty() and area is String and not area.is_empty())


func _queue_person_orders(data: Dictionary, start: int, earliest: int) -> void:
	for track: Dictionary in data.get("tracks", []):
		if track.get("type") == "battle_finish":
			var time: Variant = track.get("at")
			if not ((time is float or time is int) and is_finite(float(time)) and time >= 0 and time <= 9999
				and track.get("side") in ["attack", "defend"]):
				continue
		elif track.get("type") == "deadline_change":
			var time: Variant = track.get("at")
			var seconds: Variant = track.get("seconds")
			if not ((time is float or time is int) and is_finite(float(time)) and time >= 0 and time <= 9999
				and (seconds is float or seconds is int) and is_finite(float(seconds))
				and absf(float(seconds)) <= 3600 and float(seconds) == floorf(float(seconds))):
				continue
		elif track.get("type") in ["person_skill", "defeated_skill", "person_withdraw", "person_follow", "person_release", "person_hold", "person_control"]:
			var time: Variant = track.get("at")
			var person: Variant = track.get("person")
			var target: Variant = track.get("target", "")
			if not ((time is float or time is int) and is_finite(float(time)) and time >= 0 and time <= 9999
				and person is String and not person.is_empty() and target is String):
				continue
			if track.type in ["person_skill", "person_follow"] and target.is_empty():
				continue
			if track.type == "person_hold" and not track.get("hold") is bool:
				continue
			if track.type == "person_control" and not track.get("allow") is bool:
				continue
			if track.type == "defeated_skill" and not track.get("area", "") is String:
				continue
		elif track.get("type") not in ["person_march", "person_arrival", "person_skill_area"] or not _valid_person_order(track):
			continue
		if track.get("type") in ["person_skill", "person_skill_area", "defeated_skill"] and (
			not track.get("skill", "") is String or not track.get("all_members", false) is bool):
			continue
		var due := maxi(_first_order_tick, _tick_of(start, float(track.at)))
		if due >= earliest:
			var orders: Array = _person_orders.get_or_add(due, [])
			orders.append(track)


func _step_person_orders(tick: int) -> void:
	if not _person_orders.has(tick):
		return
	var orders: Array = _person_orders[tick]
	_person_orders.erase(tick)
	# 指示は GDScript 側で消費済み（戻らない）なのに、C++ 側の命令・予約は戻すと消えるので区切る（#1427）。
	if not orders.is_empty():
		sim.rewind_cut("台本の指示")
	for track: Dictionary in orders:
		if track.type == "battle_finish":
			sim.queue_battle_result(track.side)
			continue
		if track.type == "person_follow":
			sim.follow_person(track.person, track.target)
			continue
		if track.type == "person_release":
			sim.stop_following_person(track.person)
			continue
		if track.type == "person_hold":
			sim.set_person_hold(track.person, track.hold)
			continue
		if track.type == "person_control":
			sim.set_person_control(track.person, track.allow)
			continue
		if track.type == "person_withdraw":
			sim.withdraw_person_squad(track.person)
			continue
		if track.type == "deadline_change":
			sim.change_deadline(int(track.seconds))
			continue
		if track.type == "person_skill":
			sim.use_person_skill(track.person, track.target, track.get("skill", ""), track.get("all_members", false))
			continue
		if track.type == "defeated_skill":
			var target_name: String = track.get("target", "")
			var area_name: String = track.get("area", "")
			var point := Vector2.INF
			if target_name.is_empty() and not area_name.is_empty():
				var bounds: Rect2i = map.areas.get(area_name, Rect2i())
				if not bounds.has_area():
					continue
				point = Vector2(bounds.position) + Vector2(bounds.size) * 0.5
			sim.use_defeated_skill(track.person, target_name, point, track.get("skill", ""))
			continue
		var area: Rect2i = map.areas.get(track.area, Rect2i())
		if area.has_area():
			var destination := Vector2(area.position) + Vector2(area.size) * 0.5
			if track.type == "person_arrival":
				sim.deploy_reserve(track.person, destination)
			elif track.type == "person_skill_area":
				sim.use_person_skill_at(track.person, destination, track.get("skill", ""), track.get("all_members", false))
			else:
				sim.march_person(track.person, destination)


# 台本は並び順に1回だけ発動する。対象が同じ待機台本は人数を共有する。
func _activate_pending(tick: int) -> void:
	if _pending.is_empty():
		return
	var remaining: Array[Dictionary] = []
	var counts := {}
	var buildings := {}
	var person_lookup := Callable(sim, "battle_person_state")
	var person_area_lookup := Callable(sim, "battle_person_in_area")
	var chapter_value_lookup := Callable(sim, "battle_chapter_value")
	var growth_lookup := Callable(sim, "battle_person_growth") if sim.has_method("battle_person_growth") else Callable()
	var query_lookup := Callable(sim, "battle_query_read") if sim.has_method("battle_query_read") else Callable()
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
			var destruction_lookup := _object_destroyed.bind(object) if not object.is_empty() else Callable()
			if monitor.evaluate(count[0], count[1], entry.area != "", tick, rate, count[2],
					person_lookup, person_area_lookup, chapter_value_lookup, growth_lookup, destruction_lookup, query_lookup):
				_activate(entry.data, tick + int(entry.delay))
				continue
			problem = monitor.problem
		if problem.is_empty():
			remaining.append(entry)
		else:
			push_warning("ギミック「%s」の開始条件: %s" % [entry.data.get("name", "台本"), problem])
	_pending = remaining


# 破壊を読む条件だけが、現在の配置と戦闘側の状態を照合する。
func _object_destroyed(object: Dictionary) -> bool:
	for structure: Dictionary in sim.structures.list:
		if is_same(structure.ob, object):
			return structure.state == "broken"
	# 景観が別の見た目に変わっても、同じ配置に戦闘側の状態が残る。
	for scenery: Dictionary in sim.scenery.list:
		if is_same(scenery.ob, object):
			return scenery.get("life_state") == "broken"
	return false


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
	var area := _flood_area(tr)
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
	return _flood_progress(tr, start, base, surface, levels, 0, [])


func _flood_area(tr: Dictionary) -> Rect2i:
	var a: Array = tr["area"]
	var area := Rect2i(int(a[0][0]), int(a[0][1]), int(a[1][0]) - int(a[0][0]) + 1, int(a[1][1]) - int(a[0][1]) + 1)
	return area.intersection(Rect2i(0, 0, map.width, map.height))


func _flood_progress(tr: Dictionary, start: int, base: int, surface: Array, levels: Array, level: int, done: Array) -> Dictionary:
	return {"t0": _tick_of(start, float(tr["t0"])), "t1": _tick_of(start, float(tr["t1"])),
		"ease": String(tr.get("ease", "linear")), "rise": int(tr.get("rise", 1)), "base": base,
		"terrain": String(tr.get("terrain", "shallow")), "surface": surface, "levels": levels, "level": level, "done": done}


# 最初の水面と段ごとの順番を保存する。浸水済みの部分は順番と進捗から復元できる。
func checkpoint_flood_state() -> Array:
	var rows: Array = []
	for flood: Dictionary in _floods:
		var source_count: int = flood.surface.size()
		for count: int in flood.done:
			source_count -= count
		var levels: Array[PackedInt32Array] = []
		for ordered: Array in flood.levels:
			levels.append(PackedInt32Array(ordered))
		rows.append({"base": flood.base, "sources": PackedInt32Array(flood.surface.slice(0, source_count)),
			"levels": levels, "level": flood.level, "done": PackedInt32Array(flood.done)})
	return rows


# 発火順と各帯の設定は元の台本から取る。発火時に計算した浸水順だけを記録から戻す。
func checkpoint_floods(rows: Variant, started: Array) -> Variant:
	if not rows is Array:
		return null
	var restored: Array = []
	for program: Dictionary in started:
		for track: Dictionary in program.data.get("tracks", []):
			if track.type != "flood":
				continue
			if restored.size() >= rows.size():
				return null
			var flood := _decode_checkpoint_flood(rows[restored.size()], track, program.start)
			if flood.is_empty():
				return null
			restored.append(flood)
	return restored if restored.size() == rows.size() else null


func _decode_checkpoint_flood(row: Variant, track: Dictionary, start: int) -> Dictionary:
	var rise := maxi(0, int(track.get("rise", 1)))
	if not row is Dictionary or not row.get("base") is int or row.base < -65536 or row.base > 255 \
			or not row.get("sources") is PackedInt32Array or not row.get("levels") is Array \
			or row.levels.size() != rise or not row.get("level") is int or row.level < 0 or row.level > rise \
			or not row.get("done") is PackedInt32Array:
		return {}
	var done: Array = Array(row.done)
	if done.size() != rise and (not done.is_empty() or row.level != 0):
		return {}
	var area := _flood_area(track)
	var visited := {}
	if not _checkpoint_flood_cells(row.sources, area, visited):
		return {}
	var surface: Array[int] = []
	surface.assign(Array(row.sources))
	var levels: Array = []
	for i in rise:
		var ordered: Variant = row.levels[i]
		if not ordered is PackedInt32Array or (row.sources.is_empty() and not ordered.is_empty()) \
				or not _checkpoint_flood_cells(ordered, area, visited):
			return {}
		var count: int = done[i] if i < done.size() else 0
		if count < 0 or count > ordered.size() or (i + 1 < row.level and count != ordered.size()) \
				or (i + 1 > row.level and count != 0):
			return {}
		var cells: Array[int] = []
		cells.assign(Array(ordered))
		levels.append(cells)
		for j in count:
			surface.append(cells[j])
	return _flood_progress(track, start, row.base, surface, levels, row.level, done)


func _checkpoint_flood_cells(cells: PackedInt32Array, area: Rect2i, visited: Dictionary) -> bool:
	if cells.size() > area.size.x * area.size.y - visited.size():
		return false
	var width: int = map.width
	var cell_count: int = width * map.height
	for i: int in cells:
		if i < 0 or i >= cell_count or visited.has(i) or not area.has_point(Vector2i(i % width, i / width)):
			return false
		visited[i] = true
	return true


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
	var first_delay := 2147483647
	var last_delay := -2147483647
	for c in tr["cells"]:
		var cell := Vector2i(int(c[0]), int(c[1]))
		if not map.in_bounds(cell):
			continue
		var i: int = cell.y * map.width + cell.x
		var delay := int(round(float(c[4]) * rate)) if c.size() > 4 else 0
		first_delay = mini(first_delay, delay)
		last_delay = maxi(last_delay, delay)
		cells.append({"i": i, "h0": map.heights[i], "dh": int(c[2]), "terrain": String(c[3]),
			"delay": delay, "switched": false, "finished": false})
	var t0 := _tick_of(start, float(tr["t0"]))
	var duration := maxi(1, roundi(float(tr.get("duration", 1.0)) * rate))
	return {"t0": t0, "dur": duration, "first": t0 + first_delay, "last": t0 + last_delay + duration,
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
	# 流されている間の歩き（#818）。無い欄は今まで通り（"none"）。
	if tr.has("sweep"):
		h["sweep"] = String(tr["sweep"])
	if tr.has("walk_scale"):
		h["walk_scale"] = float(tr["walk_scale"])
	if h["shape"] == "circle":
		h["center"] = Vector2(float(tr["center"][0]), float(tr["center"][1]))
		h["radius"] = float(tr["radius"])
	elif h["shape"] == "flow":
		# 流れ（#817）：道筋の点はマスの番号（マスの中心を通る）。前線は t0 に最初の点を出て道筋に沿って進む。
		var path := PackedVector2Array()
		for p: Variant in tr.get("path", []):
			if p is Array and p.size() >= 2:
				path.append(Vector2(float(p[0]) + 0.5, float(p[1]) + 0.5))
		h["path"] = path
		h["front_speed"] = float(tr.get("front_speed", 0))
		h["width"] = float(tr.get("width", 1))
		h["strength"] = float(tr.get("strength", 0))
		h["tail"] = float(tr.get("tail", 0))
	else:
		var r: Array = tr["rect"]
		h["rect"] = Rect2i(int(r[0][0]), int(r[0][1]), int(r[1][0]) - int(r[0][0]) + 1, int(r[1][1]) - int(r[0][1]) + 1)
	# C++ は自分の刻み（巻き戻しで戻る）と比べるので、巻き戻した分を引いて渡す。景観は物語の時計のまま（#1427）。
	var rewound: int = sim._rewound_ticks
	if rewound == 0:
		sim.native.add_hazard(h)
	else:
		var shifted := h.duplicate()
		shifted.t0 = int(h.t0) - rewound
		shifted.t1 = int(h.t1) - rewound
		sim.native.add_hazard(shifted)
	if h["shape"] != "flow":   # 流れは景観物には当てない（物は動かないので、前線の通過を調べない）
		sim.scenery.add_hazard(h)
	# 記録の後に足した当たり判定は戻すと消えるのに、ギミックの開始は戻らないので区切る。
	sim.rewind_cut("当たり判定のギミック")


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
		if sim != null:
			sim.object_cells_changed.append_array(cells)
			var signal_id := Data.normalize_gimmick_result_signal(entry.track.get("result_signal"))
			if not signal_id.is_empty():
				sim.record_battle_signal(signal_id)
		for cell in cells:
			var i: int = map.idx(cell)
			out[i] = [map.heights[i], ""]
	_object_changes = remaining


# 台本の開始刻みまで合図を保留する。同名なら先に始まる台本の時刻を使う。
func _queue_result_signal(data: Dictionary, start: int) -> void:
	var signal_id: String = data.get("result_signal", "")
	if not signal_id.is_empty():
		_result_signals[signal_id] = mini(start, _result_signals.get(signal_id, start))


func restore_result_signals(after_tick: int) -> void:
	_result_signals.clear()
	for entry: Dictionary in gimmicks:
		if int(entry.start) > after_tick or after_tick == 0:
			_queue_result_signal(entry.data, entry.start)


# ---------- 毎刻み ----------
# 刻み tick の地形の変化を求めて、地図と C++ の計算の両方に入れる
func step(tick: int) -> void:
	_activate_pending(tick)
	if not _result_signals.is_empty():
		for signal_id: String in _result_signals.keys():
			if _result_signals[signal_id] <= tick:
				sim.record_battle_signal(signal_id)
				_result_signals.erase(signal_id)
	var battle = sim
	var out := {}   # マスの番号 → [高さ, 地形（空なら変えない）]
	_step_object_changes(tick, out)
	for f in _floods:
		if battle != null or tick <= maxi(f.t1, f.t0 + 1):
			_step_flood(f, tick, out)
	for sl in _slides:
		if battle != null or (tick >= sl.first and tick <= sl.last):
			_step_slide(sl, tick, out)
	if out.is_empty():
		_step_person_orders(tick)
		return
	var keys: Array = out.keys()
	if battle != null:
		keys.sort()   # 戦闘側の更新は常にマスの番号順。
	var cells := PackedInt32Array()
	for i in keys:
		var v: Array = out[i]
		map.heights[i] = int(v[0])
		if String(v[1]) != "":
			map.terrain[i] = String(v[1])
		if battle == null:
			_preview_changes[i] = true
		else:
			cells.append(i)
			changed.append(Vector2i(i % map.width, i / map.width))
	if battle != null:
		battle.update_cell_kinds(cells)
	_step_person_orders(tick)
