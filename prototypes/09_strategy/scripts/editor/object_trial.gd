extends RefCounted
# 物を作るの「試しの戦場」：編集中の物（保存前でもよい）を小さな地図に置き、本物の戦闘画面で動かして確かめる。
#   兵が物のまわりを歩き、後ろに回り込む。被害を与えて壊れ方・燃え方・壊れた後の通り方を見る。
#   夜（明かり）・天気・段差・水・並べる・重ねる を選べる。戦闘画面では B キーで当たり（通れない・足場・重さ）と描く順の点を出し入れする。
#   兵（troops）：弓兵を物の両側に置いて物ごしに撃ち合わせる（矢を止める blocks_shots・物の体力・瓦礫の体力 rubble_hp・遮蔽 cover を見る）、
#     または弓兵に物そのものを狙わせる（体力のある物だけ。試しの間だけ siege_target にする）。弓兵は原作の動き（線を見ずに狙う）で、その場から撃つ。
#   火（fire）：始めに物に火をつける（燃える・体力のある物だけ。AI の台本の on_start で set_object_state）。
#     「物と隣に」は隣にもう一つ置き、燃え移り（fire_spread）を見る（燃え移りの見込みが無い物は、試しの間だけ 100 にした写し）。
#   下をくぐれる橋（under）：歩く兵のとき、橋の上を渡る部隊と橋の下をくぐる部隊が行き来する（AI の台本の ai.move）。
#     地面は橋の下に道（まわりが水なら浅瀬）、両わきに入れない川（渡る部隊が橋の横を歩かず、くぐる部隊が回り込まないように）。
#   兵・火・橋の部隊は地図の _trial_stage（data_loader.gd の apply_trial_stage が戦闘の部隊に入れる）で渡す。既定の選び（歩く兵・火なし）で
#   下をくぐれない物なら _trial_stage は作らず、地図は今までと同じ。
#   作る地図には保存前の定義を入れ、data_loader.gd の take_preview_objects が戦闘で使える形にする。

