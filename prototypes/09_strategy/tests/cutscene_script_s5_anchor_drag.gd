# 下見の obj.setanchor の点（#2673 段階5f）を、実際の画面の画素とマウス操作で確かめる。
# 点の位置、ドラッグで保存して絵が動くこと、取り消し、つまみの点、点の外の操作、出ない条件、screen・snap を調べる。
extends SceneTree

# 編集画面を最初に読む（ほかを先に読むと、終了時に資源が残った知らせが出る）。
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Header := preload("res://scripts/strategy/cutscene_script_header.gd")

const TITLE := "スクリプト制御"
const RED_DRAW := """pos = {}
obj.setanchor("pos", 1, {40,-30})
obj.load("figure", "四角形", 0xff0000, 30)
obj.draw(pos[1], pos[2])"""
const RED_POLY := """pos = {}
obj.setanchor("pos", 1, {40,-30})
local x, y = pos[1], pos[2]
obj.drawpoly({{x-8,y-8,0,1,0,0,1},{x+8,y-8,0,1,0,0,1},{x+8,y+8,0,1,0,0,1},{x-8,y+8,0,1,0,0,1}}, 4)"""
const MOVE := """pos = {}
obj.setanchor("pos", 1, {0,0})
obj.ox = pos[1]
obj.oy = pos[2]"""
const SLIDERS := """--track@ax:横,-50,50,0,1
--track@ay:縦,-50,50,0,1
obj.setanchor("ax,ay", 0)"""

var passed := 0
var failed := 0
var host: Board
var picture := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	picture = ProjectSettings.globalize_path("user://s5-anchor-drag-%d.png" % Time.get_ticks_usec())
	var image := Image.create_empty(200, 200, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.1, 0.2, 0.8))
	_check(image.save_png(picture) == OK, "画像を用意する")
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	await _pixels(RED_DRAW, {}, "位置だけ")
	await _pixels(RED_POLY, {"scale": 2.0, "rotation": 30.0}, "拡大200%と回転30度")
	await _drag_table()
	await _drag_sliders()
	await _outside_and_hidden()
	await _screen_and_snap()
	await _order_and_lines()
	host.free()
	DirAccess.remove_absolute(picture)
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _settle() -> void:
	for i in 4:
		await process_frame


func _effect(source: String, enabled := true) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": enabled}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	return item


func _open(effects: Array, props := {}) -> void:
	var properties := {"x": 900.0, "y": 540.0, "scale": 1.0}
	properties.merge(props, true)
	var thing := {"id": "thing", "kind": "portrait", "layer": 1, "start": 0.0, "end": 4.0, "source": picture,
		"properties": properties, "attached_effects": effects}
	host.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [thing]})
	host.select_track(0)
	host.seek(1.0)
	await _settle()


func _guide() -> Control:
	return host.find_child("StoryScriptAnchorGuide", true, false) as Control


func _values(index := 0) -> Dictionary:
	return host.shot.tracks[0].attached_effects[index].get("script_values", {})


func _table(name: String, index := 0) -> Array:
	var read := Header.read_literal(str(_values(index).get(name, "{}")))
	var result := []
	for i in range(1, read.value.size() + 1):
		result.append(float(read.value[i]))
	return result


# 点の画面の位置（ウィンドウの座標）。
func _at(record := 0, point := 0) -> Vector2:
	var guide := _guide()
	return guide.get_global_transform_with_canvas() * guide.records[record].screen_points[point]


func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func _drag(first: Vector2, last: Vector2) -> void:
	_mouse(first, true)
	var previous := first
	for fraction in [0.35, 0.65, 1.0]:
		var motion := InputEventMouseMotion.new()
		motion.position = first.lerp(last, fraction)
		motion.global_position = motion.position
		motion.relative = motion.position - previous
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		previous = motion.position
	_mouse(last, false)


# around の近くの赤い画素の重心。無ければ INF。
func _red_center(around: Vector2) -> Vector2:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var sum := Vector2.ZERO
	var count := 0
	for y in range(maxi(0, int(around.y) - 40), mini(image.get_height(), int(around.y) + 40)):
		for x in range(maxi(0, int(around.x) - 40), mini(image.get_width(), int(around.x) + 40)):
			var color := image.get_pixel(x, y)
			if color.r > 0.7 and color.g < 0.2 and color.b < 0.2:
				sum += Vector2(x + 0.5, y + 0.5)
				count += 1
	return Vector2.INF if count == 0 else sum / count


