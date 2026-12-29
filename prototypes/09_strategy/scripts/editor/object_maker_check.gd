# 「物を作る」の下書きを保存の前に確かめる。画面を持たない計算だけの係（試験から直接呼べる）。
#   problems()：直すべき所の一覧。level が "error" のものがあると保存しない。"warn" は保存できるが効かない設定の案内
#   state_props()：状態（通常・壊れかけ・燃える・壊れた）ごとに、戦闘での通れるか・足場・高さ・使う定義を返す
#     戦闘の決まり（battle_map.gd の obj_props・object_transitions.gd・structures.gd）と同じ順で選ぶ
extends RefCounted

const ObjectStates := preload("res://scripts/object_states.gd")
const ObjectUnder := preload("res://scripts/object_under.gd")   # 下をくぐれる物（#49）
const ObjectShots := preload("res://scripts/object_shots.gd")   # 瓦礫の体力（#3117 の続き）
const STATES := ObjectStates.STATES
const STATE_NAMES := ObjectStates.NAMES


# 下をくぐれる（under、#49）の設定が効くか。足場が無い・どのマスの足場も下のすき間より低いなら知らせる
static func _check_under(draft: Dictionary, cells: Array, out: Array) -> void:
	var clearance := ObjectUnder.clearance_of(draft.get("under"))
	if clearance < 0: return
	var whole := bool(draft.get("walkable", false))
	var top := -1
	var footing: Variant = draft.get("footing", {})
	for c: Variant in cells:
		if not c is Array or (c as Array).size() < 2: continue
		var v: Variant = (footing as Dictionary).get("%d,%d" % [int(c[0]), int(c[1])]) if footing is Dictionary else null
		if v is int or v is float: top = maxi(top, int(v))
		elif whole and not v is String: top = maxi(top, int(draft.get("height", 0)))
	if top < 0:
		out.append(_p("warn", "上に乗れる足場が無いので、「下をくぐれる」は効きません"))
	elif top < clearance:
		out.append(_p("warn", "足場がいちばん高い所でも %d で、下のすき間 %d より低いので、どのマスも下をくぐれません（足場を高くするか、すき間を小さくしてください）" % [top, clearance]))


