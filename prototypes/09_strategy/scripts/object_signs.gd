extends Node2D
# 看板の文字（定義の sign）：物の足元から決めたずれの所に文字を描く。壊れた物・隠した物には描かない。
#   "sign": {"text": "宿屋", "color": "#ffffff", "size": 10, "offset": [0, -30], "outline": true,
#            "vertical": false, "angle": 0, "dir_offsets": {"1": [8, -28]}}
#   offset は足元の点からの画素のずれ（上がマイナス）。dir_offsets は置いた向きごとのずれ（無い向きは offset）。
#   vertical で縦書き、angle で傾き（度）。地図に置いた物の sign_text があれば、その文字を使う（同じ看板で文字だけ変える）。
#   文字は物より手前に描く（ユニットに隠れない）。

const DEFAULT_SIZE := 10

var view


# 定義の看板（ob を渡すと、置いた物の文字・向きのずれも当てる）。文字が無ければ空
static func sign_of(def: Dictionary, ob: Dictionary = {}) -> Dictionary:
	var v: Variant = def.get("sign")
	if not v is Dictionary: return {}
	var text := String(ob.get("sign_text", v.get("text", "")))
	if text.strip_edges() == "": return {}
	var off: Array = v.get("offset", [0, -24]) if v.get("offset") is Array and (v.get("offset") as Array).size() >= 2 else [0, -24]
	var dirs: Variant = v.get("dir_offsets")
	var d := str(posmod(int(ob.get("dir", 0)), 4))
	if dirs is Dictionary and (dirs as Dictionary).get(d) is Array and ((dirs as Dictionary)[d] as Array).size() >= 2: off = dirs[d]
	return {"text": text, "color": Color.from_string(String(v.get("color", "#ffffff")), Color.WHITE),
		"size": clampi(int(v.get("size", DEFAULT_SIZE)), 6, 64), "offset": Vector2(float(off[0]), float(off[1])), "outline": bool(v.get("outline", true)),
		"vertical": bool(v.get("vertical", false)), "angle": clampf(float(v.get("angle", 0.0)), -90.0, 90.0)}


# 看板の文字を canvas に描く（at：足元＋ずれの画面の位置、scale：下見の拡大）
static func draw_sign(canvas: CanvasItem, s: Dictionary, at: Vector2, scale := 1.0) -> void:
	var font := ThemeDB.fallback_font
	var px := int(float(s.size) * scale)
	canvas.draw_set_transform(at, deg_to_rad(float(s.angle)), Vector2.ONE)
	var lines: Array = []
	if s.vertical:
		# 縦書き：一文字ずつ下へ。改行は左の列へ
		var cols := String(s.text).split("\n")
		for c in cols.size():
			var col: String = cols[c]
			for k in col.length():
				lines.append([col[k], Vector2(-c * px * 1.15, (k - (col.length() - 1) * 0.5) * px * 1.1)])
	else:
		var rows := String(s.text).split("\n")
		for r in rows.size():
			lines.append([rows[r], Vector2(0, (r - (rows.size() - 1) * 0.5) * px * 1.2)])
	for item in lines:
		var w := font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var pos: Vector2 = item[1] - Vector2(w * 0.5, -px * 0.35)
		if s.outline: canvas.draw_string_outline(font, pos, item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(2, int(3 * scale)), Color(0, 0, 0, 0.85))
		canvas.draw_string(font, pos, item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, s.color)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func has_signs() -> bool:
	for ob: Dictionary in view.sim.map.objects:
		if not sign_of(ob.def, ob).is_empty(): return true
	return false


func _draw() -> void:
	if view == null or view.sim == null: return
	for ob: Dictionary in view.sim.map.objects:
		var s := sign_of(ob.def, ob)
		if s.is_empty() or String(ob.get("state", "")) == "broken" or view.sim.map.hidden_in_editor(ob): continue
		var p: Vector2 = view._object_render_anchor(ob)
		var at: Vector2 = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y) + float(ob.get("base", 0)) + float(view.sim.map.object_lift(ob))) + s.offset
		draw_sign(self, s, at)