const BattleMap := preload("res://scripts/battle_map.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const ObjectUnder := preload("res://scripts/object_under.gd")
const W := 22
const H := 18
const CENTER := Vector2i(10, 8)
const EVENT_NAME := "試しの物"   # 火をつける物の event_name（AI の台本から set_object_state で呼ぶ名前）
const ARCHER := "archer"         # 弓兵の兵種（射程 6 マス）
const SOLDIER := "soldier"
const FIRE_COPY_SUFFIX := "__trial_fire"   # 燃え移りの見込みが無い物の、試しの間だけの写しの ID

const OPTIONS := {
	"ground": [["平らな草地", "flat"], ["段差のある地面", "steps"], ["まわりが水", "water"]],
	"time": [["昼", "day"], ["夕方", "evening"], ["夜（明かりを見る）", "night"]],
	"season": [["季節なし", ""], ["春", "spring"], ["夏", "summer"], ["秋", "autumn"], ["冬", "winter"]],
	"weather": [["晴れ", "clear"], ["雨", "rain"], ["雪", "snow"], ["嵐", "storm"]],
	"layout": [["一つ置く", "one"], ["三つ並べる", "row"], ["台の上に重ねる", "stack"], ["たくさん並べる（5×4）", "many"]],
	"damage": [["被害なし（兵が歩くだけ）", "none"], ["少しずつ被害を与える", "slow"], ["すぐ壊す", "fast"]],
	"troops": [["歩く兵だけ（今の通り）", "walk"], ["弓兵が物ごしに撃ち合う", "shoot_across"], ["弓兵が物を狙って撃つ", "shoot_at"]],
	"fire": [["火：なし", "none"], ["物に火をつける", "object"], ["物と隣に火をつける", "spread"]],
}


static func defaults() -> Dictionary:
	return {"ground": "flat", "time": "day", "season": "", "weather": "clear", "layout": "one", "damage": "none", "troops": "walk", "fire": "none"}


# 火をつけられる物か（燃える・体力がある。火は体力を燃え始めの割合まで減らしてつける）
static func can_burn(draft: Dictionary) -> bool:
	return bool(draft.get("burnable", false)) and int(draft.get("hp", 0)) > 0


# 試しの戦場の地図。defs：置ける物の定義（台に使う足場の物を探す）。root・world：保存前の定義の絵を探す場所
static func build(id: String, draft: Dictionary, options: Dictionary, defs: Dictionary, root: String, world: String) -> Dictionary:
	var o := defaults()
	o.merge(options, true)
	var m := BattleMap.blank_dict(W, H, "試しの戦場：%s" % String(draft.get("name", id)))
	m["world"] = world
	var places: Array[Vector2i] = [CENTER]
	if o.layout == "row": places = [CENTER + Vector2i(-4, 0), CENTER, CENTER + Vector2i(4, 0)]
	if o.layout == "many":
		# 煙・明かり・看板を持つ物を大量に置いたときの重さと重なりを見る。物の大きさに合わせて間を空ける
		var size := Vector2i(_size(draft))
		var step := Vector2i(maxi(2, size.x + 1), maxi(2, size.y + 1))
		places = []
		for gy in 4:
			for gx in 5:
				var p := Vector2i(2, 2) + Vector2i(gx * step.x, gy * step.y)
				if p.x + size.x < W - 1 and p.y + size.y < H - 1: places.append(p)
	# 弓兵・火・橋の部隊が相手にする物（並べたときは真ん中の物）
	var target: Vector2i = places[places.size() / 2]
	var walk_under: bool = o.troops == "walk" and not under_cells(draft).is_empty()
	match String(o.ground):
		"steps":
			# 右へ 3 段上がる（段の境目で物が宙に浮かないか、高い所の物が手前に描かれるか）
			for y in H:
				var row := ""
				for x in W: row += "%02x" % (4 + 4 * clampi((x - 6) / 4, 0, 3))
				m.height[y] = row
		"water" when walk_under:
			pass   # 下の _bridge_ground で橋の下を浅瀬にする
		"water":
			m.terrain_palette["w"] = "water"
			for y in range(CENTER.y - 3, CENTER.y + 4):
				var row: String = m.terrain[y]
				m.terrain[y] = row.substr(0, CENTER.x - 6) + "w".repeat(12) + row.substr(CENTER.x + 6)
	if walk_under: _bridge_ground(m, draft, target, o.ground == "water")
	var objects: Array = []
	var base_id := ""
	if o.layout == "stack":
		base_id = stand_id(defs)
		if base_id != "": objects.append({"id": base_id, "x": CENTER.x, "y": CENTER.y})
	var burn: bool = o.fire != "none" and can_burn(draft)
	for p in places:
		var ob := {"id": id, "x": p.x, "y": p.y}
		if int(draft.get("hp", 0)) > 0: ob["team"] = 1
		if burn and p == target: ob["event_name"] = EVENT_NAME
		objects.append(ob)
	var def := draft.duplicate(true)
	var previews := {id: def}
	if burn and o.fire == "spread":
		# 隣にもう一つ置く。燃え移りの見込み（fire_spread）が無い物は、試しの間だけ 100 にした写しを置く
		var size := Vector2i(_size(draft))
		var taken: Array[Rect2i] = []
		for p in places: taken.append(Rect2i(p, size))
		if base_id != "": taken.append(Rect2i(CENTER, Vector2i(_size(defs[base_id]))))
		var spot := _beside(target, size, taken, o.troops != "walk" and size.y > size.x)
		if spot.x >= 0:
			var next_id := id
			if _spread(draft) <= 0.0:
				next_id = id + FIRE_COPY_SUFFIX
				var copy := draft.duplicate(true)
				copy["fire_spread"] = 100
				previews[next_id] = copy
			var next := {"id": next_id, "x": spot.x, "y": spot.y, "team": 1}
			objects.append(next)
	m.objects = objects
	var scripts := {}
	if o.time == "night":
		scripts["trial_night"] = {"name": "夜", "start": {"type": "time", "t": 0}, "tracks": [{"type": "screen", "darken": [[0.0, 0.75], [9999.0, 0.75]]}]}
	elif o.time == "evening":
		# 夕方：見た目の夕方（暗さ 0.15〜0.35）に入る暗さ
		scripts["trial_night"] = {"name": "夕方", "start": {"type": "time", "t": 0}, "tracks": [{"type": "screen", "darken": [[0.0, 0.25], [9999.0, 0.25]]}]}
	if String(o.season) != "": m["season"] = String(o.season)
	if o.damage != "none":
		var tracks: Array = []
		var dps := 25.0 if o.damage == "slow" else 400.0
		for p in places:
			var size := _size(draft)
			tracks.append({"type": "hazard", "dps": dps, "shape": "circle", "center": [p.x + size.x * 0.5, p.y + size.y * 0.5],
				"radius": maxf(0.6, maxf(size.x, size.y) * 0.6), "t0": 2.0, "t1": 120.0})
		scripts["trial_damage"] = {"name": "被害", "start": {"type": "time", "t": 0}, "tracks": tracks}
	if not scripts.is_empty():
		m["gimmick_scripts"] = scripts
		m["gimmicks"] = scripts.keys()
	if o.weather != "clear": m["weather"] = o.weather
	for d: Dictionary in previews.values():
		if o.ground == "water" and String(d.get("place_on", "any")) == "land": d.erase("place_on")
	# 弓兵に物を狙わせる：体力のある物を試しの間だけ「敵が自分から狙う物」にする
	if o.troops == "shoot_at" and int(draft.get("hp", 0)) > 0: def["siege_target"] = true
	m[DataLoader.PREVIEW_OBJECTS_KEY] = previews
	var squads: Array = []
	var routes: Array = []
	if o.troops != "walk":
		squads = _archers(String(o.troops), draft, target, m)
	elif walk_under:
		var walkers := _bridge_walkers(draft, target)
		squads = walkers.squads
		routes = walkers.routes
	if not squads.is_empty() or burn:
		var trial := {}
		if not squads.is_empty(): trial["squads"] = squads
		trial["ai_scripts"] = {"0": {"source": _script(routes, burn)}}
		m[DataLoader.TRIAL_STAGE_KEY] = trial
	m["_preview_world"] = world
	m["_preview_root"] = root
	m["_object_trial"] = true
	return m


# 台に使う足場の物（足場で、高さがあり、1 マスか 2×2 までの物）。無ければ空
static func stand_id(defs: Dictionary) -> String:
	var ids: Array = defs.keys()
	ids.sort()
	for k: String in ids:
		var d: Dictionary = defs[k]
		if bool(d.get("walkable", false)) and int(d.get("height", 0)) >= 4 and not d.has("footing") and not bool(d.get("decal", false)) \
				and (d.get("cells", [[0, 0]]) as Array).size() >= 1 and (d.get("cells", [[0, 0]]) as Array).size() <= 4 and int(d.get("hp", 0)) <= 0:
			return k
	return ""


static func _size(def: Dictionary) -> Vector2:
	var hi := Vector2i.ZERO
	for c in def.get("cells", [[0, 0]]): hi = hi.max(Vector2i(int(c[0]), int(c[1])))
	return Vector2(hi + Vector2i.ONE)


# 燃え移りの見込み（0〜100。書いていない・数でなければ 0）
static func _spread(def: Dictionary) -> float:
	var v: Variant = def.get("fire_spread")
	return clampf(float(v), 0.0, 100.0) if (v is int or v is float) and is_finite(float(v)) else 0.0


# 定義の上で下をくぐれるマス（物の左上からの位置）：足場のマスで、上の面が地面から clearance 以上高い所（object_under.gd と同じ決まり）
static func under_cells(def: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var clearance := ObjectUnder.clearance_of(def.get("under"))
	if clearance < 0: return out
	for c: Variant in def.get("cells", [[0, 0]]):
		if not c is Array or (c as Array).size() < 2: continue
		var v: Variant = BattleMap.footing_at(def, c)
		var top := -1
		if v is int: top = v
		elif v == null and bool(def.get("walkable", false)): top = int(def.get("height", 0))
		if top >= clearance: out.append(Vector2i(int(c[0]), int(c[1])))
	return out


# 物（左上 at・大きさ size）の隣で、ほかの物と重ならず地図に収まる所（無ければ (-1, -1)）。ns_first：北と南を先に見る
static func _beside(at: Vector2i, size: Vector2i, taken: Array[Rect2i], ns_first: bool) -> Vector2i:
	var sides := [Vector2i(size.x, 0), Vector2i(-size.x, 0), Vector2i(0, size.y), Vector2i(0, -size.y)]
	if ns_first: sides = [sides[2], sides[3], sides[0], sides[1]]
	for d: Vector2i in sides:
		var r := Rect2i(at + d, size)
		if r.position.x < 1 or r.position.y < 1 or r.end.x > W - 1 or r.end.y > H - 1: continue
		if taken.any(func(t: Rect2i) -> bool: return t.intersects(r)): continue
		return r.position
	return Vector2i(-1, -1)


# 戦闘の設定の部隊1つ（p はマスの中の位置）
static func _squad(team: int, leader: String, count: int, p: Vector2, face: Vector2, hold: bool, style := "") -> Dictionary:
	var s := {"team": team, "leader": leader, "x": p.x, "y": p.y, "facing": [face.x, face.y], "hold": hold, "troops": []}
	if count > 0: s.troops = [{"type": leader, "count": count}]
	if style != "": s["move_style"] = style
	return s


# 弓兵の部隊。物の薄い向きをはさんで置く（横に長い物・同じ幅なら北と南、縦に長い物は西と東）。射程 6 マスに入るのは厚さ 3 マスまで。
#   撃ち合う：青（陣営 0）は物から 2 マス手前、赤（陣営 1）は物のすぐ後ろ（物の遮蔽を受ける）。
#   物を狙う（体力のある物だけ）：青の弓兵を両側に置き、赤は撃たれない隅に1人だけ置く（戦闘を終わらせないため）。
#   弓兵は原作の動き（線を見ずに一番近い敵を狙う）なので、矢を止める物があっても撃ち、矢が物で止まる所を見られる。
static func _archers(kind: String, draft: Dictionary, at: Vector2i, m: Dictionary) -> Array:
	var size := Vector2i(_size(draft))
	var mid := at + (size - Vector2i.ONE) / 2
	var across_y := size.y <= size.x
	var face := Vector2(0, 1) if across_y else Vector2(1, 0)
	var front := Vector2(mid.x + 0.5, at.y - 1.5) if across_y else Vector2(at.x - 1.5, mid.y + 0.5)
	var behind := Vector2(mid.x + 0.5, at.y + size.y + 0.5) if across_y else Vector2(at.x + size.x + 0.5, mid.y + 0.5)
	front = _on_land(m, front, -face)
	if kind == "shoot_at" and int(draft.get("hp", 0)) > 0:
		behind = _on_land(m, behind + face, face)
		var far := _far_corner([front, behind])
		return [_squad(0, ARCHER, 2, front, face, true, "classic"), _squad(0, ARCHER, 2, behind, -face, true, "classic"),
			_squad(1, SOLDIER, 0, far, (Vector2(W, H) * 0.5 - far).normalized(), true)]
	behind = _on_land(m, behind, face)
	return [_squad(0, ARCHER, 2, front, face, true, "classic"), _squad(1, ARCHER, 2, behind, -face, true, "classic")]


# 水のマスなら、out の向きへ陸まで動かす（地図の外には出さない）
static func _on_land(m: Dictionary, p: Vector2, out: Vector2) -> Vector2:
	var q := p
	for k in W:
		var c := Vector2i(floori(q.x), floori(q.y))
		if c.x < 0 or c.y < 0 or c.x >= W or c.y >= H:
			break
		if String(m.terrain[c.y]).substr(c.x, 1) != "w":
			return q
		q += out
	return Vector2(clampf(q.x, 0.5, W - 0.5), clampf(q.y, 0.5, H - 0.5))


# 四隅のうち、どの点からも一番遠い隅（マスの中）
static func _far_corner(points: Array) -> Vector2:
	var best := Vector2(1.5, 1.5)
	var best_d := -1.0
	for c: Vector2 in [Vector2(1.5, 1.5), Vector2(W - 1.5, 1.5), Vector2(1.5, H - 1.5), Vector2(W - 1.5, H - 1.5)]:
		var d := INF
		for p: Vector2 in points: d = minf(d, c.distance_to(p))
		if d > best_d:
			best = c
			best_d = d
	return best


# 下をくぐれる橋：橋の上を長い向きに渡る部隊と、橋の下を横切ってくぐる部隊（どちらも青。着いたら折り返す）と、
#   離れた隅で動かない赤（戦闘を終わらせないため）。routes は青の部隊の順に [行きの x, y, 帰りの x, y]。
static func _bridge_walkers(def: Dictionary, at: Vector2i) -> Dictionary:
	var size := Vector2i(_size(def))
	var mid := Vector2(size - Vector2i.ONE) * 0.5
	var cells := under_cells(def)
	var pick: Vector2i = cells[0]
	for c in cells:
		if (Vector2(c) - mid).length_squared() < (Vector2(pick) - mid).length_squared(): pick = c
	var cross := at + pick
	var routes: Array = []
	if size.x >= size.y:
		routes.append([_in_map(Vector2(at.x - 2, cross.y)), _in_map(Vector2(at.x + size.x + 1, cross.y))])
		routes.append([_in_map(Vector2(cross.x, at.y - 4)), _in_map(Vector2(cross.x, at.y + size.y + 3))])
	else:
		routes.append([_in_map(Vector2(cross.x, at.y - 2)), _in_map(Vector2(cross.x, at.y + size.y + 1))])
		routes.append([_in_map(Vector2(at.x - 4, cross.y)), _in_map(Vector2(at.x + size.x + 3, cross.y))])
	var squads: Array = []
	var ends: Array = []
	for r: Array in routes:
		squads.append(_squad(0, SOLDIER, 2, r[0], ((r[1] as Vector2) - (r[0] as Vector2)).normalized(), false))
		ends.append_array(r)
	var far := _far_corner(ends)
	squads.append(_squad(1, SOLDIER, 0, far, (Vector2(W, H) * 0.5 - far).normalized(), true))
	var flat: Array = []
	for r: Array in routes: flat.append([r[0].x, r[0].y, r[1].x, r[1].y])
	return {"squads": squads, "routes": flat}


# マス c の真ん中（地図の端から 1 マス内側に収める）
static func _in_map(c: Vector2) -> Vector2:
	return Vector2(clampf(c.x, 1, W - 2) + 0.5, clampf(c.y, 1, H - 2) + 0.5)


# 下をくぐれる橋の地面：橋の長い向きと直角に、橋の下を通る道（まわりが水なら浅瀬）と、その両わきに入れない川を引く。
#   川は橋の両端の 1 マスを除いた所だけなので、渡る部隊は橋の上しか通れず、くぐる部隊は橋の下の道しか通れない
#   （川が無いと、短い橋では坂を登るより橋の横を歩くほうが近く、渡る部隊が橋に上がらない）。
static func _bridge_ground(m: Dictionary, def: Dictionary, at: Vector2i, ford: bool) -> void:
	var size := Vector2i(_size(def))
	var along_x := size.x >= size.y
	var length := size.x if along_x else size.y
	var road := {}
	for c in under_cells(def): road[c.x if along_x else c.y] = true
	m.terrain_palette["d"] = "shallow" if ford else "dirt"
	m.terrain_palette["v"] = "river_03"
	for y in H:
		var row: String = m.terrain[y]
		for x in W:
			var k := x - at.x if along_x else y - at.y
			var ch := "d" if road.has(k) else ("v" if k > 0 and k < length - 1 else "")
			if ch != "": row = row.substr(0, x) + ch + row.substr(x + 1)
		m.terrain[y] = row


# 青（陣営 0）の AI の台本：始めに物に火をつける（burn）・部隊を routes の両端の間で行き来させる。
static func _script(routes: Array, burn: bool) -> String:
	var lines: Array[String] = ["-- 試しの戦場（物を作る）が作る台本", "local routes = {"]
	for r: Array in routes: lines.append("    {%.1f, %.1f, %.1f, %.1f}," % [r[0], r[1], r[2], r[3]])
	lines.append("}")
	lines.append("function on_start(ai)")
	if burn: lines.append('    set_object_state("%s", "state", "burning")' % EVENT_NAME)
	lines.append_array(["    local own = ai.squads()", "    for i, r in ipairs(routes) do", "        local s = own[i]",
		"        if s ~= nil then", '            ai.memo["r" .. s] = i', '            ai.memo["to" .. s] = 2', "            ai.move(s, r[3], r[4], 0)",
		"        end", "    end", "end",
		"-- 着いたら反対の端へ", "function on_arrive(ai, s)", '    local i = ai.memo["r" .. s]', "    if i == nil then return end",
		"    local r = routes[i]", '    if ai.memo["to" .. s] == 2 then', '        ai.memo["to" .. s] = 1', "        ai.move(s, r[1], r[2], 0)",
		"    else", '        ai.memo["to" .. s] = 2', "        ai.move(s, r[3], r[4], 0)", "    end", "end"])
	return "\n".join(lines) + "\n"
