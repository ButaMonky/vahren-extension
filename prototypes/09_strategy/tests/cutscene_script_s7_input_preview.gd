# 下見の「マウスを試す」（#2673 段階7b）：切の間は決まった値、入の間は下見のマウスがスクリプトに届き、
# 下の枠の操作・中ドラッグ・右クリックのメニューは働かないこと。書き出し用の描画は決まった値のまま。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const FrameRender := preload("res://scripts/strategy/cutscene_frame_render.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const FOLLOW := "local mx, my = input.mouse()\nobj.ox = mx - obj.x\nobj.oy = my - obj.y"
const MID := Vector2(960, 540)
# 物の中心は下見の枠の目印が重なるので、少しずらした点の色を見る。
const OFF_CENTER := Vector2(12, 12)

var passed := 0
var failed := 0
var work: Workbench
var mouse: Control
var toggle: BaseButton
var shot: Dictionary
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	folder = ProjectSettings.globalize_path("user://script-input-preview-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	shot = _shot()
	_check(Cuts.validate(shot).is_empty(), "作品の検証 " + Cuts.validate(shot))
	work = Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot(shot)
	work._show_aux_bars(true)
	work.select_track(0)
	work.seek(0.5)
	await _frames()
	mouse = work.find_child("StoryPreviewMouse", true, false) as Control
	toggle = work.find_child("StoryMouseTry", true, false) as BaseButton
	if _check(mouse != null and toggle != null and not toggle.button_pressed and not mouse.visible,
			"切替があり、初めは切"):
		await _off()
		await _on_paused()
		await _buttons()
		await _no_editing()
		await _export()
		await _off_again()
		await _reset_and_scene()
	work.queue_free()
	await process_frame
	print("下見のマウス　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _shot() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = FOLLOW
	return {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 2.0, "source": folder.path_join("red.png"),
			"properties": {"x": 960.0, "y": 540.0, "scale": 2.0}, "attached_effects": [item]}]}


func _frames(count := 6) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


# 画面の座標（中心が0,0）の点が、窓のどこに出ているか。
func _screen(point: Vector2) -> Vector2:
	var canvas: Control = work._canvas
	return canvas.get_global_transform_with_canvas() * canvas._stage_view() * (point + MID)


func _point(screen: Vector2) -> Vector2:
	return work._canvas.stage_point(screen)


func _red_at(point: Vector2) -> bool:
	var color := root.get_texture().get_image().get_pixelv(Vector2i(_screen(point + OFF_CENTER).round()))
	return absf(color.r - RED.r) < 0.04 and absf(color.g - RED.g) < 0.04 and absf(color.b - RED.b) < 0.04


