# 戦場の木など、部隊から狙われない景観物の体力と火を管理する。
# 番号は地図の物の順。地形が変わっても新しく配置せず、範囲攻撃と火だけを受け取る。
extends RefCounted

const Structures := preload("res://scripts/structures.gd")
const Transitions := preload("res://scripts/object_transitions.gd")

var list: Array[Dictionary] = []
var _map
var _by_cell := {}        # 足元のマス番号 → 景観物の番号の配列
var _hazards: Array[Dictionary] = []
var _area_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _area_damage := {}
var _ignite := {}         # 次の刻みに着火する番号
var _burning := {}        # 燃焼中の番号 → 毎秒減る体力
var _rng := RandomNumberGenerator.new()
var signals: Array[String] = []   # この刻みに壊れた物の合図（定義の break_signal）。呼び出し元が受け取って空にする


# 戦闘開始と地図切り替えのときに呼ぶ。部隊・部隊用の乱数には触れない。
func setup(map) -> void:
	_map = map
	list.clear()
	_by_cell.clear()
	_hazards.clear()
	_area_cells.clear()
	_area_damage.clear()
	_ignite.clear()
	_burning.clear()
	_rng.seed = int(map.variation_seed) ^ 0x5343454e
	for ob in map.objects:
		var def: Dictionary = ob["def"]
		if not def.get("scenery", false) or not def.has("hp") or def.get("ghost", false): continue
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
# walls の印（物の爆発 break_blast）があれば、爆風は壁（弾を止める物・橋の板）の向こうの景観物に当たらない
#   （#3117 の続き。native の blast_reaches_point で中心から足元への線を見る。止める物も下を通れる橋も無い地図ではいつも届く）。
func add_hazard(hazard: Dictionary, native: Object = null) -> void:
	if float(hazard.dps) <= 0.0: return
	var walls := bool(hazard.get("walls", false)) and String(hazard.get("shape", "")) == "circle" \
			and native != null and native.has_method("blast_reaches_point")
	var numbers := PackedInt32Array()
	for i in list.size():
		if not _map.in_zone(hazard, list[i].pos): continue
		if walls and not native.blast_reaches_point(hazard.center, list[i].pos): continue
		numbers.append(i)
	if not numbers.is_empty():
		_hazards.append({"t0": hazard.t0, "t1": hazard.t1, "dps": hazard.dps, "numbers": numbers})


# 範囲技を使った刻みだけ調べる。台本の円と同じく、物の足元の点が円の内側かを比べる。
func add_area_impacts(impacts: PackedFloat32Array) -> void:
	if impacts.is_empty() or list.is_empty():
		return
	if _area_cells.is_empty():
		for i in list.size():
			var cell: Vector2i = _map.cell_of(list[i].pos)
			var numbers: PackedInt32Array = _area_cells.get(cell, PackedInt32Array())
			numbers.append(i)
			_area_cells[cell] = numbers
	for k in range(0, impacts.size(), 4):
		var center := Vector2(impacts[k], impacts[k + 1])
		var half_size := Vector2.ONE * impacts[k + 2]
		var low: Vector2i = _map.cell_of(center - half_size)
		var high: Vector2i = _map.cell_of(center + half_size)
		var squared := impacts[k + 2] * impacts[k + 2]
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := Vector2i(x, y)
				if not _area_cells.has(cell):
					continue
				for i: int in _area_cells[cell]:
					if center.distance_squared_to(list[i].pos) <= squared:
						_area_damage[i] = float(_area_damage.get(i, 0.0)) + impacts[k + 3]


# 配置番号と足元は初期のままなので、途中で変わる値と当たり判定の順を保存する。
func checkpoint_state() -> Dictionary:
	var hp := PackedFloat64Array()
	var life := PackedStringArray()
	for item: Dictionary in list:
		hp.append(item.hp)
		life.append(String(item.get("life_state", "")))
	return {"hp": hp, "life": life, "rng": _rng.state, "ignite": _ignite,
		"burning": _burning, "hazards": _hazards, "area_damage": _area_damage}


