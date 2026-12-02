# 体力のある物（城門・家・城壁・世界樹・雪だるま など）を、戦闘の計算に「動かないユニット」として入れる。
#   物の定義に hp があると、置かれた物ごとに1体の動かないユニットができる（景観物は scenery.gd が扱う）
#   持ち主：置いた物の team（0 青 / 1 赤）。書いていなければ「どちらでもない」（2）
#   敵が自分から狙うか：定義の siege_target（城門など）。狙わない物も、命令や範囲の攻撃（マップギミックなど）で傷つく
#   体力が減ると状態が変わる：damaged（傷）→ burning（燃える。burnable の物だけ）→ broken（壊れた）
#   壊れると、物の性質が定義の broken の中身に変わる（通れる・瓦礫の高さ など）。城壁が崩れると瓦礫の上を通れる
# 結果は刻みごとの体力だけで決まるので、同じ種なら同じ結果になる。
extends RefCounted

const Transitions := preload("object_transitions.gd")

const DAMAGED := 0.6         # これより体力の割合が下がると「傷」
const BURNING := 0.35        # これより下がると「燃える」（burnable の物）

# 計算本体がこの係を所有するので、逆向きの参照では寿命を延ばさない。
var _sim_ref: WeakRef
var sim:
	get: return _sim_ref.get_ref() if _sim_ref != null else null
	set(value): _sim_ref = weakref(value) if value != null else null
var list: Array = []         # {"ob": 物, "unit": ユニットの番号, "state": "normal"/"damaged"/"burning"/"broken"}
var _type_of := {}           # 物の id → 兵種の番号
var swap_teams := false      # 持ち主の 0 と 1 を入れ替える（戦略で守り側が青のとき）


# 兵種の登録（native.begin の前に呼ぶ）
func add_types(map, types: Array, type_ids: Array) -> void:
	for ob in map.objects:
		var def: Dictionary = ob["def"]
		if not def.has("hp") or def.get("scenery", false) or _type_of.has(String(ob["id"])):
			continue
		var cells: Array = def.get("cells", [[0, 0]])
		var r := 0.45 * sqrt(float(cells.size()))
		var t := {"name": String(def.get("name", ob["id"])), "hp": float(def["hp"]), "atk": 0, "def": float(def.get("armor", 2)),
			"range": 0.0, "ranged": false, "cooldown": 1.0, "speed": 0.0, "move": "foot", "radius": r, "chip": {}}
		_type_of[String(ob["id"])] = types.size()
		types.append(t)
		type_ids.append("物:" + String(ob["id"]))
		sim.native.add_unit_type(t)


# 物ごとに動かないユニットを置く（native.begin の後、finish_setup の前）
func add_units(map) -> void:
	for ob in map.objects:
		var def: Dictionary = ob["def"]
		if not def.has("hp") or def.get("scenery", false):
			continue
		var anchor: Array = def.get("anchor", [0.5, 0.5])
		var p := Vector2(float(ob["x"]) + float(anchor[0]), float(ob["y"]) + float(anchor[1]))
		var team := int(ob.get("team", 2))
		if swap_teams and team < 2:
			team = 1 - team
		var sid: int = sim.native.add_squad(team, _type_of[String(ob["id"])], p, Vector2(1, 0))
		sim.native.set_squad_hold(sid, true)
		list.append({"ob": ob, "squad": sid, "unit": -1, "state": String(ob.get("state", "normal"))})


# finish_setup の後：ユニットの番号を覚えて、動かない印を付ける
func link_units() -> void:
	for s in list:
		s["unit"] = sim.squad_leader[s["squad"]]
		sim.native.set_unit_flags(s["unit"], true, bool(s["ob"]["def"].get("siege_target", false)))


# 刻みごとに体力を見て、状態を変える。壊れたら地図の物を変える
func step(broken_cells: Array[Vector2i] = []) -> void:
	for k in list.size():
		var s: Dictionary = list[k]
		if s["state"] == "broken":
			continue
		var u: int = s["unit"]
		var def: Dictionary = s["ob"]["def"]
		var ratio: float = sim.hp[u] / maxf(1.0, sim.max_hp[u])
		var st := "normal"
		if sim.alive[u] == 0 or sim.hp[u] <= 0.0:
			st = "broken"
		elif ratio < BURNING and bool(def.get("burnable", false)):
			st = "burning"
		elif ratio < DAMAGED:
			st = "damaged"
		if st == s["state"] or (st == "damaged" and s["state"] == "burning"):
			continue
		s["state"] = st
		var ob: Dictionary = s["ob"]
		var replacement := Transitions.replacement(sim.map, ob, st)
		if replacement.is_empty():
			ob["state"] = st
		else:
			broken_cells.append_array(sim.map.object_cells(ob))
			Transitions.replace(sim.map, ob, replacement)
			if st != "broken":
				sim.native.set_unit_flags(u, true, bool(ob.def.get("siege_target", false)))
		var event := {"type": "object_state", "index": k, "state": st}
		if not replacement.is_empty():
			event["previous_def"] = def
		sim.view_events.append(event)
		if st == "broken" or not replacement.is_empty():
			broken_cells.append_array(sim.map.object_cells(ob))
	if broken_cells.is_empty():
		return
	# 壊れた物の性質（通れる・瓦礫の高さ）を地図に入れて、計算にも知らせる
	sim.map.rebuild_objects()
	var cells := PackedInt32Array()
	var seen := {}
	for c in broken_cells:
		if not sim.map.in_bounds(c) or seen.has(c):
			continue
		seen[c] = true
		var i: int = sim.map.idx(c)
		cells.append(i)
	sim.update_cell_kinds(cells)
	sim.object_cells_changed.append_array(broken_cells)
