# 下見の「マウスとキーを試す」（#2673 段階7d-2）：切の間は決まった値でキーは今までどおり編集に効き、
# 入の間は下見のキー・コントローラーがスクリプトに届いて、Space の再生や矢印の物の移動に抜けないこと。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const FrameRender := preload("res://scripts/strategy/cutscene_frame_render.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const FOLLOW := "if input.key('right') then obj.ox = 200 else obj.ox = 0 end"
const MID := Vector2(960, 540)
# 物の中心は下見の枠の目印が重なるので、少しずらした点の色を見る。
const OFF_CENTER := Vector2(12, 12)

var passed := 0
var failed := 0
var work: Workbench
var mouse: Control
var guide: Control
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
	folder = ProjectSettings.globalize_path("user://script-key-preview-%d" % Time.get_ticks_usec())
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
	guide = work.find_child("StoryObjectGuide", true, false) as Control
	mouse = work.find_child("StoryPreviewMouse", true, false) as Control
	toggle = work.find_child("StoryMouseTry", true, false) as BaseButton
	if _check(mouse != null and toggle != null and not toggle.button_pressed and not mouse.visible,
			"切替があり、初めは切"):
		await _off()
		await _on_paused()
		await _no_editing()
		await _passing()
		await _pad()
		await _off_again()
		await _reset_and_scene()
	work.queue_free()
	await process_frame
	print("下見のキー　成功 %d 失敗 %d" % [passed, failed])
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


func _snapshot() -> Dictionary:
	return work._canvas.input_snapshot


func _toggle(active: bool) -> void:
	toggle.button_pressed = active