# 値を全て確認してから、初期位置の索引を残したまま復元する。
func checkpoint_valid(state: Variant) -> bool:
	if not state is Dictionary or not state.get("hp") is PackedFloat64Array \
			or not state.get("life") is PackedStringArray or state.hp.size() != list.size() \
			or state.life.size() != list.size() or not state.get("rng") is int \
			or not state.get("ignite") is Dictionary or not state.get("burning") is Dictionary \
			or not state.get("hazards") is Array or not state.get("area_damage") is Dictionary:
		return false
	for i in list.size():
		var hp: float = state.hp[i]
		var life: String = state.life[i]
		if not is_finite(hp) or hp < 0.0 or hp > float(list[i].max_hp) \
				or (life != "" and life not in Structures.CHECKPOINT_STATES) \
				or ((hp == 0.0) != (life == "broken")):
			return false
	for id: Variant in state.ignite:
		if not _checkpoint_id(id) or state.ignite[id] != true:
			return false
	for quantities: Dictionary in [state.burning, state.area_damage]:
		for id: Variant in quantities:
			if not _checkpoint_id(id) or not _checkpoint_quantity(quantities[id]):
				return false
	for hazard: Variant in state.hazards:
		if not hazard is Dictionary or not hazard.get("t0") is int or not hazard.get("t1") is int \
				or not _checkpoint_quantity(hazard.get("dps")) or not hazard.get("numbers") is PackedInt32Array \
				or hazard.numbers.size() > list.size():
			return false
		var previous := -1
		for id: int in hazard.numbers:
			if id <= previous or id >= list.size():
				return false
			previous = id
	return true


func _checkpoint_id(id: Variant) -> bool:
	return id is int and id >= 0 and id < list.size()


static func _checkpoint_quantity(value: Variant) -> bool:
	return value is float and is_finite(value) and value >= 0.0


func restore_checkpoint(state: Dictionary) -> void:
	for i in list.size():
		var item := list[i]
		item.hp = state.hp[i]
		if state.life[i] == "":
			item.erase("life_state")
		else:
			item.life_state = state.life[i]
	_rng.state = state.rng
	_ignite = state.ignite
	_burning = state.burning
	_hazards.assign(state.hazards)
	_area_damage = state.area_damage
	_area_cells.clear()


# 置いた物の番号（景観物でなければ -1）。イベント・Lua から引くとき（#3120）だけ使う
func index_of(ob: Dictionary) -> int:
	for i in list.size():
		if is_same(list[i].ob, ob): return i
	return -1


# 次の刻みに火を付ける（燃え移り #3119・Lua #3120）。燃えない物・壊れた物には何もしない
func ignite(i: int) -> void:
	if i < 0 or i >= list.size() or not list[i].ob.def.get("burnable", false): return
	if life_state(i) == "broken": return
	_ignite[i] = true


# 次の刻みに壊す（Lua の break_object #3120）。体力を全部減らすので、合図・壊れた姿は普通に壊れたときと同じ
func break_now(i: int) -> void:
	if i < 0 or i >= list.size() or life_state(i) == "broken": return
	_area_damage[i] = float(list[i].max_hp) * 2.0 + 1.0


# 今の状態（normal・damaged・burning・broken）
func life_state(i: int) -> String:
	var item: Dictionary = list[i]
	return String(item.get("life_state", item.ob.get("state", "normal")))


# 被弾・着火・燃焼する物だけを番号順に進める。壊れて通行や足場が変わるマスを呼び元へ返す。
func step(tick: int, dt: float, view_events: Array, changed: Array[Vector2i]) -> void:
	if _ignite.is_empty() and _burning.is_empty() and _hazards.is_empty() and _area_damage.is_empty(): return
	var damage := _area_damage
	_area_damage = {}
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
		elif ob.def.get("burnable", false) and (_ignite.has(i) or ratio < Structures.burning_ratio(ob.def)):
			state = "burning"
		elif old == "normal" and ratio < Structures.damaged_ratio(ob.def):
			state = "damaged"
		if state == old: continue
		if state == "broken":
			var signal_id := Structures.break_signal(ob.def)
			if not signal_id.is_empty(): signals.append(signal_id)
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
			# 定義の burn_rate（毎秒の %）があればその値（乱数は同じだけ引き、ほかの物の火を変えない）。
			var rate := _rng.randf_range(0.08, 0.12)
			var fixed: Variant = item.ob.def.get("burn_rate")
			if (fixed is int or fixed is float) and is_finite(float(fixed)) and float(fixed) > 0.0:
				rate = clampf(float(fixed), 0.1, 100.0) / 100.0
			_burning[i] = float(item.max_hp) * rate
		elif state == "broken":
			var props: Dictionary = _map.obj_props(ob)
			if ob.def.get("walkable", false) or props.get("walkable", false) or bool(ob.def.get("passable", true)) != bool(props.get("passable", true)):
				changed.append_array(_map.object_cells(ob))
	_ignite.clear()