func _move(at: Vector2, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = mask
	root.push_input(event, true)


func _press(at: Vector2, index: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = index
	event.button_mask = (1 << (index - 1)) if down else 0
	event.pressed = down
	root.push_input(event, true)


func _drag(first: Vector2, last: Vector2, index: MouseButton) -> void:
	_move(first)
	_press(first, index, true)
	for fraction in [0.3, 0.7, 1.0]:
		_move(first.lerp(last, fraction), 1 << (index - 1))
	_press(last, index, false)


func _snapshot() -> Dictionary:
	return work._canvas.input_snapshot


func _toggle(active: bool) -> void:
	toggle.button_pressed = active


func _off() -> void:
	_move(_screen(Vector2(150, -90)))
	await _frames()
	_check(_snapshot().is_empty(), "切の間は写しが空")
	_check(_red_at(Vector2.ZERO) and not _red_at(Vector2(150, -90)), "切の間は動かしても中央のまま")


func _on_paused() -> void:
	_toggle(true)
	await _frames()
	_check(mouse.visible and not work._playing, "入で受け皿が出る")
	_move(_screen(Vector2(150, -90)))
	await _frames()
	_check(_red_at(Vector2(150, -90)) and not _red_at(Vector2.ZERO), "一時停止中に指した点が赤くなる")
	_check(absf(float(_snapshot()["x"]) - 150.0) < 1.0 and absf(float(_snapshot()["y"]) + 90.0) < 1.0
		and _snapshot()["inside"], "写しの位置と inside %s" % [_snapshot()])
	# 拡大して表示を移した下見でも、指した点に付く。
	work._set_preview_percent(120, Vector2(60, 25))
	await _frames()
	var target := mouse.get_global_transform_with_canvas() * (mouse.size * 0.5 + Vector2(-70, 35))
	var point := _point(target)
	_move(target)
	await _frames()
	_check(work._canvas.current_pan() != Vector2.ZERO and point.distance_to(Vector2(150, -90)) > 20.0
		and _red_at(point) and not _red_at(Vector2(150, -90)), "拡大・移動した下見でも指した点が赤い %s" % [point])
	_check(absf(float(work.time) - 0.5) < 0.001, "時刻は変わらない")
	work._set_preview_percent(0, Vector2.ZERO)
	await _frames()


func _buttons() -> void:
	var at := _screen(Vector2(100, 50))
	_move(at)
	_press(at, MOUSE_BUTTON_LEFT, true)
	await _frames()
	var left: Dictionary = _snapshot()["buttons"]["left"]
	_check(left["down"] and left["count"] == 1 and absf(float(left["x"]) - 100.0) < 1.0, "左を押した %s" % left)
	_press(at, MOUSE_BUTTON_LEFT, false)
	await _frames()
	left = _snapshot()["buttons"]["left"]
	_check(not left["down"] and left["count"] == 1, "左を離した %s" % left)
	for index: MouseButton in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		var name := "right" if index == MOUSE_BUTTON_RIGHT else "middle"
		_press(at, index, true)
		await _frames()
		_check(_snapshot()["buttons"][name]["down"] and _snapshot()["buttons"][name]["count"] == 1,
			"%s を押した %s" % [name, _snapshot()["buttons"][name]])
		_press(at, index, false)
		await _frames()
		_check(not _snapshot()["buttons"][name]["down"], "%s を離した" % name)
	var menus := root.find_children("StoryPanelMenu", "PopupMenu", true, false)
	_check(menus.filter(func(menu: PopupMenu) -> bool: return menu.visible).is_empty(), "右クリックのメニューは出ない")
	# 下見の外へ出ると、中にいない扱い（位置は残る）。
	_move(Vector2(5, 1075))
	await _frames()
	_check(not _snapshot()["inside"] and absf(float(_snapshot()["x"]) - 100.0) < 1.0, "外へ出ると inside=false %s" % [_snapshot()])
	mouse.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames()
	_check(not _snapshot()["inside"], "フォーカスを失うと inside=false")
	# ホイールは今までどおりコマ送り。
	_move(at)
	var before: float = work.time
	_press(at, MOUSE_BUTTON_WHEEL_DOWN, true)
	_press(at, MOUSE_BUTTON_WHEEL_DOWN, false)
	await _frames()
	_check(float(work.time) > before, "ホイールでコマ送り %s → %s" % [before, work.time])
	work.seek(0.5)
	await _frames()


func _no_editing() -> void:
	work._set_preview_percent(200, Vector2.ZERO)
	await _frames()
	var before: Dictionary = shot.duplicate(true)
	var history := int(work.get_edit_history().position)
	var pan: Vector2 = work._canvas.current_pan()
	var start := _screen(Vector2.ZERO)
	_move(start)
	await _frames()
	_drag(_screen(Vector2.ZERO), _screen(Vector2.ZERO) + Vector2(60, 30), MOUSE_BUTTON_LEFT)
	_drag(start, start + Vector2(60, 30), MOUSE_BUTTON_MIDDLE)
	await _frames()
	_check(shot == before and int(work.get_edit_history().position) == history, "ドラッグしても設定値と取り消し履歴は変わらない")
	_check(work._canvas.current_pan() == pan, "中ドラッグの画面移動は効かない")
	work._set_preview_percent(0, Vector2.ZERO)
	await _frames()


func _export() -> void:
	_move(_screen(Vector2(150, -90)))
	await _frames()
	_check(_red_at(Vector2(150, -90)), "書き出しの前は指した点")
	var image: Image = await FrameRender.render(work, 0.5)
	var center := image.get_pixelv(Vector2i(MID + OFF_CENTER))
	var there := image.get_pixelv(Vector2i(MID + Vector2(150, -90) + OFF_CENTER))
	_check(absf(center.r - RED.r) < 0.04 and absf(center.g - RED.g) < 0.04, "書き出し用の描画は中央 %s" % center)
	_check(absf(there.g - RED.g) > 0.04 or absf(there.r - RED.r) > 0.04, "書き出し用の描画は指した点に出ない %s" % there)


func _off_again() -> void:
	_toggle(false)
	await _frames()
	_check(not mouse.visible and _snapshot().is_empty() and _red_at(Vector2.ZERO), "切に戻すと中央")
	var history := int(work.get_edit_history().position)
	var start := _screen(Vector2(20, 20))
	_drag(start, start + Vector2(50, 25), MOUSE_BUTTON_LEFT)
	await _frames()
	_check(int(work.get_edit_history().position) == history + 1, "切なら枠の移動がまた働く")
	work.undo_edit()
	await _frames()
	_toggle(true)
	await _frames()
	_check(_snapshot()["buttons"]["left"]["count"] == 0, "入れ直すと回数は0から")


func _reset_and_scene() -> void:
	var at := _screen(Vector2(30, 40))
	_move(at)
	_press(at, MOUSE_BUTTON_LEFT, true)
	_press(at, MOUSE_BUTTON_LEFT, false)
	await _frames()
	_check(_snapshot()["buttons"]["left"]["count"] == 1, "回数 1")
	work.seek(0.0)
	await _frames()
	_check(_snapshot()["buttons"]["left"]["count"] == 0 and absf(float(_snapshot()["x"]) - 30.0) < 1.0,
		"時刻0に戻すと回数が消え、位置は残る %s" % [_snapshot()])
	work.edit_shot(_shot())
	await _frames()
	_check(not toggle.button_pressed and not mouse.visible and _snapshot().is_empty(), "別の場面を開くと切")
