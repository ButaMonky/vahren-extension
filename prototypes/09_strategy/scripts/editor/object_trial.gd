extends RefCounted
# 物を作るの「試しの戦場」：編集中の物（保存前でもよい）を小さな地図に置き、本物の戦闘画面で動かして確かめる。
#   兵が物のまわりを歩き、後ろに回り込む。被害を与えて壊れ方・燃え方・壊れた後の通り方を見る。
#   夜（明かり）・天気・段差・水・並べる・重ねる を選べる。戦闘画面では B キーで当たり（通れない・足場・重さ）と描く順の点を出し入れする。
#   作る地図には保存前の定義を入れ、data_loader.gd の take_preview_objects が戦闘で使える形にする。

const BattleMap := preload("res://scripts/battle_map.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const W := 22
const H := 18
const CENTER := Vector2i(10, 8)

const OPTIONS := {
	"ground": [["平らな草地", "flat"], ["段差のある地面", "steps"], ["まわりが水", "water"]],
	"time": [["昼", "day"], ["夕方", "evening"], ["夜（明かりを見る）", "night"]],
	"season": [["季節なし", ""], ["春", "spring"], ["夏", "summer"], ["秋", "autumn"], ["冬", "winter"]],
	"weather": [["晴れ", "clear"], ["雨", "rain"], ["雪", "snow"], ["嵐", "storm"]],
	"layout": [["一つ置く", "one"], ["三つ並べる", "row"], ["台の上に重ねる", "stack"], ["たくさん並べる（5×4）", "many"]],
	"damage": [["被害なし（兵が歩くだけ）", "none"], ["少しずつ被害を与える", "slow"], ["すぐ壊す", "fast"]],
}


static func defaults() -> Dictionary:
	return {"ground": "flat", "time": "day", "season": "", "weather": "clear", "layout": "one", "damage": "none"}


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
	match String(o.ground):
		"steps":
			# 右へ 3 段上がる（段の境目で物が宙に浮かないか、高い所の物が手前に描かれるか）
			for y in H:
				var row := ""
				for x in W: row += "%02x" % (4 + 4 * clampi((x - 6) / 4, 0, 3))
				m.height[y] = row
		"water":
			m.terrain_palette["w"] = "water"
			for y in range(CENTER.y - 3, CENTER.y + 4):
				var row: String = m.terrain[y]
				m.terrain[y] = row.substr(0, CENTER.x - 6) + "w".repeat(12) + row.substr(CENTER.x + 6)
	var objects: Array = []
	var base_id := ""
	if o.layout == "stack":
		base_id = stand_id(defs)
		if base_id != "": objects.append({"id": base_id, "x": CENTER.x, "y": CENTER.y})
	for p in places:
		var ob := {"id": id, "x": p.x, "y": p.y}
		if int(draft.get("hp", 0)) > 0: ob["team"] = 1
		objects.append(ob)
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
	var def := draft.duplicate(true)
	if o.ground == "water" and String(def.get("place_on", "any")) == "land": def.erase("place_on")
	m[DataLoader.PREVIEW_OBJECTS_KEY] = {id: def}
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
