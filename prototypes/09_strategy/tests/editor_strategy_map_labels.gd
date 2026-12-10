# 戦略地図の名前の札と拠点の設定の欄（#510）。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var world: Dictionary = Data.load_json("res://data/strategy/city_workshop.json")
	# 2つの拠点をほぼ同じ場所に置き、名前が重なる状態を作る。
	world.bases[1].x = world.bases[0].x + 0.004
	world.bases[1].y = world.bases[0].y + 0.004
	world.bases[2].region = "north"
	var editor := Editor.new()
	editor.initial_data = world
	root.add_child(editor)
	await process_frame
	await process_frame
	var canvas = editor.map_canvas
	var font: Font = canvas.get_theme_default_font()
	var positions := {}
	for base: Dictionary in editor.doc.data.bases:
		positions[base.id] = canvas.map_to_local(Vector2(base.x, base.y))
	var layout: Dictionary = canvas.label_layout(positions, font)
	var rects: Array = layout.values()
	var overlap := false
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			overlap = overlap or (rects[i] as Rect2).intersects(rects[j])
	_check(layout.size() == editor.doc.data.bases.size() and not overlap, "近くの拠点でも名前の札が重ならない")
	var near: Rect2 = layout[world.bases[1].id]
	var point: Vector2 = positions[world.bases[1].id]
	_check(near.get_center().distance_to(point) < 120.0, "ずらした札も拠点の近くに置く")

	# 密集：先頭の拠点と同じ場所に16拠点を足しても、描く札は重ならず、選んだ拠点の札は必ず出る。
	var crowd: Dictionary = editor.doc.data.bases[0]
	for i in 16:
		editor.doc.data.bases.append({"id": "watch_%02d" % i, "name": "海沿いの物見台 %02d" % i,
			"x": crowd.x, "y": crowd.y, "region": "center", "kind": "fort"})
	editor.selected = "watch_07"
	for base: Dictionary in editor.doc.data.bases:
		positions[base.id] = canvas.map_to_local(Vector2(base.x, base.y))
	layout = canvas.label_layout(positions, font)
	rects = layout.values()
	overlap = false
	var inside := true
	for i in rects.size():
		inside = inside and Rect2(Vector2.ZERO, canvas.size).encloses(rects[i])
		for j in range(i + 1, rects.size()):
			overlap = overlap or (rects[i] as Rect2).intersects(rects[j])
	_check(not overlap and layout.has("watch_07") and layout.size() < editor.doc.data.bases.size(),
		"密集した所では入らない札を描かず、選んだ拠点の札を優先する")
	_check(inside, "札は地図の欄からはみ出さない")
	var shown_before := layout.size()
	canvas.zoom = 4.0
	canvas.pan = Vector2.ZERO
	var anchor: Vector2 = canvas.map_to_local(Vector2(crowd.x, crowd.y))
	canvas.pan = canvas.size / 2.0 - anchor
	for i in 16:
		editor.doc.data.bases[editor.doc.data.bases.size() - 16 + i].x = crowd.x + 40.0 * (i % 4)
		editor.doc.data.bases[editor.doc.data.bases.size() - 16 + i].y = crowd.y + 25.0 * (i / 4)
	for base: Dictionary in editor.doc.data.bases:
		positions[base.id] = canvas.map_to_local(Vector2(base.x, base.y))
	layout = canvas.label_layout(positions, font)
	_check(layout.size() >= shown_before, "拡大して間が空けば、隠れていた札がまた出る")
	# 画面の端：左端の拠点の札は、はみ出さない側に置く。
	canvas.zoom = 1.0
	canvas.pan = Vector2.ZERO
	for i in 16:
		editor.doc.data.bases.pop_back()
	var edge := {"edge": Vector2(4, canvas.size.y / 2.0)}
	for base: Dictionary in editor.doc.data.bases:
		edge[base.id] = canvas.map_to_local(Vector2(base.x, base.y))
	edge.edge = Vector2(4, canvas.size.y / 2.0)
	editor.doc.data.bases.append({"id": "edge", "name": "とても長い名前の端の拠点", "x": 0.0, "y": 0.0})
	var edge_layout: Dictionary = canvas.label_layout(edge, font)
	_check(not edge_layout.has("edge") or Rect2(Vector2.ZERO, canvas.size).encloses(edge_layout.edge),
		"端の拠点の札も欄の中に収まる")
	editor.doc.data.bases.pop_back()
	editor.selected = world.bases[0].id
	editor._refresh()
	await process_frame
	var labels: Array[String] = []
	for label: Label in editor._inspector.find_children("*", "Label", true, false):
		labels.append(label.text)
	_check("拠点" in labels and "シナリオ名" not in labels and "作品" not in labels,
		"拠点欄には拠点の設定だけを出す")
	var id_label := editor._inspector.find_child("StrategyBaseId", true, false) as Label
	_check(id_label != null and id_label.text == "ID：" + String(world.bases[0].id), "IDは見出しを付けて小さく出す")
	var region := editor._inspector.find_child("StrategyBaseRegion", true, false) as LineEdit
	var picker := editor._inspector.find_child("StrategyBaseRegionPicker", true, false) as MenuButton
	_check(region != null and picker != null and not picker.disabled, "地方は入力欄と「選ぶ」の一覧がある")
	var popup := picker.get_popup()
	var north := -1
	for i in popup.item_count:
		if popup.get_item_metadata(i) == "north":
			north = i
	_check(popup.item_count == 2 and north >= 0 and popup.get_item_text(north).contains("1 拠点"),
		"ほかの拠点で使っている地方を、拠点の数つきで並べる")
	popup.index_pressed.emit(north)
	_check(region.text == "north" and editor.doc.data.bases[0].region == "north" and editor._dirty,
		"一覧から選ぶと地方が変わり、未保存になる")
	region.text = "east"
	region.text_changed.emit("east")
	_check(editor.doc.data.bases[0].region == "east", "新しい地方は名前を打って作れる")
	var help := editor._inspector.find_child("StrategyBaseRegionHelp", true, false) as Label
	_check(help != null and help.text.contains("天気"), "#852 地方が何に使われるか（天気）を書く")
	var tint := editor._inspector.find_child("StrategyRegionTint", true, false) as CheckBox
	_check(tint != null and not canvas.show_regions, "#852 地方の色分けは切り替えで、最初は消えている")
	tint.button_pressed = true
	await process_frame
	await process_frame
	var shot: Image = root.get_texture().get_image()
	var spot: Vector2 = canvas.global_position + canvas.map_to_local(Vector2(world.bases[2].x, world.bases[2].y)) + Vector2(30, 0)
	var color: Color = shot.get_pixelv(Vector2i(spot))
	_check(canvas.show_regions and canvas.region_color("north") != canvas.region_color("east"), "#852 色分けをつけると地方ごとに別の色")
	_check(color.s > 0.12, "#852 拠点のまわりが地方の色で塗られる（%s）" % color)
	editor.queue_free()
	await process_frame
	print("戦略地図の名前と拠点の欄　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
