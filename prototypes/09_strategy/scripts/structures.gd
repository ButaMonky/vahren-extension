# 体力のある物（城門・家・城壁・世界樹・雪だるま など）を、戦闘の計算に「動かないユニット」として入れる。
#   物の定義に hp があると、置かれた物ごとに1体の動かないユニットができる（景観物は scenery.gd が扱う）
#   持ち主：置いた物の team（0 青 / 1 赤）。書いていなければ「どちらでもない」（2）
#   敵が自分から狙うか：定義の siege_target（城門など）。狙わない物も、命令や範囲の攻撃（マップギミックなど）で傷つく
#   体力が減ると状態が変わる：damaged（傷）→ burning（燃える。burnable の物だけ）→ broken（壊れた）
#   壊れると、物の性質が定義の broken の中身に変わる（通れる・瓦礫の高さ など）。城壁が崩れると瓦礫の上を通れる
#   燃え移り（#3119）：燃えている物の足元から FIRE_REACH マス以内に、定義の fire_spread（0〜100）を持つ燃える物があれば、
#     1秒ごとに fire_spread % の見込みで火が移る（体力を燃え始めの割合のすぐ下まで減らす。景観物は火を付ける）。
#     雨・嵐・雪の間は見込みが下がる（WEATHER_DAMP。天気の強さに合わせる）。見込みの判定は刻みと番号から作る数で決め、乱数は引かない。
#   イベント・Lua から（#3120）：lua_apply（止める・子を出さない・状態・壊す）と lua_read（ユニット番号・状態）。
# 結果は刻みごとの体力だけで決まるので、同じ種なら同じ結果になる。
extends RefCounted