# draft：編集中の定義。id：その ID。defs：ID → 定義（編集中の世界と地図の定義を合わせたもの）。
# clips：コマ送り素材の ID の集まり（Dictionary のキー）。image_size：絵の大きさ（分からなければ ZERO）。
static func problems(draft: Dictionary, id: String, defs: Dictionary, clips: Dictionary, image_size := Vector2i.ZERO) -> Array:
	var out: Array = []
	if draft.is_empty():
		return out
	if String(draft.get("name", "")).strip_edges().is_empty():
		out.append(_p("error", "名前を入れてください"))
	var cells: Array = draft.get("cells", [])
	if cells.is_empty():
		out.append(_p("error", "足元のマスを1つ以上選んでください"))
	elif not has_cell(cells, 0, 0):
		out.append(_p("warn", "左上のマス（置いた位置）が足元に入っていません。置いた所から離れた所を占めます"))
	var has_art := draft.has("image") or draft.has("atlas") or draft.has("block") or draft.has("paint") or draft.has("anim")
	if not has_art:
		out.append(_p("warn", "絵がありません。「画像を取り込む…」で絵を選ぶまで、地図では見えない物になります"))
	if draft.has("foot") and image_size != Vector2i.ZERO and not draft.has("block"):
		var foot: Array = draft.foot
		if float(foot[0]) < 0 or float(foot[1]) < 0 or float(foot[0]) > image_size.x or float(foot[1]) > image_size.y:
			out.append(_p("warn", "足元の点が絵の外にあります（絵は %d×%d）" % [image_size.x, image_size.y]))
	var hp := int(draft.get("hp", 0))
	if hp <= 0:
		var unused: Array = []
		for spec in [["siege_target", "攻める目標"], ["burnable", "燃える"], ["break_anim", "壊れる動き"], ["scenery", "景観物"], ["break_blast", "爆発"], ["break_sound", "壊れる音"], ["hit_sound", "当たった音"],
				["break_signal", "壊れたときの合図"], ["damaged_at", "壊れかけの割合"], ["consti", "耐性"]]:
			if draft.get(spec[0], false): unused.append(spec[1])
		if draft.has("gate"): unused.append("戦闘での門")
		if draft.get("transitions", {}) is Dictionary and not (draft.get("transitions", {}) as Dictionary).is_empty():
			unused.append("別の物へ変える")
		if not unused.is_empty():
			out.append(_p("warn", "体力が0（壊れない）なので、%s は戦闘で効きません" % "・".join(unused)))
	if draft.get("scenery", false):
		if draft.get("siege_target", false):
			out.append(_p("warn", "景観物は部隊から狙われないので、「攻める目標」は効きません"))
		if draft.has("gate"):
			out.append(_p("warn", "景観物は門として扱われません。門にするなら景観物を外してください"))
	if hp > 0 and draft.get("burnable", false) and float(draft.get("burning_at", 35)) >= float(draft.get("damaged_at", 60)):
		out.append(_p("info", "燃え始める体力が壊れかけ以上なので、壊れかけを通らずに燃え始めます"))
	if draft.has("burn_rate") and not draft.get("scenery", false):
		out.append(_p("warn", "燃える速さは景観物だけに効きます（ほかの物は攻撃でだけ体力が減ります）"))
	if draft.get("ghost", false):
		var ignored: Array = []
		for spec in [["hp", "体力"], ["walkable", "足場"], ["footing", "マスごとの足場"], ["gate", "門"], ["siege_target", "攻める目標"]]:
			if draft.get(spec[0], false): ignored.append(spec[1])
		if not bool(draft.get("passable", true)): ignored.append("通れない")
		if not ignored.is_empty():
			out.append(_p("warn", "触れない物なので、%s は戦闘で効きません" % "・".join(ignored)))
	if int(draft.get("move_cost", 0)) > 0 and not bool(draft.get("passable", true)) and not bool(draft.get("walkable", false)) and not draft.has("footing"):
		out.append(_p("warn", "通れない物なので、進む重さは効きません（通れる物・足場の上だけに効きます）"))
	if draft.has("place_on") and not String(draft.place_on) in ["any", "land", "water"]:
		out.append(_p("warn", "置ける場所「%s」は分かりません（land・water・any のどれか）" % String(draft.place_on)))
	if bool(draft.get("directional", false)) and draft.get("dirs") is Dictionary and not (draft.dirs as Dictionary).is_empty():
		var lacking: Array = []
		for k in ["1", "2", "3"]:
			if not ((draft.dirs as Dictionary).get(k, {}) as Dictionary).has("image"): lacking.append(k)
		if not lacking.is_empty():
			out.append(_p("info", "向き %s の絵がありません（元の絵を使います）" % "・".join(lacking)))
	if draft.get("break_events") is Array and not (draft.break_events as Array).is_empty() and String(draft.get("break_anim", "")) == "":
		out.append(_p("warn", "壊れる動きが無いので、コマの音・エフェクトは出ません"))
	if int(draft.get("footprint_change_index", 0)) > 0 and String(draft.get("break_anim", "")) == "":
		out.append(_p("warn", "壊れる動きが無いので、占めるマスが変わるコマは効きません（すぐ変わります）"))
	# 射線（blocks_shots、#3117）・遮蔽（cover、#3118）・火の広がり（fire_spread、#3119）は、どれも戦闘で効く
	# 瓦礫の体力（broken の rubble_hp、#3117 の続き）：壊れた後も弾を止めるのに無ければ案内、止めないのに書いてあれば効かない
	var over := ObjectShots.broken_over(draft, false)
	if hp > 0 and bool(over.get("blocks_shots", false)) and not over.has("rubble_hp"):
		out.append(_p("info", "壊れた後も弾を止めます。瓦礫の体力が無いので、壊れた後はずっと止め続けます（削れて通れるようにするなら瓦礫の体力を入れてください）"))
	elif over.has("rubble_hp") and not bool(over.get("blocks_shots", false)):
		out.append(_p("warn", "壊れた後に弾を止めないので、瓦礫の体力は効きません"))
	if draft.get("light") is Dictionary and float((draft.light as Dictionary).get("strength", 0.8)) <= 0.0:
		out.append(_p("warn", "明かりの強さが0なので、明かりは見えません"))
	var footing: Variant = draft.get("footing", {})
	if footing is Dictionary:
		for key: String in footing:
			var parts := key.split(",")
			if parts.size() != 2 or not has_cell(cells, int(parts[0]), int(parts[1])):
				out.append(_p("warn", "マスごとの足場「%s」が足元の形に入っていません" % key))
	if draft.get("walkable", false) and int(draft.get("height", 0)) <= 0 and int(draft.get("lift", 0)) <= 0:
		# 高さ0の足場は、水など通れない地形の上を歩けるようにする（橋・渡り板）。間違いではないので案内だけ
		out.append(_p("info", "高さ0の足場は、水など通れない地形の上を歩けるようにします（橋・渡り板）。周りより高い所に乗せるなら高さを上げてください"))
	_check_under(draft, cells, out)
	if String(draft.get("gate", "")) == "own":
		out.append(_p("info", "「味方だけ通れる」門は、地図に置いたときの持ち主（青・赤）で決まります。持ち主がいなければ誰も通れません"))
	for key in ["anim", "break_anim"]:
		var clip := String(draft.get(key, ""))
		if not clip.is_empty() and not clips.has(clip):
			out.append(_p("warn", "コマ送り素材「%s」が見つかりません" % clip))
	var custom := ObjectStates.custom_states(draft)
	var custom_ids := custom.map(func(c: Dictionary) -> String: return c.id)
	if draft.get("custom_states") is Array:
		for v in draft.custom_states:
			if not v is Dictionary or not String(v.get("id", "")) in custom_ids:
				out.append(_p("warn", "足せる状態「%s」は読めません（id は小文字の英数字と _、決まった状態の名前と重ねない、合図は 体力の割合・天気・季節・イベント）" % (String(v.get("id", "")) if v is Dictionary else str(v))))
	for c: Dictionary in custom:
		if c.when == "hp" and hp <= 0:
			out.append(_p("warn", "体力が0（壊れない）なので、体力の割合で移る「%s」は戦闘で起きません" % c.name))
		elif c.when == "event":
			out.append(_p("info", "「%s」はイベントから変える状態です（戦闘の Lua の set_object_state(物の名前, \"state\", \"%s\")）" % [c.name, c.id]))
		elif (c.when == "weather" or c.when == "season") and String(c.get(c.when, "")) == "":
			out.append(_p("warn", "「%s」の%sが空です" % [c.name, "天気" if c.when == "weather" else "季節"]))
	var states: Variant = draft.get("states", {})
	if states is Dictionary:
		for st: String in states:
			if st in custom_ids:
				pass
			elif not st in STATES or st == "normal":
				out.append(_p("warn", "状態「%s」は戦闘では起きません（壊れかけ・燃える・壊れた・燃え尽きた、または足せる状態）" % st))
			elif hp <= 0:
				out.append(_p("warn", "体力が0（壊れない）なので、%sの姿は戦闘で使いません" % STATE_NAMES[st]))
			elif st in ["burning", "burnt"] and not draft.get("burnable", false):
				out.append(_p("warn", "燃えない物なので、%sの姿は使いません" % STATE_NAMES[st]))
			var e: Variant = states[st]
			if e is Dictionary and (e as Dictionary).has("cells") and ((e as Dictionary).cells as Array).is_empty():
				out.append(_p("error", "%sの占めるマスが空です" % STATE_NAMES.get(st, ObjectStates.name_of(draft, st))))
	var kids: Variant = draft.get("children", [])
	if kids is Array:
		for spec: Variant in kids:
			if not spec is Dictionary: continue
			if spec.has("id"):
				var cid := String(spec.id)
				if cid == id: out.append(_p("error", "子の物に自分自身は付けられません"))
				elif not defs.has(cid): out.append(_p("warn", "子の物「%s」が見つかりません（戦闘では出ません）" % cid))
				elif (defs[cid] as Dictionary).has("children"): out.append(_p("warn", "子の物「%s」にも子があります。子の子は出ません" % cid))
			elif not String(spec.get("effect", "")) in ["smoke", "fire", "steam"] and not spec.has("preset"):
				out.append(_p("warn", "子に物の ID か煙・火・湯気のどれかを選んでください"))
			if String(spec.get("when", "always")) in ["burning", "broken"] and int(draft.get("hp", 0)) <= 0:
				out.append(_p("warn", "体力が0（壊れない）なので、燃えている間・壊れた後の子は出ません"))
	var transitions: Variant = draft.get("transitions", {})
	if transitions is Dictionary:
		for state: String in transitions:
			var target := String(transitions[state])
			var label := String(STATE_NAMES.get(state, state))
			if target == id:
				out.append(_p("error", "%s の差し替え先が自分自身です" % label))
			elif not defs.has(target):
				out.append(_p("warn", "%s の差し替え先「%s」が見つかりません（戦闘では差し替えません）" % [label, target]))
			elif state == "burning" and not draft.get("burnable", false):
				out.append(_p("warn", "燃えない物なので、燃え始めの差し替えは起きません"))
		var loop := _loop(draft, id, defs)
		if not loop.is_empty():
			out.append(_p("warn", "差し替えが輪になっています（%s）。体力が戻らないまま入れ替わり続けます" % " → ".join(loop)))
	return out


