extends Node2D
# 看板の文字（定義の sign）：物の足元から決めたずれの所に文字を描く。壊れた物・隠した物には描かない。
#   "sign": {"text": "宿屋", "color": "#ffffff", "size": 10, "offset": [0, -30], "outline": true}
#   offset は足元の点からの画素のずれ（上がマイナス）。文字は物より手前に描く（ユニットに隠れない）。

const DEFAULT_SIZE := 10

var view


static func sign_of(def: Dictionary) -> Dictionary:
	var v: Variant = def.get("sign")
	if not v is Dictionary or String(v.get("text", "")).strip_edges() == "": return {}
	var off: Array = v.get("offset", [0, -24]) if v.get("offset") is Array and (v.get("offset") as Array).size() >= 2 else [0, -24]
	return {"text": String(v.text), "color": Color.from_string(String(v.get("color", "#ffffff")), Color.WHITE),
		"size": clampi(int(v.get("size", DEFAULT_SIZE)), 6, 64), "offset": Vector2(float(off[0]), float(off[1])), "outline": bool(v.get("outline", true))}


func has_signs() -> bool:
	for ob: Dictionary in view.sim.map.objects:
		if not sign_of(ob.def).is_empty(): return true
	return false


func _draw() -> void:
	if view == null or view.sim == null: return
	var font := ThemeDB.fallback_font
	for ob: Dictionary in view.sim.map.objects:
		var s := sign_of(ob.def)
		if s.is_empty() or String(ob.get("state", "")) == "broken" or view.sim.map.hidden_in_editor(ob): continue
		var p: Vector2 = view._object_render_anchor(ob)
		var at: Vector2 = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y) + float(ob.get("base", 0)) + float(view.sim.map.object_lift(ob))) + s.offset
		var lines := String(s.text).split("\n")
		var px: int = s.size
		var y: float = at.y - (lines.size() - 1) * px * 0.6
		for line in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var pos := Vector2(at.x - w * 0.5, y)
			if s.outline: draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color(0, 0, 0, 0.85))
			draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, px, s.color)
			y += px * 1.2