func _pixels(source: String, props: Dictionary, label: String) -> void:
	await _open([_effect(source)], props)
	var guide := _guide()
	_check(guide != null and guide.visible and guide.records.size() == 1, label + "：点が出る")
	var expected := _at()
	guide.hide()
	var red: Vector2 = await _red_center(expected)
	_check(red.distance_to(expected) <= 3.0, "%s：点と描いた印が合う（点 %s 印 %s）" % [label, expected, red])
	# 動かした後も合う。
	guide.show()
	_drag(expected, expected + Vector2(60, 40))
	await _settle()
	expected = _at()
	guide.hide()
	red = await _red_center(expected)
	_check(red.distance_to(expected) <= 3.0, "%s：ドラッグ後も合う（点 %s 印 %s）" % [label, expected, red])
	guide.show()
	# 下見の表示の拡大（虫眼鏡）と位置を変えても合う。
	var unzoomed := _at()
	host._set_preview_percent(70, Vector2(30, 20))
	await _settle()
	expected = _at()
	_check(expected.distance_to(unzoomed) > 3.0, label + "：虫眼鏡で点も動く")
	guide.hide()
	red = await _red_center(expected)
	_check(red.distance_to(expected) <= 3.0, "%s：虫眼鏡でも合う（点 %s 印 %s）" % [label, expected, red])
	guide.show()
	host._set_preview_percent(0, Vector2.ZERO)
	await _settle()


func _drag_table() -> void:
	await _open([_effect(MOVE)])
	var history: int = host.get_edit_history().labels.size()
	var before := _at()
	var origin: Vector2 = host._object_guide.items[0].anchor
	var per_px: float = (host._canvas._stage_view() * host._canvas._camera_pose()).x.x
	_drag(before, before + Vector2(80, -50))
	await _settle()
	var moved := _table("pos")
	_check(moved.size() == 2 and Vector2(moved[0], moved[1]).distance_to(Vector2(80, -50) / per_px) < 0.2,
		"ドラッグした分が script_values に入る（%s）" % [moved])
	_check(host._object_guide.items[0].anchor.distance_to(origin + Vector2(80, -50)) < 1.0, "文が座標を読んで絵が動く")
	_check(host.get_edit_history().labels.size() == history + 1, "履歴は1件")
	_check(host.undo_edit(), "取り消せる")
	await _settle()
	_check(not host.shot.tracks[0].attached_effects[0].has("script_values"), "取り消すと値が無くなる")
	_check(_at().distance_to(before) < 0.5, "点も戻る")
	# 押して離すだけでは何も書かない。
	history = host.get_edit_history().position
	_mouse(_at(), true)
	_mouse(_at(), false)
	_check(host.get_edit_history().position == history and _values().is_empty(), "押すだけでは変えない")


func _drag_sliders() -> void:
	await _open([_effect(SLIDERS)])
	var history: int = host.get_edit_history().labels.size()
	var per_px: float = (host._canvas._stage_view() * host._canvas._camera_pose()).x.x
	var first := _at()
	_drag(first, first + Vector2(20, 300) * per_px)
	await _settle()
	_check(_values().get("ax") == 20.0 and _values().get("ay") == 50.0, "つまみの値が変わり範囲で止まる（%s）" % _values())
	_check(host.get_edit_history().labels.size() == history + 1, "つまみ2本でも履歴は1件")
	var slider: Variant = host._fields.find_child("StoryScript_attached_0_ax", true, false)
	_check(slider != null and slider.value == 20.0, "右パネルのつまみも同じ値")


