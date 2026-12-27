extends Node2D
# 戦闘画面の「当たりの見える化」：物で通れないマス（赤）、物の足場（青・数字は足場の高さ）、物で決めた進む重さ（黄・数字は重さ）、
# それぞれの物の描く順の点（紫の点と番号。番号の小さい物から奥に描く）を重ねる。物を作るの試しの戦場で使う（B キーで出し入れ）。
# 物が壊れて形が変わったら object_changed() で描き直す。

var view


func _draw() -> void:
	if view == null or view.sim == null: return
	var m = view.sim.map
	var font := ThemeDB.fallback_font
	for y in m.height:
		for x in m.width:
			var i: int = m.idx(Vector2i(x, y))
			var color := Color(0, 0, 0, 0)
			var label := ""
			if m.blocked[i] == 1: color = Color(0.9, 0.2, 0.2, 0.38)
			elif i < m.obj_walk.size() and m.obj_walk[i] == 1:
				color = Color(0.25, 0.5, 0.95, 0.38)
				label = str(m.obj_add[i])
			if i < m.obj_cost.size() and m.obj_cost[i] > 0 and m.blocked[i] == 0:
				color = color.lerp(Color(0.95, 0.8, 0.2, 0.42), 0.6) if color.a > 0.0 else Color(0.95, 0.8, 0.2, 0.42)
				label = ("%s/" % label if label != "" else "") + "重%d" % m.obj_cost[i]
			if color.a <= 0.0: continue
			var h := float(m.surface_at(i))
			var pts := PackedVector2Array([view.world(x, y, h), view.world(x + 1, y, h), view.world(x + 1, y + 1, h), view.world(x, y + 1, h)])
			draw_colored_polygon(pts, color)
			if label != "":
				draw_string(font, view.world(x + 0.5, y + 0.5, h) + Vector2(-10, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	# 描く順の点：奥行き（x + y）の小さい順に番号を振る
	var order: Array = []
	for ob: Dictionary in m.objects:
		if ob.def.get("decal", false): continue
		if ob.def.get("scenery", false) and ob.get("state", "") == "broken": continue
		var p: Vector2 = view._object_render_anchor(ob)
		order.append([p.x + p.y, p, ob])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for k in order.size():
		var p: Vector2 = order[k][1]
		var ob: Dictionary = order[k][2]
		var at: Vector2 = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y) + float(ob.get("base", 0)))
		draw_circle(at, 4.0, Color(0.85, 0.3, 0.95, 0.95))
		draw_string(font, at + Vector2(6, -4), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.85, 1))


func object_changed() -> void:
	if visible: queue_redraw()
