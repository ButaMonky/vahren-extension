# 地図で地形ごとに記述する命令。時刻は戦闘の刻みに換算する。
# 飛行中と足場の上は対象外。火は既存の戦闘の当たり判定を通す。
extends RefCounted

const POISON_EXAMPLE := "毎 1 秒 毒 2 上限 10"
const FIRE_EXAMPLE := "通行 可\n毎 1 秒 火ダメージ 8"
var periods := {}
var poison := PackedInt32Array()
var fire_areas := {}
var fire_ids := {}
var areas_dirty := true
var origin := 0

# 一行ずつ検査し、不正な行があれば台本全体を適用しない。
static func parse(source: String) -> Dictionary:
	var ops := []
	var passable = null
	var line_number := 0
	for raw in source.split("\n"):
		line_number += 1
		var line := raw.get_slice("#", 0).replace("　", " ").replace("\t", " ").strip_edges()
		if line.is_empty():
			continue
		var words := line.split(" ", false)
		var error := ""
		if words[0] == "通行" and words.size() == 2 and words[1] in ["可", "不可"]:
			passable = words[1] == "可"
		elif words.size() not in [5, 7] or words[0] != "毎" or words[2] != "秒":
			error = "「毎 1 秒 火ダメージ 8」または「毎 1 秒 毒 2 上限 10」の形で入力してください"
		elif not words[1].is_valid_float() or not is_finite(words[1].to_float()) or words[1].to_float() < 0.1 or words[1].to_float() > 3600:
			error = "間隔は 0.1～3600 秒です"
		elif not words[4].is_valid_int() or words[4].to_int() < 1 or words[4].to_int() > 10000:
			error = "量は 1～10000 の整数です"
		elif words[3] == "毒" and words.size() == 7 and words[5] == "上限" and words[6].is_valid_int() and words[6].to_int() >= 1 and words[6].to_int() <= 10000:
			ops.append({"kind": "poison", "seconds": words[1].to_float(), "amount": words[4].to_int(), "cap": words[6].to_int()})
		elif words[3] == "火ダメージ" and words.size() == 5:
			ops.append({"kind": "fire", "seconds": words[1].to_float(), "amount": words[4].to_int()})
		else:
			error = "命令名と引数を確認してください。毒の上限は 1～10000 です"
		if not error.is_empty():
			return {"error": "%d 行目：%s" % [line_number, error], "ops": []}
	return {"error": "", "ops": ops, "passable": passable}


# 同じ周期の命令をまとめる。地図を替えたときは周期を新しく数える。
func configure(map, rate: int, base_tick: int) -> void:
	origin = base_tick
	periods.clear()
	fire_ids.clear()
	fire_areas.clear()
	areas_dirty = true
	for id in map.terrain_scripts:
		var source = map.terrain_scripts[id]
		if not source is String:
			continue
		var program := parse(source)
		if not program.error.is_empty():
			push_warning("%s：%s" % [id, program.error])
			continue
		for op in program.ops:
			var period := maxi(1, roundi(float(op.seconds) * rate))
			if not periods.has(period):
				periods[period] = {}
			if not periods[period].has(id):
				periods[period][id] = []
			periods[period][id].append(op)
			if op.kind == "fire":
				fire_ids[id] = true


# 火の地形を連続した四角に束ねる。足場や地形の変更後にだけ作り直す。
func _areas(map) -> void:
	fire_areas.clear()
	var previous := {}
	for y in map.height:
		var next := {}
		var x := 0
		while x < map.width:
			var i: int = y * map.width + x
			var id: String = map.terrain[i]
			x += 1
			if not fire_ids.has(id) or map.obj_walk[i]:
				continue
			var first := x - 1
			while x < map.width and map.terrain[y * map.width + x] == id and not map.obj_walk[y * map.width + x]:
				x += 1
			if not fire_areas.has(id):
				fire_areas[id] = []
			var runs: Array = fire_areas[id]
			var key := Vector2i(first, x)
			var index := runs.size()
			if previous.has(key) and map.terrain[(y - 1) * map.width + first] == id:
				index = previous[key]
				var rect: Rect2i = runs[index]
				rect.size.y += 1
				runs[index] = rect
			else:
				runs.append(Rect2i(first, y, x - first, 1))
			next[key] = index
		previous = next
	areas_dirty = false


# 移動後の位置で本体が判定するように、その刻みだけの火を登録する。
func before_step(sim, tick: int) -> void:
	if fire_ids.is_empty():
		return
	for period: int in periods:
		if (tick - origin) % period != 0:
			continue
		for id in periods[period]:
			if not fire_ids.has(id):
				continue
			var damage := 0
			for op in periods[period][id]:
				if op.kind == "fire":
					damage += int(op.amount)
			if damage == 0:
				continue
			if areas_dirty:
				_areas(sim.map)
			for rect in fire_areas.get(id, []):
				sim.native.add_hazard({"rect": rect, "t0": tick, "t1": tick + 1, "dps": damage * sim.rate()})


# 戦闘の移動が終わった位置で毒を加える。地形を離れた後も蓄積量は維持する。
func after_step(sim) -> void:
	for period: int in periods:
		if (sim.tick - origin) % period != 0:
			continue
		var rules: Dictionary = periods[period]
		for unit in sim.n:
			if not sim.alive[unit] or sim.fly[unit]:
				continue
			var cell: Vector2i = sim.map.cell_of(sim.pos[unit])
			if not sim.map.in_bounds(cell):
				continue
			var i: int = sim.map.idx(cell)
			if sim.map.obj_walk[i] or not rules.has(sim.map.terrain[i]):
				continue
			for op in rules[sim.map.terrain[i]]:
				if op.kind == "poison":
					poison[unit] = maxi(poison[unit], mini(int(op.cap), poison[unit] + int(op.amount)))