func _outside_and_hidden() -> void:
	await _open([_effect(MOVE)])
	var guide := _guide()
	var x := float(host.shot.tracks[0].properties.x)
	# 点の無い所のドラッグは物が動く。
	var start := _at() + Vector2(25, 20)
	_drag(start, start + Vector2(90, 0))
	await _settle()
	_check(float(host.shot.tracks[0].properties.x) > x + 20.0 and _values().is_empty(), "点の外は今までどおり物が動く")
	var mode := host.find_child("StoryObjectGuideMode", true, false) as BaseButton
	mode.button_pressed = false
	await _settle()
	_check(not guide.visible, "直接操作が切なら出ない")
	mode.button_pressed = true
	await _settle()
	_check(guide.visible, "入に戻すと出る")
	host._set_playing(true)
	host.seek(1.0)
	_check(not guide.visible, "再生中は出ない")
	host._set_playing(false)
	host.seek(1.0)
	_check(guide.visible, "止めると出る")
	host.shot.tracks[0]["locked"] = true
	host.seek(1.0)
	_check(not guide.visible, "施錠した帯では出ない")
	host.shot.tracks[0].erase("locked")
	host.seek(1.0)
	host._toggle_anchor_lock()
	_check(not guide.visible, "アンカーを固定した帯では出ない")
	host._toggle_anchor_lock()
	_check(guide.visible, "固定を外すと出る")
	host.select_track(-1)
	await _settle()
	_check(not guide.visible, "帯を選んでいなければ出ない")


func _screen_and_snap() -> void:
	await _open([_effect("""p = {}
q = {}
obj.setanchor("p", 1, {100,50}, "screen")
obj.setanchor("q", 1, {-60,0}, "screen")""")])
	var before := _at()
	var view: Transform2D = host._canvas._stage_view()
	var want: Vector2 = _guide().get_global_transform_with_canvas() * (view * Vector2(1060, 590))
	_check(before.distance_to(want) < 0.5, "screen は画面の中心が原点")
	host.shot.tracks[0].properties.x = 400.0
	host._changed("試験の移動")
	await _settle()
	_check(_at().distance_to(before) < 0.5, "screen の点は物を動かしても動かない")

	await _open([_effect("""a = {}
b = {}
obj.setanchor("a", 1, {-60,0}, "snap")
obj.setanchor("b", 1, {60,0}, "target")""")])
	_drag(_at(0), _at(1) + Vector2(5, 3))
	await _settle()
	_check(_table("a") == [60.0, 0.0], "snap の点は target の点に吸い付く（%s）" % [_table("a")])
	var from := _at(0)
	# 重なった点は番号の小さい方（a）をつかむ。
	_drag(from, from + Vector2(0, 40))
	await _settle()
	_check(_table("a")[1] > 10.0 and not _values().has("b"), "重なる点は先の点をつかむ。離れると吸い付かない")

	# 点の座標で物が動く文でも、吸い付き先は押した瞬間の位置で決まる。
	await _open([_effect("""a = {}
b = {}
obj.setanchor("a", 1, {-60,0}, "snap")
obj.setanchor("b", 1, {60,0}, "target")
obj.ox = a[1] + 60""")])
	_drag(_at(0), _at(0) + Vector2(10, 0))
	await _settle()
	_drag(_at(0), _at(1) + Vector2(5, 3))
	await _settle()
	_check(_table("a") == [60.0, 0.0], "物が動く文でも target に吸い付く（%s）" % [_table("a")])


func _order_and_lines() -> void:
	var two := """p = {}
obj.setanchor("p", 3, {-50,0, 0,-50, 50,0}, "loop", "color", 0x00ff00)"""
	await _open([_effect("obj.ox = 0"), _effect("pos = {}\nobj.setanchor('pos', 1)", false), _effect(two)])
	var guide := _guide()
	_check(guide.records.size() == 1 and guide.records[0].order == 1, "無効な効果は数えない")
	var from := _at(0, 1)
	_drag(from, from + Vector2(0, -30))
	await _settle()
	_check(_values(2).has("p") and _table("p", 2).size() == 6 and _values(1).is_empty() and _values(0).is_empty(),
		"order 番目の有効な効果に、全部の点を書く（%s）" % _values(2))
	await _open([_effect("""obj.setanchor("m", 4, "mesh", 2, 2)
obj.setanchor("s", 4, "star", "small")
obj.setanchor("l", 4, "line", "inout")
obj.setanchor({10,10, 20,20}, 2, "arm", "offset", 5, 5)""")])
	await RenderingServer.frame_post_draw
	_check(guide.records.size() == 4, "線の種類を描ける")
	var fixed := _at(3)
	_mouse(fixed, true)
	_check(guide._drag.is_empty(), "表を直接渡した点は動かせない")
	_mouse(fixed, false)