static func has_error(list: Array) -> bool:
	for p in list:
		if p.level == "error": return true
	return false


# 状態ごとの戦闘での性質。
#   戻り値 {"id": 使う定義のID, "def": その定義, "state": 絵に使う状態, "passable", "walkable", "height", "hidden"}
#   差し替えがあれば差し替え先の通常の姿（object_transitions.gd は状態を消して入れ替える）。
#   燃える物でなければ「燃える」は起きないので、壊れかけと同じ姿を返す。景観物が壊れると見えなくなる。
static func state_props(draft: Dictionary, id: String, state: String, defs: Dictionary) -> Dictionary:
	var use_state := state
	var burnable := bool(draft.get("burnable", false))
	if state == "burning" and not burnable:
		use_state = "damaged"
	if state == "burnt" and not burnable:
		use_state = "broken"
	var transitions: Variant = draft.get("transitions", {})
	if use_state != "normal" and int(draft.get("hp", 0)) > 0 and transitions is Dictionary:
		var target := String(transitions.get("broken" if use_state == "burnt" else use_state, ""))
		if not target.is_empty() and target != id and defs.has(target):
			var t: Dictionary = defs[target]
			return {"id": target, "def": t, "state": "normal", "passable": bool(t.get("passable", true)),
				"walkable": bool(t.get("walkable", false)), "height": int(t.get("height", 0)), "hidden": false}
	# 足せる状態（天気・季節・イベント）は体力の無い物にもある
	if use_state == "normal" or (int(draft.get("hp", 0)) <= 0 and use_state in ObjectStates.STATES):
		return {"id": id, "def": draft, "state": "normal", "passable": bool(draft.get("passable", true)),
			"walkable": bool(draft.get("walkable", false)), "height": int(draft.get("height", 0)), "hidden": false}
	# 状態ごとの姿と性質は戦闘と同じ決まり（object_states.gd）で重ねる
	var p := ObjectStates.props(draft, use_state)
	return {"id": id, "def": p, "state": use_state, "passable": bool(p.get("passable", true)),
		"walkable": bool(p.get("walkable", false)), "height": int(p.get("height", 0)),
		"hidden": bool(draft.get("scenery", false)) and use_state in ["broken", "burnt"]}


