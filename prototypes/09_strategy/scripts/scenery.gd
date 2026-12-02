# 戦場の木など、部隊から狙われない景観物の体力と火を管理する。
# 番号は地図の物の順。地形が変わっても新しく配置せず、範囲攻撃と火だけを受け取る。
extends RefCounted

const Structures := preload("res://scripts/structures.gd")
const Transitions := preload("res://scripts/object_transitions.gd")

var list: Array[Dictionary] = []
var _map
var _by_cell := {}        # 足元のマス番号 → 景観物の番号の配列
var _hazards: Array[Dictionary] = []
var _ignite := {}         # 次の刻みに着火する番号
var _burning := {}        # 燃焼中の番号 → 毎秒減る体力
var _rng := RandomNumberGenerator.new()


# 戦闘開始と地図切り替えのときに呼ぶ。部隊・部隊用の乱数には触れない。
func setup(map) -> void:
	_map = map
	list.clear()
	_by_cell.clear()
	_hazards.clear()
	_ignite.clear()
	_burning.clear()
	_rng.seed = int(map.variation_seed) ^ 0x5343454e
	for ob in map.objects:
		var def: Dictionary = ob["def"]
		if not def.get("scenery", false) or not def.has("hp"): continue
		var number := list.size()
		var a: Array = def.get("anchor", [0.5, 0.5])
		var pos := Vector2(float(ob.x) + float(a[0]) + float(ob.dx), float(ob.y) + float(a[1]) + float(ob.dy))
		list.append({"ob": ob, "hp": float(def.hp), "max_hp": float(def.hp), "pos": pos})
		if not def.get("burnable", false): continue
		var cell: Vector2i = map.cell_of(pos)
		if map.in_bounds(cell):
			var i: int = map.idx(cell)
			if not _by_cell.has(i): _by_cell[i] = []
			_by_cell[i].append(number)
		for zone in map.zones:
			if zone.effect == "burn" and map.in_zone(zone, pos):
				_ignite[number] = true
				break
	terrain_changed(PackedInt32Array(_by_cell.keys()))


# 地形・覆い・足場の変更分だけを調べる。毒沼や水などへ変わっても木の体力は変えない。
func terrain_changed(cells: PackedInt32Array) -> void:
	if _by_cell.is_empty(): return
	for i in cells:
		if not _by_cell.has(i) or _map.obj_walk[i]: continue
		var cell := Vector2i(i % _map.width, i / _map.width)
		for effect in _map.terrain_def(cell).get("effects", []):
			if effect.id == "burn":
				for number in _by_cell[i]: _ignite[number] = true
				break


# 台本の当たり判定を登録する。景観物は動かないので、形の内側にある物を最初に調べる。
func add_hazard(hazard: Dictionary) -> void:
	if float(hazard.dps) <= 0.0: return
	var numbers := PackedInt32Array()
	for i in list.size():
		if _map.in_zone(hazard, list[i].pos): numbers.append(i)
	if not numbers.is_empty():
		_hazards.append({"t0": hazard.t0, "t1": hazard.t1, "dps": hazard.dps, "numbers": numbers})


# 被弾・着火・燃焼する物だけを番号順に進める。壊れて通行や足場が変わるマスを呼び元へ返す。
func step(tick: int, dt: float, view_events: Array, changed: Array[Vector2i]) -> void:
	if _ignite.is_empty() and _burning.is_empty() and _hazards.is_empty(): return
	var damage := {}
	for h in _hazards:
		if tick < h.t0 or tick >= h.t1: continue
		for i in h.numbers:
			damage[i] = float(damage.get(i, 0.0)) + float(h.dps) * dt
	for i in _burning:
		damage[i] = float(damage.get(i, 0.0)) + float(_burning[i]) * dt
	for i in _ignite:
		if not damage.has(i): damage[i] = 0.0
	var numbers := damage.keys()
	numbers.sort()
	for i in numbers:
		var item: Dictionary = list[i]
		var ob: Dictionary = item.ob
		var old := String(item.get("life_state", ob.get("state", "normal")))
		if old == "broken": continue
		item.hp = maxf(0.0, float(item.hp) - float(damage[i]))
		var ratio := float(item.hp) / maxf(1.0, float(item.max_hp))
		var state := old
		if item.hp <= 0.0:
			state = "broken"
			_burning.erase(i)
		elif ob.def.get("burnable", false) and (_ignite.has(i) or ratio < Structures.BURNING):
			state = "burning"
		elif old == "normal" and ratio < Structures.DAMAGED:
			state = "damaged"
		if state == old: continue
		var event := {"type": "scenery_state", "ob": ob, "state": state, "map": _map}
		var replacement := Transitions.replacement(_map, ob, state)
		if replacement.is_empty():
			ob.state = state
		else:
			event["previous_def"] = ob.def
			changed.append_array(_map.object_cells(ob))
			Transitions.replace(_map, ob, replacement)
			changed.append_array(_map.object_cells(ob))
		item.life_state = state
		view_events.append(event)
		if state == "burning":
			# 火の強さを最大体力の毎秒 8〜12% に決める。乱数を使うのは着火した刻みだけ。
			_burning[i] = float(item.max_hp) * _rng.randf_range(0.08, 0.12)
		elif state == "broken":
			var props: Dictionary = _map.obj_props(ob)
			if ob.def.get("walkable", false) or props.get("walkable", false) or bool(ob.def.get("passable", true)) != bool(props.get("passable", true)):
				changed.append_array(_map.object_cells(ob))
	_ignite.clear()
