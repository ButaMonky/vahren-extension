# 体力のある物（城門・家・城壁・世界樹・雪だるま など）を、戦闘の計算に「動かないユニット」として入れる。
#   物の定義に hp があると、置かれた物ごとに1体の動かないユニットができる（景観物は scenery.gd が扱う）
#   持ち主：置いた物の team（0 青 / 1 赤）。書いていなければ「どちらでもない」（2）
#   敵が自分から狙うか：定義の siege_target（城門など）。狙わない物も、命令や範囲の攻撃（マップギミックなど）で傷つく
#   体力が減ると状態が変わる：damaged（傷）→ burning（燃える。burnable の物だけ）→ broken（壊れた）
#   壊れると、物の性質が定義の broken の中身に変わる（通れる・瓦礫の高さ など）。城壁が崩れると瓦礫の上を通れる
# 結果は刻みごとの体力だけで決まるので、同じ種なら同じ結果になる。
extends RefCounted

const MapAnimClip := preload("res://scripts/map_anim_clip.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const Transitions := preload("object_transitions.gd")

const DAMAGED := 0.6         # これより体力の割合が下がると「傷」
const CHECKPOINT_STATES := ["normal", "damaged", "burning", "broken"]
const BURNING := 0.35        # これより下がると「燃える」（burnable の物）
# 物の定義で変えられる：damaged_at（壊れかけになる体力の %）・burning_at（燃え始める体力の %）・
#   break_signal（壊れたときに章へ送る合図の名前。マップギミックの result_signal と同じ扱い）

# 計算本体がこの係を所有するので、逆向きの参照では寿命を延ばさない。
var _sim_ref: WeakRef
var sim:
	get: return _sim_ref.get_ref() if _sim_ref != null else null
	set(value): _sim_ref = weakref(value) if value != null else null
var list: Array = []         # {"ob": 物, "unit": ユニットの番号, "state": "normal"/"damaged"/"burning"/"broken"/足せる状態}
var _env_objects: Array = [] # 体力の無い物のうち、天気・季節で決まる足せる状態を持つ物（object_states.gd）
var _env_key := ""           # 前に見た天気と季節（変わったときだけ体力の無い物を見直す）
var _type_of := {}           # 通常の物IDまたは守備側の耐久設定 → 兵種の番号
var swap_teams := false      # 持ち主の 0 と 1 を入れ替える（戦略で守り側が青のとき）
var fortification_percent := 100


func configure_fortification(value: Variant) -> void:
	fortification_percent = 100
	if (value is int or value is float) and value >= 25 and value <= 400 and floorf(value) == value:
		fortification_percent = int(value)


# 配置時の陣営1が城の守り手。見ている側に応じた陣営番号の交換より先に判定する。
func _type_key(ob: Dictionary) -> Variant:
	var def: Dictionary = ob.def
	if fortification_percent == 100 or ob.get("team") != 1:
		return String(ob.id)
	var gate: String = def.get("gate", "closed" if def.get("closed_in_battle", false) else "")
	if gate.is_empty() and def.get("category", "") != "城":
		return String(ob.id)
	# 同じIDでも切替先で素材定義が異なるときは、そちらの耐久・防御・大きさを使う。
	return [String(ob.id), float(def.hp), float(def.get("armor", 2)), def.get("cells", [[0, 0]]).size()]


# 兵種の登録（native.begin の前に呼ぶ）
func add_types(map, types: Array, type_ids: Array) -> void:
	for ob in map.objects:
		var def: Dictionary = ob["def"]
		if not def.has("hp") or def.get("scenery", false) or def.get("ghost", false):
			continue
		var key: Variant = _type_key(ob)
		if _type_of.has(key):
			continue
		var cells: Array = def.get("cells", [[0, 0]])
		var r := 0.45 * sqrt(float(cells.size()))
		var t := {"name": String(def.get("name", ob["id"])), "hp": float(def["hp"]), "atk": 0, "def": float(def.get("armor", 2)),
			"range": 0.0, "ranged": false, "cooldown": 1.0, "speed": 0.0, "move": "foot", "radius": r, "chip": {}}
		if key is Array:
			t.hp *= fortification_percent / 100.0
		# 新方式では物も兵種と同じ耐性 consti・魔守り magdef を持てる（BATTLE-VT-COMBAT.md §3）。
		if sim.vt_combat:
			for field: String in ["magdef", "consti"]:
				if def.has(field):
					t[field] = def[field]
		_type_of[key] = types.size()
		types.append(t)
		type_ids.append(("守備物:" if key is Array else "物:") + String(ob["id"]))
		sim.native.add_unit_type(t)
		sim.set_native_vt_type(_type_of[key], t)


# 物ごとに動かないユニットを置く（native.begin の後、finish_setup の前）
func add_units(map, after_switch := false) -> void:
	_env_objects.clear()
	_env_key = ""
	for ob in map.objects:
		var def: Dictionary = ob["def"]
		if not def.has("hp") and not def.get("scenery", false) and ObjectStates.has_env_states(def):
			_env_objects.append(ob)
		if not def.has("hp") or def.get("scenery", false) or def.get("ghost", false):
			continue
		var anchor: Array = def.get("anchor", [0.5, 0.5])
		var p := Vector2(float(ob["x"]) + float(anchor[0]), float(ob["y"]) + float(anchor[1]))
		var team := int(ob.get("team", 2))
		if swap_teams and team < 2:
			team = 1 - team
		var type: int = _type_of[_type_key(ob)]
		var sid: int
		if after_switch:
			sid = sim.native.add_fixed_structure(team, type, p, bool(def.get("siege_target", false)))
		else:
			sid = sim.native.add_squad(team, type, p, Vector2(1, 0))
			sim.native.set_squad_hold(sid, true)
		if sid >= 0:
			list.append({"ob": ob, "squad": sid, "unit": -1, "type": type, "team": team,
				"state": String(ob.get("state", "normal"))})


# 部隊の番号を残したまま、旧地図の耐久物を対象から外す。
func retire_at_switch() -> bool:
	if list.is_empty():
		return true
	var ids := PackedInt32Array()
	for s: Dictionary in list:
		ids.append(s.unit)
	if not sim.native.retire_fixed_structures(ids):
		return false
	sim.siege.plans.clear()
	list.clear()
	return true


# finish_setup の後：ユニットの番号を覚えて、動かない印を付ける
func link_units() -> void:
	for s in list:
		s["unit"] = sim.squad_leader[s["squad"]]
		sim.native.set_unit_flags(s["unit"], true, bool(s["ob"]["def"].get("siege_target", false)))


# 地図上の種類を差し替えても、初期の部隊・ユニットと論理状態は同じ項目に残る。
func checkpoint_state() -> Array:
	var rows: Array = []
	for s: Dictionary in list:
		rows.append([s.squad, s.unit, s.state])
	return rows


# 初期の番号を別の地図候補にも結び直す。兵種の登録はC++初期記録側にある。
func bind_checkpoint_start(map, rows: Array, registered: Dictionary) -> void:
	_type_of = registered.duplicate()
	for ob: Dictionary in map.objects:
		if not ob.def.has("hp") or ob.def.get("scenery", false) or ob.def.get("ghost", false):
			continue
		var row: Array = rows[list.size()]
		var team := int(ob.get("team", 2))
		if swap_teams and team < 2:
			team = 1 - team
		list.append({"ob": ob, "squad": row[0], "unit": row[1], "type": _type_of[_type_key(ob)],
			"team": team, "state": row[2]})


# 現在の戦闘を変更する前に、初期に登録された部隊と保存状態の対応を調べる。
func checkpoint_valid(rows: Variant, relink := false) -> bool:
	if not rows is Array or rows.size() != list.size():
		return false
	var previous_squad := -1
	var previous_unit := -1
	for i in list.size():
		var row: Variant = rows[i]
		if not row is Array or row.size() != 3 or not row[0] is int or not row[1] is int \
				or row[0] <= previous_squad or row[1] <= previous_unit \
				or (not relink and (row[0] != list[i].squad or row[1] != list[i].unit)) \
				or not (row[2] is String and (row[2] in CHECKPOINT_STATES or ObjectStates.known_state(list[i].ob.def, row[2]))):
			return false
		previous_squad = row[0]
		previous_unit = row[1]
	return true


# 読み込んだ計算状態の中にも、同じ陣営と兵種に登録した耐久物があるか確認する。
func checkpoint_matches_units(source, rows: Array) -> bool:
	var info: PackedInt32Array = source.get_unit_info()
	var squads: PackedInt32Array = source.get_squad_state()
	var alive: PackedByteArray = source.get_alive()
	var fixed: PackedByteArray = source.get_fixed_units() if source.has_method("get_fixed_units") else PackedByteArray()
	var placed := {}
	for i in rows.size():
		var row: Array = rows[i]
		var expected: Dictionary = list[i]
		var squad: int = row[0]
		var unit: int = row[1]
		if unit < 0 or unit >= alive.size() or squad < 0 or squad * 4 + 1 >= squads.size() \
				or (not fixed.is_empty() and fixed[unit] != 1) \
				or squads[squad * 4 + 1] != unit or info[unit * 3 + 2] != squad \
				or info[unit * 3] != expected.team or info[unit * 3 + 1] != expected.type \
				or (alive[unit] == 0) != (row[2] == "broken"):
			return false
		placed[unit] = true
	for unit in fixed.size():
		if fixed[unit] != 0 and not placed.has(unit):
			return false
	return true


func restore_checkpoint(rows: Array) -> void:
	for i in list.size():
		list[i].squad = rows[i][0]
		list[i].unit = rows[i][1]
		list[i].state = rows[i][2]


# 巻き戻しの記録用：耐久物の状態の名前だけを list の順に返す（#1427）。
func rewind_states() -> Array:
	var names: Array = []
	for s: Dictionary in list:
		names.append(String(s.state))
	return names


# 巻き戻しで状態の名前を記録の値へ書き戻す（マスが変わる変化は区切りなので名前だけでよい）。
#   戻り値：名前が変わった耐久物の番号（表示の通知に使う）。壊れた物は戻さない。
func apply_rewind_states(names: Array) -> PackedInt32Array:
	var changed := PackedInt32Array()
	if names.size() != list.size():
		return changed
	for k in list.size():
		var s: Dictionary = list[k]
		var st := String(names[k])
		if st == s.state or s.state == "broken" or not (st in CHECKPOINT_STATES or ObjectStates.known_state(s.ob.def, st)):
			continue
		s.state = st
		var ob: Dictionary = s.ob
		if st != "normal" or ob.has("state"):
			ob["state"] = st
		changed.append(k)
	return changed


# 体力の無い物の、天気・季節で決まる足せる状態（#3121）。天気か季節が変わったときだけ見直す
func _step_env(changed_cells: Array[Vector2i]) -> void:
	if _env_objects.is_empty(): return
	var key := "%s|%s" % [String(sim.weather.kind), String(sim.season)]
	if key == _env_key: return
	_env_key = key
	for ob: Dictionary in _env_objects:
		var def: Dictionary = ob.def
		var st := ObjectStates.env_state(def, String(sim.weather.kind), String(sim.season))
		var now := String(ob.get("state", ""))
		if now == "broken": continue
		if (st == "" and (now == "" or now == "normal")) or st == now: continue
		var before_shape := ObjectStates.changes_shape(def, now) if now != "" else false
		if before_shape: changed_cells.append_array(sim.map.object_cells(ob))
		if st == "": ob.erase("state")
		else: ob["state"] = st
		sim.view_events.append({"type": "object_state", "ob": ob, "state": st if st != "" else "normal", "map": sim.map})
		if before_shape or (st != "" and ObjectStates.changes_shape(def, st)):
			changed_cells.append_array(sim.map.object_cells(ob))


# 定義ごとの「壊れかけ」「燃え始め」の体力の割合（0〜1）。書いていなければ決まった値。
static func damaged_ratio(def: Dictionary) -> float:
	return _ratio(def.get("damaged_at"), DAMAGED)


static func burning_ratio(def: Dictionary) -> float:
	return _ratio(def.get("burning_at"), BURNING)


static func _ratio(value: Variant, fallback: float) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return clampf(float(value) / 100.0, 0.0, 1.0)
	return fallback


# 壊れたときの合図の名前（空なら送らない）。
static func break_signal(def: Dictionary) -> String:
	var value: Variant = def.get("break_signal")
	if not value is String: return ""
	var name: String = value.strip_edges().left(64)
	while name.to_utf8_buffer().size() > 64:
		name = name.left(-1)
	return name.strip_edges()


# 壊れたときの爆発（定義の break_blast {"radius": マス, "damage": 与える体力}）。無ければ空
static func blast_of(def: Dictionary) -> Dictionary:
	var v: Variant = def.get("break_blast")
	if not v is Dictionary: return {}
	var r := clampf(float(v.get("radius", 0)), 0.0, 12.0)
	var d := clampf(float(v.get("damage", 0)), 0.0, 99999.0)
	if r <= 0.0 or d <= 0.0: return {}
	return {"radius": r, "damage": d}


# 壊れた物のまわりに、一瞬の当たり判定（ギミックの hazard と同じ）を出す。近くの耐久物・景観物にも当たるので、続けて爆発することもある
func _blast(ob: Dictionary, def: Dictionary) -> void:
	var b := blast_of(def)
	if b.is_empty(): return
	var center := Vector2.ZERO
	var cells: Array[Vector2i] = sim.map.object_cells(ob)
	for c in cells: center += Vector2(c) + Vector2(0.5, 0.5)
	center /= maxf(1.0, float(cells.size()))
	var rate := int(sim.rules.get("tick_rate", 30))
	var dur := maxi(1, roundi(0.2 * rate))
	var h := {"shape": "circle", "center": center, "radius": float(b.radius), "t0": int(sim.tick), "t1": int(sim.tick) + dur,
		"dps": float(b.damage) / (float(dur) / rate), "hit_fly": true}
	var native_h := h.duplicate()
	native_h.t0 = int(h.t0) - int(sim._rewound_ticks)
	native_h.t1 = int(h.t1) - int(sim._rewound_ticks)
	sim.native.add_hazard(native_h)
	sim.scenery.add_hazard(h)
	sim.view_events.append({"type": "object_blast", "center": center, "radius": float(b.radius), "sound": String(def.get("blast_sound", ""))})
	sim.rewind_cut("物の爆発")


# 壊れる動きの何コマ目で占めるマス・通り方を壊れた姿に変えるか（定義の footprint_change_index）。その秒数（0 ならすぐ）
static func shape_delay(def: Dictionary) -> float:
	var index := int(def.get("footprint_change_index", 0))
	var clip_id := String(def.get("break_anim", ""))
	if index <= 0 or clip_id == "": return 0.0
	var clip := MapAnimClip.get_clip(clip_id)
	var times: Array = clip.get("times", [])
	if times.is_empty(): return index / 12.0
	var t := 0.0
	for i in mini(index, times.size()): t += float(times[i])
	return t


# 刻みごとに体力を見て、状態を変える。壊れたら地図の物を変える
func step(broken_cells: Array[Vector2i] = []) -> void:
	var given := broken_cells.size()
	for k in list.size():
		var s: Dictionary = list[k]
		if s.has("shape_due") and int(sim.tick) >= int(s.shape_due):
			# 壊れる動きが決めたコマまで進んだ：ここで壊れた姿の占めるマス・通り方にする
			s.erase("shape_due")
			(s.ob as Dictionary).erase("_shape_pending")
			broken_cells.append_array(sim.map.object_cells(s.ob))
		if s["state"] == "broken":
			continue
		var u: int = s["unit"]
		var def: Dictionary = s["ob"]["def"]
		# 当たったときの音（定義の hit_sound）。体力が減った刻みに、同じ物は 0.3 秒に 1 回まで
		var now_hp: float = sim.hp[u]
		if def.has("hit_sound") and now_hp < float(s.get("last_hp", now_hp)) - 0.01 and int(sim.tick) - int(s.get("hit_at", -1000)) >= int(int(sim.rules.get("tick_rate", 30)) * 0.3):
			s["hit_at"] = int(sim.tick)
			sim.view_events.append({"type": "object_sound", "name": String(def.hit_sound)})
		s["last_hp"] = now_hp
		var ratio: float = sim.hp[u] / maxf(1.0, sim.max_hp[u])
		var st := "normal"
		if sim.alive[u] == 0 or sim.hp[u] <= 0.0:
			st = "broken"
		elif ratio < burning_ratio(def) and bool(def.get("burnable", false)):
			st = "burning"
		elif ratio < damaged_ratio(def):
			st = "damaged"
		if def.has("custom_states"):
			# 足せる状態（#3121）：体力の割合のもの、体力の状態が通常なら天気・季節のもの
			st = ObjectStates.hp_state(def, ratio, st, damaged_ratio(def))
			if st == "normal":
				var env := ObjectStates.env_state(def, String(sim.weather.kind), String(sim.season))
				if env != "": st = env
		if st == s["state"] or (st == "damaged" and s["state"] == "burning"):
			continue
		var was_burning: bool = s["state"] == "burning"
		s["state"] = st
		var ob: Dictionary = s["ob"]
		if st == "broken" and was_burning: ob["_burnt"] = true   # 燃えながら壊れた（定義の states.burnt の姿）
		if st == "broken":
			var signal_id := break_signal(def)
			if not signal_id.is_empty(): sim.record_battle_signal(signal_id)
			_blast(ob, def)
		var replacement := Transitions.replacement(sim.map, ob, st)
		if replacement.is_empty():
			ob["state"] = st
			var delay := shape_delay(def) if st == "broken" else 0.0
			if delay > 0.0:
				ob["_shape_pending"] = true   # 壊れる動きの途中までは、前の占めるマス・通り方のまま
				s["shape_due"] = int(sim.tick) + ceili(delay * float(sim.rules.get("tick_rate", 30)))
		else:
			broken_cells.append_array(sim.map.object_cells(ob))
			Transitions.replace(sim.map, ob, replacement)
			if st != "broken":
				sim.native.set_unit_flags(u, true, bool(ob.def.get("siege_target", false)))
		var event := {"type": "object_state", "index": k, "state": st, "map": sim.map}
		if not replacement.is_empty():
			event["previous_def"] = def
		sim.view_events.append(event)
		if st == "broken" or not replacement.is_empty() or ObjectStates.changes_shape(ob.def, st):
			broken_cells.append_array(sim.map.object_cells(ob))
	_step_env(broken_cells)
	if broken_cells.is_empty():
		return
	# マスが変わるので、巻き戻しはここより前へ戻れない（#1427 の区切り）
	if broken_cells.size() > given:
		sim.rewind_cut("耐久物が壊れた")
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