func _key(code: Key, down: bool, echo := false, ctrl := false, unicode := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	event.ctrl_pressed = ctrl
	event.unicode = unicode
	root.push_input(event, true)


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _button(index: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = down
	root.push_input(event, true)


func _axis(index: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = index
	event.axis_value = value
	root.push_input(event, true)


func _count(name: String) -> int:
	return int(_snapshot().get("keys", {}).get(name, {}).get("count", 0))


func _down(name: String) -> bool:
	return bool(_snapshot().get("keys", {}).get(name, {}).get("down", false))


# 中央からずらした点の赤。右へ 200 ずれると MOVED が赤くなる。
const MOVED := Vector2(200, 0)


func _focus_timeline() -> void:
	work._timeline.grab_focus()


func _focus_guide() -> void:
	guide.set("selected", PackedStringArray(["red"]))
	guide.grab_focus()


func _x() -> float:
	return float(shot.tracks[0].properties.x)


func _history() -> int:
	return int(work.get_edit_history().position)


func _off() -> void:
	_check(toggle.text == "マウスとキーを試す", "切替の文字 " + toggle.text)
	_focus_timeline()
	_key(KEY_RIGHT, true)
	await _frames()
	_check(float(work.time) > 0.5, "切の間は右矢印でコマが進む %s" % work.time)
	_check(_snapshot().is_empty() and _red_at(Vector2.ZERO), "切の間は下見にキーが効かない")
	_key(KEY_RIGHT, false)
	work.seek(0.5)
	_focus_timeline()
	_tap(KEY_SPACE)
	await _frames()
	_check(work._playing, "切の間は Space で再生")
	work.pause()
	work.seek(0.5)
	await _frames()


func _on_paused() -> void:
	_toggle(true)
	await _frames()
	_key(KEY_RIGHT, true)
	await _frames()
	_check(_down("right") and _count("right") == 1, "右矢印が届く %s" % [_snapshot().get("keys")])
	_check(_red_at(MOVED) and not _red_at(Vector2.ZERO), "一時停止中に右を押すと赤い四角が (1160, 540)")
	_key(KEY_RIGHT, true, true)
	await _frames()
	_check(_count("right") == 1, "繰り返しは数えない")
	_key(KEY_RIGHT, false)
	await _frames()
	_check(not _down("right") and _red_at(Vector2.ZERO), "離すと戻る")
	# 修飾キーを押したまま離しても、離した合図は処理する。
	_key(KEY_RIGHT, true)
	_key(KEY_RIGHT, false, false, true)
	await _frames()
	_check(not _down("right") and _count("right") == 2, "Ctrl を押したまま離しても残らない")


func _no_editing() -> void:
	var before: Dictionary = shot.duplicate(true)
	var history := _history()
	_focus_timeline()
	_tap(KEY_SPACE)
	await _frames()
	_check(not work._playing and _count("space") == 1 and _count("ok") == 1, "Space で再生が始まらず台本に届く")
	for code: Key in [KEY_RIGHT, KEY_LEFT, KEY_P, KEY_S]:
		_focus_timeline()
		_key(code, true)
		_key(code, true, true)
		_key(code, false)
	_focus_guide()
	_key(KEY_RIGHT, true)
	_key(KEY_RIGHT, true, true)
	_key(KEY_RIGHT, true, true)
	_key(KEY_RIGHT, false)
	await _frames()
	_check(absf(float(work.time) - 0.5) < 0.001 and not work._playing, "矢印・文字で時刻が変わらない %s" % work.time)
	_check(shot == before and _history() == history, "矢印・文字・echo で設定値と取り消し履歴が変わらない")
	# 同じ echo の矢印が、切の時は物を動かす（上の確認が空振りでないこと）。
	_toggle(false)
	_focus_guide()
	_key(KEY_RIGHT, true, true)
	await _frames()
	_check(_x() == 961.0 and _history() == history + 1, "切の時は echo の矢印で物が動く %s" % _x())
	_toggle(true)
	await _frames()


func _passing() -> void:
	# Ctrl+Z は働く。Ctrl キーそのものは台本に届く。
	_focus_guide()
	_key(KEY_CTRL, true, false, true)
	_check(not root.is_input_handled(), "Ctrl キーは消費しない")
	await _frames()
	_check(_down("ctrl"), "Ctrl が届く")
	_key(KEY_Z, true, false, true)
	_key(KEY_Z, false, false, true)
	_key(KEY_CTRL, false)
	await _frames()
	_check(_x() == 960.0 and toggle.button_pressed, "入の間も Ctrl+Z で取り消せて、入のまま %s" % _x())
	_check(_count("z") == 0 and not _down("ctrl"), "Ctrl+Z の Z は数えない")
	var field := LineEdit.new()
	work.add_child(field)
	field.grab_focus()
	_key(KEY_A, true, false, false, "a".unicode_at(0))
	_key(KEY_A, false)
	_button(JOY_BUTTON_X, true)
	await _frames()
	_check(field.text == "a" and _count("a") == 0 and _count("pad_x") == 0, "入力欄の字は入力欄に入り、数えない %s" % field.text)
	_button(JOY_BUTTON_X, false)
	# 欄に枠が残ったまま入れ直すと、枠は外れてキーは台本に届く。
	toggle.button_pressed = false
	await _frames()
	field.grab_focus()
	toggle.button_pressed = true
	await _frames()
	_key(KEY_A, true, false, false, "a".unicode_at(0))
	_key(KEY_A, false)
	await _frames()
	_check(field.text == "a" and not field.has_focus() and _count("a") == 1, "入れた時に欄の枠を外す %s" % field.text)
	field.queue_free()
	await _frames()


func _pad() -> void:
	_button(JOY_BUTTON_DPAD_RIGHT, true)
	await _frames()
	_check(_down("right") and _red_at(MOVED), "十字ボタンが届く")
	_button(JOY_BUTTON_DPAD_RIGHT, false)
	_axis(JOY_AXIS_LEFT_X, 0.9)
	_axis(JOY_AXIS_RIGHT_Y, -0.6)
	await _frames()
	var sticks: Dictionary = _snapshot()["sticks"]
	_check(_down("right") and absf(float(sticks["left"]["x"]) - 0.9) < 0.01
		and absf(float(sticks["right"]["y"]) + 0.6) < 0.01, "スティックが届く %s" % [sticks])
	mouse.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	await _frames()
	_check(_down("right"), "マウスが窓の外へ出ただけではキーは離れない")
	mouse.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_button(JOY_BUTTON_A, true)
	await _frames()
	_check(not _down("right") and float(_snapshot()["sticks"]["left"]["x"]) == 0.0 and _count("ok") == 0,
		"後ろに回ると離れ、コントローラーは読まない %s" % [_snapshot()])
	mouse.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_button(JOY_BUTTON_A, false)
	_button(JOY_BUTTON_A, true)
	_button(JOY_BUTTON_A, false)
	await _frames()
	_check(_count("ok") == 1, "前に戻ると読む")


func _off_again() -> void:
	_key(KEY_RIGHT, true)
	await _frames()
	_check(_red_at(MOVED), "切る前は右")
	var image: Image = await FrameRender.render(work, 0.5)
	var center := image.get_pixelv(Vector2i(MID + OFF_CENTER))
	_check(absf(center.r - RED.r) < 0.04 and absf(center.g - RED.g) < 0.04, "入の間の書き出し用の描画は中央 %s" % center)
	_toggle(false)
	await _frames()
	_check(_snapshot().is_empty() and _red_at(Vector2.ZERO), "切に戻すと down が残らない")
	_key(KEY_RIGHT, false)
	_focus_timeline()
	_tap(KEY_SPACE)
	await _frames()
	_check(work._playing, "切に戻すと Space の再生がまた働く")
	work.pause()
	work.seek(0.5)
	_toggle(true)
	await _frames()
	_check(not _down("right") and _count("right") == 0, "入れ直すと回数は0から")


func _reset_and_scene() -> void:
	_tap(KEY_Z)
	await _frames()
	_check(_count("z") == 1, "回数 1")
	work.seek(0.0)
	await _frames()
	_check(_count("z") == 0, "時刻0に戻すと回数が消える")
	work.edit_shot(_shot())
	await _frames()
	_check(not toggle.button_pressed and _snapshot().is_empty(), "別の場面を開くと切")