# 下見のマスごとの通り方：足元のマス → [種類（walk/pass/block）, 足場の高さ]。
# 物全体の性質（view の walkable・passable・height）に、定義の footing（壊れた姿では使わない）を重ねる。
static func cell_kinds(def: Dictionary, view: Dictionary) -> Dictionary:
	var out := {}
	var whole := "walk" if view.get("walkable", false) else ("pass" if view.get("passable", true) else "block")
	# 壊れた姿の def は object_states.gd の props で、書いていない footing が外してある
	var footing: Variant = def.get("footing", {})
	for c in def.get("cells", [[0, 0]]):
		var at := Vector2i(int(c[0]), int(c[1]))
		var kind := whole
		var top := int(view.get("height", 0))
		var v: Variant = footing.get("%d,%d" % [at.x, at.y]) if footing is Dictionary else null
		if v is String and v in ["block", "pass"]: kind = v
		elif v is int or v is float:
			kind = "walk"
			top = int(v)
		out[at] = [kind, top]
	return out


static func _p(level: String, text: String) -> Dictionary:
	return {"level": level, "text": text}


static func has_cell(cells: Array, x: int, y: int) -> bool:
	for c in cells:
		if c is Array and c.size() >= 2 and int(c[0]) == x and int(c[1]) == y: return true
	return false


# 自分から差し替えをたどって自分に戻る輪を探す（見つけた順の名前。無ければ空）。
static func _loop(draft: Dictionary, id: String, defs: Dictionary) -> Array:
	var start: Variant = draft.get("transitions", {})
	if not start is Dictionary: return []
	for state: String in start:
		var path: Array = [String(draft.get("name", id))]
		var seen := {id: true}
		var at := String(start[state])
		for _i in 32:
			if at == id:
				path.append(String(draft.get("name", id)))
				return path
			if at.is_empty() or seen.has(at) or not defs.has(at): break
			seen[at] = true
			var def: Dictionary = defs[at]
			path.append(String(def.get("name", at)))
			var next: Variant = def.get("transitions", {})
			if not next is Dictionary or not (next as Dictionary).has(state): break
			at = String(next[state])
	return []