const MapAnimClip := preload("res://scripts/map_anim_clip.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const Transitions := preload("object_transitions.gd")
const ObjectShots := preload("res://scripts/object_shots.gd")   # 瓦礫の体力（#3117 の続き）

const DAMAGED := 0.6         # これより体力の割合が下がると「傷」
const CHECKPOINT_STATES := ["normal", "damaged", "burning", "broken"]
const BURNING := 0.35        # これより下がると「燃える」（burnable の物）
const FIRE_REACH := 1        # 燃え移る距離（足元のマスどうしの、縦横斜めのマス数）
const WEATHER_DAMP := {"rain": 0.4, "storm": 0.4, "snow": 0.25}   # 天気がいちばん強いときの燃え移りやすさの倍率
const LUA_STOPPED := 1       # lua_flag_rows の印：止めている
const LUA_HIDE := 2          # 子を出さない
const LUA_EVENT := 4         # 状態をイベントから変えた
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
var _fire_built := false     # 燃え移りの組（_fire_targets）を作ったか。物の一覧が変わったら作り直す
var _fire_targets: Array = []  # {"ref": 番号, "near": 近くの燃える物の番号, "chance": %}。番号は耐久物 k、景観物 i は -1-i
var _lua_flags := {}         # イベント・Lua で印を変えた置いた物の番号 → 変える前の印（途中保存に入れる。#3120）
var _lua_warned := {}        # 見つからない名前の警告を1回だけにする
var _pending_cells: Array[Vector2i] = []   # イベントで形が変わった体力の無い物のマス（次の step で地図に入れる）
var _rubble := 0             # 削れる途中の瓦礫（list の "rubble" の印）の数。0 なら刻みごとに見ない（#3117 の続き）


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
	_fire_built = false
	_rubble = 0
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
	_fire_built = false
	_rubble = 0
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
	_fire_built = false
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
		list[i].erase("event_state")   # イベントで変えた状態は restore_lua_flags が戻す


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
		if s.has("event_state") and String(s.event_state) != st:
			s.erase("event_state")   # イベントで変えた状態より前へ戻った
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
		if now == "broken" or ob.has("_event_state"): continue   # イベントで変えた状態は天気・季節で戻さない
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
	# walls：爆風は壁（弾を止める物・橋の板）を越えない（#3117 の続き。止める物も下を通れる橋も無い地図では今までと同じ）
	var h := {"shape": "circle", "center": center, "radius": float(b.radius), "t0": int(sim.tick), "t1": int(sim.tick) + dur,
		"dps": float(b.damage) / (float(dur) / rate), "hit_fly": true, "walls": true}
	var native_h := h.duplicate()
	native_h.t0 = int(h.t0) - int(sim._rewound_ticks)
	native_h.t1 = int(h.t1) - int(sim._rewound_ticks)
	sim.native.add_hazard(native_h)
	sim.scenery.add_hazard(h, sim.native)   # 景観物（木など）も壁の向こうには当たらない
	sim.view_events.append({"type": "object_blast", "center": center, "radius": float(b.radius), "sound": String(def.get("blast_sound", ""))})
	sim.rewind_cut("物の爆発")


# 瓦礫の体力（#3117 の続き、定義の broken の rubble_hp）。壊れた後も弾を止める瓦礫に書いてあれば、C++ に体力と守りを入れる
func _start_rubble(s: Dictionary) -> void:
	var r := ObjectShots.rubble_of(s.ob.def, bool((s.ob as Dictionary).get("_burnt", false)))
	if r.is_empty() or sim.native == null or not sim.native.has_method("set_rubble"): return
	sim.native.set_rubble(int(s.unit), float(r[0]), float(r[1]))
	s["rubble"] = true
	_rubble += 1


# C++ が削りきった瓦礫に rubble_cleared を付け、物の値を送り直す（そのマスを弾が通る）。
#   絵は表示側へ object_state（state "cleared"）で知らせて変える：定義の cleared_image があればその絵、無ければ描かない。
func _step_rubble() -> void:
	var cleared := false
	for k in list.size():
		var s: Dictionary = list[k]
		if not s.get("rubble", false) or float(sim.native.rubble_left(int(s.unit))) != 0.0: continue
		s.erase("rubble")
		_rubble -= 1
		(s.ob as Dictionary)["rubble_cleared"] = true
		cleared = true
		sim.view_events.append({"type": "object_state", "index": k, "state": "cleared", "map": sim.map})
	if cleared:
		ObjectShots.send(sim)
		sim.rewind_cut("瓦礫が削れた")


# 途中保存から戻した後：削れる途中の瓦礫の印を、C++ の残りの体力から作り直す
func relink_rubble() -> void:
	_rubble = 0
	for s: Dictionary in list:
		s.erase("rubble")
		if String(s.state) != "broken" or sim.native == null or not sim.native.has_method("rubble_left"): continue
		if float(sim.native.rubble_left(int(s.unit))) > 0.0:
			s["rubble"] = true
			_rubble += 1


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
	if not _pending_cells.is_empty():
		broken_cells.append_array(_pending_cells)
		_pending_cells.clear()
	if not _fire_built: _build_fire()
	if not _fire_targets.is_empty(): _step_fire()
	if _rubble > 0: _step_rubble()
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
		# 当たると光る・揺れる（定義の hit_flash・hit_shake）：見た目だけの知らせ。同じ物は 0.1 秒に 1 回まで
		if (def.has("hit_flash") or def.has("hit_shake")) and now_hp < float(s.get("last_hp", now_hp)) - 0.01 \
				and int(sim.tick) - int(s.get("flash_at", -1000)) >= maxi(1, int(int(sim.rules.get("tick_rate", 30)) * 0.1)):
			s["flash_at"] = int(sim.tick)
			sim.view_events.append({"type": "object_hit", "index": k, "map": sim.map})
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
		if st == "normal" and s.has("event_state"):
			st = String(s.event_state)   # イベントから変えた状態（#3120）。体力の状態が通常の間だけ
		elif st == "normal" and def.has("custom_states"):
			var env := ObjectStates.env_state(def, String(sim.weather.kind), String(sim.season))
			if env != "": st = env
		if st == s["state"] or (st == "damaged" and s["state"] == "burning"):
			continue
		var was_burning: bool = s["state"] == "burning"
		var was_shaped := ObjectStates.changes_shape(def, String(s["state"]))   # 前の状態で形が変わっていた（戻すときもマスを見直す）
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
			if st == "broken": _start_rubble(s)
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
		if st == "broken" or not replacement.is_empty() or was_shaped or ObjectStates.changes_shape(ob.def, st):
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


# ---- 燃え移り（#3119） ----

# 燃えている物から近くの fire_spread の物へ移る組を、物の一覧が変わったときに1回だけ作る。
#   fire_spread の物が無い地図では、足元のマスの表も作らずに空のまま（毎刻みの費用なし）。
func _build_fire() -> void:
	_fire_built = true
	_fire_targets.clear()
	var map = sim.map
	var wanted: Array = []   # [番号, fire_spread]
	for k in list.size():
		var def: Dictionary = list[k].ob.def
		if spread_of(def) > 0.0 and bool(def.get("burnable", false)) and not def.get("scenery", false):
			wanted.append([k, spread_of(def)])
	var scenery_list: Array = sim.scenery.list if sim.scenery != null else []
	for i in scenery_list.size():
		var def: Dictionary = scenery_list[i].ob.def
		if spread_of(def) > 0.0 and bool(def.get("burnable", false)):
			wanted.append([-1 - i, spread_of(def)])
	if wanted.is_empty():
		return
	# 燃える物の足元のマス → 番号
	var at := {}
	for k in list.size():
		var ob: Dictionary = list[k].ob
		if bool(ob.def.get("burnable", false)) and not ob.def.get("scenery", false):
			for c: Vector2i in map.object_cells(ob):
				if not at.has(c): at[c] = []
				at[c].append(k)
	for i in scenery_list.size():
		var ob: Dictionary = scenery_list[i].ob
		if bool(ob.def.get("burnable", false)):
			for c: Vector2i in map.object_cells(ob):
				if not at.has(c): at[c] = []
				at[c].append(-1 - i)
	for w: Array in wanted:
		var ref: int = w[0]
		var ob: Dictionary = list[ref].ob if ref >= 0 else scenery_list[-1 - ref].ob
		var near := {}
		for c: Vector2i in map.object_cells(ob):
			for dy in range(-FIRE_REACH, FIRE_REACH + 1):
				for dx in range(-FIRE_REACH, FIRE_REACH + 1):
					for other: int in at.get(c + Vector2i(dx, dy), []):
						if other != ref: near[other] = true
		if near.is_empty(): continue
		var refs := PackedInt32Array(near.keys())
		refs.sort()
		_fire_targets.append({"ref": ref, "near": refs, "chance": float(w[1])})


# 1秒ごと：近くに燃えている物があれば、見込みで火を移す。見込みの判定は刻みと番号から作る数（乱数は引かない）
func _step_fire() -> void:
	var rate := int(sim.rules.get("tick_rate", 30))
	var now := int(sim.tick)
	if rate <= 0 or now <= 0 or now % rate != 0 or sim.winner != -1:
		return
	var factor := weather_factor(String(sim.weather.kind), float(sim.weather.strength))
	var salt := int(sim.map.variation_seed)
	for j in _fire_targets.size():
		var row: Dictionary = _fire_targets[j]
		var ref: int = row.ref
		var st := _fire_state(ref)
		if st == "burning" or st == "broken":
			continue
		var lit := false
		for other: int in row.near:
			if _fire_state(other) == "burning":
				lit = true
				break
		if not lit or roll(salt, now, j) >= int(round(float(row.chance) * factor * 100.0)):
			continue
		if ref >= 0:
			_push_below(ref, burning_ratio(list[ref].ob.def))
		else:
			sim.scenery.ignite(-1 - ref)


# 燃え移りの番号の今の状態（耐久物 k か、景観物 -1-i）
func _fire_state(ref: int) -> String:
	if ref >= 0:
		return String(list[ref].state)
	return sim.scenery.life_state(-1 - ref)


# 定義の fire_spread（0〜100 の %）。書いていない・数でなければ 0
static func spread_of(def: Dictionary) -> float:
	var v: Variant = def.get("fire_spread")
	if (v is int or v is float) and is_finite(float(v)):
		return clampf(float(v), 0.0, 100.0)
	return 0.0


# 天気による燃え移りやすさの倍率（雨・嵐・雪で下がる。強さ 0〜1 に合わせて 1 から WEATHER_DAMP へ）
static func weather_factor(kind: String, strength: float) -> float:
	if not WEATHER_DAMP.has(kind):
		return 1.0
	return lerpf(1.0, float(WEATHER_DAMP[kind]), clampf(strength, 0.0, 1.0))


# 刻み・番号から 0〜9999 の数を作る（同じ地図・同じ刻みなら同じ数。戦闘の乱数は進めない）
static func roll(salt: int, tick: int, index: int) -> int:
	var h := ((salt & 0xffff) * 0x27d4eb2d + (tick & 0xffffff) * 0x165667b1 + (index & 0xffff) * 0x61c88647) & 0xffffffff
	h = ((h ^ (h >> 15)) * 0x2c1b3c6d) & 0xffffffff
	h = ((h ^ (h >> 12)) * 0x297a2d39) & 0xffffffff
	h ^= h >> 15
	return h % 10000


# 耐久物 k の体力を、割合 ratio のすぐ下まで減らす（燃え移り・イベントの「燃える」「壊れかけ」）。減らしたら true
func _push_below(k: int, ratio: float) -> bool:
	var u: int = list[k].unit
	if u < 0 or u >= sim.n or sim.alive[u] == 0:
		return false
	var top: float = sim.max_hp[u]
	var goal := ratio * top - 0.5
	if goal < 1.0 or goal / maxf(1.0, top) >= ratio:
		return false   # 体力が少なすぎて、倒さずにはその状態にできない
	var amount: float = float(sim.hp[u]) - goal
	if amount <= 0.0:
		return false
	sim._apply_hp_requests([["damage", u, amount]], -1, [])
	return true


# ---- イベント・Lua から置いた物を変える（#3120） ----

# rows：[["set", 名前, 欄, 値] か ["break", 名前], ...]（skill_hit_lua.gd の tidy の形）。書いた順に適用する
func lua_apply(rows: Array) -> void:
	for row: Variant in rows:
		if not row is Array or (row as Array).size() < 2:
			continue
		var ob: Dictionary = sim.map.object_by_event_name(String(row[1]))
		if ob.is_empty():
			_lua_warn(String(row[1]), "地図に物「%s」がありません（名前が重なっている物も選べません）")
			continue
		if row[0] == "break":
			_lua_break(ob)
		elif row.size() == 4 and row[2] in ["stopped", "hide_children"]:
			_lua_flag(ob, String(row[2]), bool(row[3]))
		elif row.size() == 4 and row[2] == "state":
			_lua_state(ob, String(row[3]))


# 読むだけ：object_unit（体力のある物のユニット番号）・object_state（今の状態の名前）。無ければ null
func lua_read(what: String, name: Variant) -> Variant:
	if not name is String:
		return null
	var ob: Dictionary = sim.map.object_by_event_name(String(name))
	if ob.is_empty():
		return null
	if what == "object_state":
		return ObjectStates.art_state(ob)
	var k := _index_of(ob)
	return int(list[k].unit) if k >= 0 and int(list[k].unit) >= 0 else null


func _index_of(ob: Dictionary) -> int:
	for k in list.size():
		if is_same(list[k].ob, ob): return k
	return -1


func _map_index(ob: Dictionary) -> int:
	var objects: Array = sim.map.objects
	for i in objects.size():
		if is_same(objects[i], ob): return i
	return -1


func _lua_warn(name: String, text: String) -> void:
	if _lua_warned.has(name + text): return
	_lua_warned[name + text] = true
	push_warning("イベントの物の操作: " + (text % name))


# 体力を全部減らして壊す（壊れたときの合図・動き・形の変わり方は普通に壊れたときと同じ）
func _lua_break(ob: Dictionary) -> void:
	var k := _index_of(ob)
	if k >= 0:
		var u: int = list[k].unit
		if list[k].state != "broken" and u >= 0 and u < sim.n and sim.alive[u] != 0:
			sim._apply_hp_requests([["damage", u, float(sim.hp[u]) + 1.0]], -1, [])
		return
	var i: int = sim.scenery.index_of(ob)
	if i >= 0:
		sim.scenery.break_now(i)
		return
	_lua_warn(String(ob.get("event_name", "")), "物「%s」には体力が無いので壊せません")


# 止めている・子を出さない（地図の欄と同じ印）。画面には object_flags で知らせる
func _lua_flag(ob: Dictionary, key: String, on: bool) -> void:
	if bool(ob.get(key, false)) == on: return
	_remember_flags(ob)
	if on: ob[key] = true
	else: ob.erase(key)
	sim.view_events.append({"type": "object_flags", "ob": ob, "map": sim.map})


func _remember_flags(ob: Dictionary) -> void:
	var i := _map_index(ob)
	if i >= 0 and not _lua_flags.has(i):
		_lua_flags[i] = _flags_of(ob, _index_of(ob))


func _flags_of(ob: Dictionary, k: int) -> int:
	var bits := 0
	if bool(ob.get("stopped", false)): bits |= LUA_STOPPED
	if bool(ob.get("hide_children", false)): bits |= LUA_HIDE
	if (k >= 0 and list[k].has("event_state")) or ob.has("_event_state"): bits |= LUA_EVENT
	return bits


# 状態を変える。normal は戻す、damaged・burning は体力を減らす、broken は壊す、足せる状態はそのまま付ける
func _lua_state(ob: Dictionary, st: String) -> void:
	var def: Dictionary = ob.def
	var name := String(ob.get("event_name", ""))
	if st == "broken":
		_lua_break(ob)
		return
	var k := _index_of(ob)
	var custom := st != "normal" and not st in ObjectStates.STATES and ObjectStates.known_state(def, st)
	if k >= 0:
		match st:
			"normal":
				if list[k].has("event_state"):
					_remember_flags(ob)
					list[k].erase("event_state")
			"damaged":
				_push_below(k, damaged_ratio(def))
			"burning":
				if bool(def.get("burnable", false)): _push_below(k, burning_ratio(def))
				else: _lua_warn(name, "物「%s」は燃えない物です（定義の burnable）")
			_:
				if custom:
					_remember_flags(ob)
					list[k].event_state = st
				else: _lua_warn(name + st, "物「%s」に無い状態です")
		return
	var i: int = sim.scenery.index_of(ob)
	if i >= 0:
		if st == "burning": sim.scenery.ignite(i)
		else: _lua_warn(name, "景観物「%s」は燃やす・壊すだけです")
		return
	if st == "normal" or custom:
		_set_plain_state(ob, st)
	else:
		_lua_warn(name + st, "物「%s」には体力が無いので、その状態にできません")


# 体力の無い物の状態を変える（形が変わるなら次の step で地図に入れる）
func _set_plain_state(ob: Dictionary, st: String) -> void:
	var now := String(ob.get("state", ""))
	if now == "broken": return
	_remember_flags(ob)
	var def: Dictionary = ob.def
	if now != "" and ObjectStates.changes_shape(def, now): _pending_cells.append_array(sim.map.object_cells(ob))
	if st == "normal":
		ob.erase("state")
		ob.erase("_event_state")
		_env_key = ""   # 天気・季節の状態を次の step で見直す
	else:
		ob["state"] = st
		ob["_event_state"] = true
	if st != "normal" and ObjectStates.changes_shape(def, st): _pending_cells.append_array(sim.map.object_cells(ob))
	sim.view_events.append({"type": "object_state", "ob": ob, "state": st, "map": sim.map})


# 途中保存の行：[地図の物の番号, 印]（イベントで変えた物だけ、番号の順）
func lua_flag_rows() -> Array:
	var rows: Array = []
	var keys := _lua_flags.keys()
	keys.sort()
	for i: int in keys:
		var ob: Dictionary = sim.map.objects[i]
		rows.append([i, _flags_of(ob, _index_of(ob))])
	return rows


# 途中保存から戻す。今の戦闘でイベントが変えた物は先に元へ戻す。形の崩れた行は捨てる
func restore_lua_flags(rows: Variant) -> void:
	var objects: Array = sim.map.objects
	for i: int in _lua_flags:
		if i < objects.size(): _put_flags(objects[i], _lua_flags[i])
	_lua_flags.clear()
	if not rows is Array: return
	for row: Variant in rows:
		if not row is Array or (row as Array).size() != 2 or not (row[0] is int or row[0] is float) or not (row[1] is int or row[1] is float):
			continue
		var i := int(row[0])
		if i < 0 or i >= objects.size(): continue
		if not _lua_flags.has(i): _lua_flags[i] = _flags_of(objects[i], _index_of(objects[i]))
		_put_flags(objects[i], int(row[1]))


func _put_flags(ob: Dictionary, bits: int) -> void:
	for pair: Array in [["stopped", LUA_STOPPED], ["hide_children", LUA_HIDE]]:
		if (bits & int(pair[1])) != 0: ob[pair[0]] = true
		else: ob.erase(pair[0])
	var k := _index_of(ob)
	var event := (bits & LUA_EVENT) != 0
	if k >= 0:
		if event and String(list[k].state) != "normal" and String(list[k].state) not in ObjectStates.STATES: list[k].event_state = list[k].state
		else: list[k].erase("event_state")
	elif event and ob.has("state"):
		ob["_event_state"] = true
	else:
		ob.erase("_event_state")
