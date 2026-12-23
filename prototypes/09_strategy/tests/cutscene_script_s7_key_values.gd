# スクリプト制御の input（#2673 段階7d-1）：キー・コントローラーの出来事の読み分け、Collector、Lua から読む値、画素を確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const ScriptInput := preload("res://scripts/strategy/cutscene_script_input.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const FOLLOW := "if input.key('right') then obj.ox = 200 end"

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	folder = ProjectSettings.globalize_path("user://script-key-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder.path_join("scripts"))
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	_lua_values()
	_key_changes()
	_collector()
	_require()
	await _pixels()
	Assets.root = "res://data/strategy"
	Assets.clear()
	print("キーの値　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _run_script(source: String) -> Dictionary:
	return ScriptControl.run(source, ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.0, 1.0, 0))


# 3つの数を obj.ox・oy・oz に入れて読み戻す。
func _three(source: String, expect: Array, label: String) -> void:
	var r := _run_script(source)
	var got := [float(r.get("ox", -999.0)), float(r.get("oy", -999.0)), float(r.get("oz", -999.0))]
	_check(str(r.get("problem", "")).is_empty() and got == [float(expect[0]), float(expect[1]), float(expect[2])],
		"%s：%s（期待 %s）%s" % [label, got, expect, r.get("problem", "")])


func _key_source(name: String) -> String:
	return "local d, p, r = input.key(%s); obj.ox, obj.oy, obj.oz = d and 1 or 0, p and 1 or 0, r and 1 or 0" % name


func _presses_source(name: String) -> String:
	return "local x, y = input.stick(); obj.ox, obj.oy, obj.oz = input.presses(%s), x, y" % name


func _key(code: Key, down := true, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	return event


func _pad(button: JoyButton, down := true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	return event


func _motion(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


# 出来事を演出画面と同じ順で Collector に渡す。
func _feed(collector: ScriptInput.Collector, event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		collector.axis(event.device, event.axis, event.axis_value)
	for change: Dictionary in ScriptInput.key_change(event):
		if change.down:
			collector.key_press(change.source, change.names)
		else:
			collector.key_release(change.source)


func _state(collector: ScriptInput.Collector, name: String) -> Dictionary:
	return collector.peek()["keys"].get(name, {"down": false, "pressed": false, "released": false, "count": 0})


func _flags(collector: ScriptInput.Collector, name: String) -> Array:
	var s := _state(collector, name)
	return [s.down, s.pressed, s.released, s.count]


func _lua_values() -> void:
	_three(_key_source("'ok'"), [0, 0, 0], "写しなしの key")
	_three(_presses_source("'ok'"), [0, 0, 0], "写しなしの presses・stick")
	ScriptInput.use({"x": 0.0, "y": 0.0, "inside": false, "seen": false, "clock": 0.0, "buttons": {}})
	_three(_key_source("'ok'"), [0, 0, 0], "鍵の無い写しの key")
	_three(_presses_source("'ok'"), [0, 0, 0], "鍵の無い写しの presses・stick")
	var collector := ScriptInput.Collector.new()
	_feed(collector, _key(KEY_ENTER))
	ScriptInput.use(collector.peek())
	_three(_key_source("'ok'"), [1, 1, 0], "押している ok")
	_three(_key_source(""), [1, 1, 0], "省くと ok")
	_three(_key_source("'OK'"), [1, 1, 0], "大文字")
	_three(_presses_source("'ok'"), [1, 0, 0], "presses")
	for name: String in ["'f1'", "'abc'", "1", "{}"]:
		_three(_key_source(name), [0, 0, 0], "知らない名前 " + name)
		_three(_presses_source(name), [0, 0, 0], "知らない名前の presses " + name)
	_feed(collector, _motion(JOY_AXIS_RIGHT_X, 0.75))
	ScriptInput.use(collector.peek())
	_three("local x, y = input.stick('middle'); obj.ox, obj.oy, obj.oz = x, y, 0", [0, 0, 0], "stick middle")
	_three("local x, y = input.stick('right'); obj.ox, obj.oy, obj.oz = x, y, 0", [0.75, 0, 0], "右スティック")
	_three("local x, y = input.stick('left'); obj.ox, obj.oy, obj.oz = x, y, 0", [0, 0, 0], "左は 0")
	ScriptInput.use({})


func _names(event: InputEvent) -> Array:
	var result: Array = []
	for change: Dictionary in ScriptInput.key_change(event):
		if change.down:
			result.append_array(change.names)
	return result


func _key_changes() -> void:
	var cases := [[_key(KEY_ENTER), ["ok", "enter"]], [_key(KEY_KP_ENTER), ["ok", "enter"]], [_key(KEY_SPACE), ["ok", "space"]],
		[_key(KEY_LEFT), ["left"]], [_key(KEY_1), ["1"]], [_key(KEY_KP_1), ["1"]], [_key(KEY_Z), ["z"]],
		[_key(KEY_ESCAPE), ["cancel"]], [_pad(JOY_BUTTON_A), ["ok"]], [_pad(JOY_BUTTON_DPAD_LEFT), ["left"]],
		[_motion(JOY_AXIS_LEFT_X, -0.9), ["left"]], [_motion(JOY_AXIS_LEFT_Y, 0.9), ["down"]],
		[_motion(JOY_AXIS_TRIGGER_LEFT, 0.8), ["pad_lt"]], [_motion(JOY_AXIS_RIGHT_X, -0.9), []],
		[_key(KEY_F1), []], [_key(KEY_Z, true, true), []], [InputEventMouseMotion.new(), []]]
	for case: Array in cases:
		var got := _names(case[0])
		_check(got == case[1], "key_change %s → %s（期待 %s）" % [case[0].as_text(), got, case[1]])
	var z := _key(KEY_Y)
	z.physical_keycode = KEY_Z
	_check(_names(z) == ["z"], "文字はキーの位置で読む %s" % [_names(z)])
	var left := _key(KEY_SHIFT)
	left.location = KEY_LOCATION_LEFT
	var right := _key(KEY_SHIFT)
	right.location = KEY_LOCATION_RIGHT
	_check(ScriptInput.key_change(left)[0].source != ScriptInput.key_change(right)[0].source, "左右の Shift は別の元")


func _collector() -> void:
	var c := ScriptInput.Collector.new()
	_feed(c, _key(KEY_ENTER))
	_feed(c, _pad(JOY_BUTTON_A))
	_check(_state(c, "ok").count == 1, "Enter とパッドで ok は 1")
	_feed(c, _key(KEY_ENTER, false))
	_check(_state(c, "ok").down and not _state(c, "ok").released, "片方を離しても down")
	_feed(c, _pad(JOY_BUTTON_A, false))
	_check(not _state(c, "ok").down and _state(c, "ok").released, "両方離すと released")
	c = ScriptInput.Collector.new()
	_feed(c, _key(KEY_Z))
	_feed(c, _key(KEY_Z, false))
	c.take()
	_check(_flags(c, "z") == [false, false, false, 1], "take の後は印が消え、回数は残る %s" % [_flags(c, "z")])
	c = ScriptInput.Collector.new()
	_feed(c, _key(KEY_Z))
	_feed(c, _key(KEY_Z, false))
	var taken: Dictionary = c.take()["keys"]["z"]
	_check(not taken.down and taken.pressed and taken.released, "同じコマで押して離す %s" % taken)
	c = ScriptInput.Collector.new()
	for value: float in [-0.9, -0.8, -0.95]:
		_feed(c, _motion(JOY_AXIS_LEFT_X, value))
	_check(_flags(c, "left") == [true, true, false, 1], "揺れても押し直しにならない %s" % [_flags(c, "left")])
	_feed(c, _motion(JOY_AXIS_LEFT_X, -0.3))
	_check(not _state(c, "left").down and _state(c, "left").released, "戻すと released")
	_feed(c, _motion(JOY_AXIS_LEFT_X, 0.1))
	_check(c.peek()["sticks"]["left"] == {"x": 0.0, "y": 0.0}, "遊びの中は 0 %s" % c.peek()["sticks"])
	_feed(c, _motion(JOY_AXIS_LEFT_X, 0.6))
	_check(is_equal_approx(c.peek()["sticks"]["left"]["x"], 0.6), "0.6 はそのまま %s" % c.peek()["sticks"])
	_feed(c, _motion(JOY_AXIS_LEFT_X, 0.9))
	_feed(c, _motion(JOY_AXIS_LEFT_Y, 0.9))
	var tilt: Dictionary = c.peek()["sticks"]["left"]
	_check(is_equal_approx(Vector2(tilt.x, tilt.y).length(), 1.0), "長さは 1 まで %s" % tilt)
	var other := _motion(JOY_AXIS_LEFT_X, -0.3)
	other.device = 1
	_feed(c, other)
	_check(c.peek()["sticks"]["left"]["x"] > 0.0, "傾きが大きい台を使う %s" % c.peek()["sticks"])
	c = ScriptInput.Collector.new()
	_feed(c, _key(KEY_Z))
	c.reset()
	_check(_flags(c, "z") == [false, false, false, 0], "reset で回数 0")
	_feed(c, _key(KEY_Z))
	_check(_flags(c, "z") == [false, false, false, 0], "同じ元の押下は何もしない")
	_feed(c, _key(KEY_Z, false))
	_check(_flags(c, "z") == [false, false, false, 0], "離しても released は立たない")
	_feed(c, _key(KEY_Z))
	_check(_state(c, "z").count == 1, "もう一度押すと 1")
	c = ScriptInput.Collector.new()
	c.key_swallow("key:90", ["z"])
	_feed(c, _key(KEY_Z))
	_check(_flags(c, "z") == [false, false, false, 0], "swallow した元は立たない %s" % [_flags(c, "z")])
	c.key_release("key:90")
	_check(_flags(c, "z") == [false, false, false, 0], "swallow した元を離しても released は立たない")
	_feed(c, _key(KEY_Z))
	_feed(c, _motion(JOY_AXIS_LEFT_X, 0.9))
	c.leave()
	_check(_state(c, "z").down and _state(c, "right").down, "leave はキーを離さない")
	c.reset()
	_check(is_equal_approx(c.peek()["sticks"]["left"]["x"], 0.9), "reset はスティックを残す")
	c.release_keys()
	_check(c.peek()["sticks"]["left"] == {"x": 0.0, "y": 0.0}, "release_keys はスティックを 0")
	_feed(c, _key(KEY_Z))
	_check(_state(c, "z").down, "release_keys は覚えた元を消す")


func _require() -> void:
	var file := FileAccess.open(folder.path_join("scripts/keys.lua"), FileAccess.WRITE)
	file.store_string("return function() return input.key('z') end")
	file.close()
	Assets.root = folder
	Assets.clear()
	var collector := ScriptInput.Collector.new()
	_feed(collector, _key(KEY_Z))
	ScriptInput.use(collector.peek())
	_three("local d, p, r = require('keys')(); obj.ox, obj.oy, obj.oz = d and 1 or 0, p and 1 or 0, r and 1 or 0", [1, 1, 0],
		"部品から読める")
	ScriptInput.use({})


func _picture() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = FOLLOW
	return {"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 2.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": [item]}


func _shot(track: Dictionary) -> Dictionary:
	return {"duration": 2.0, "layer_order": "free", "tracks": [track]}


func _colors(target: Control, points: Array) -> Array:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = target.get_global_transform_with_canvas() * target._stage_view()
	return points.map(func(point: Vector2) -> Color: return image.get_pixelv(Vector2i((transform * point).round())))


func _red(color: Color) -> bool:
	return absf(color.r - RED.r) < 0.03 and absf(color.g - RED.g) < 0.03


func _pixels() -> void:
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(_shot(_picture()))
	var collector := ScriptInput.Collector.new()
	_feed(collector, _key(KEY_RIGHT))
	canvas.input_snapshot = collector.peek()
	canvas.seek(0.5)
	var got: Array = await _colors(canvas, [Vector2(1160, 540), Vector2(960, 540)])
	_check(_red(got[0]) and not _red(got[1]), "右を押している間はずれる %s" % [got])
	_check(ScriptInput.current() == ScriptInput.neutral(), "描いた後の写しは決まった値")
	canvas.input_snapshot = {}
	canvas.seek(0.5)
	got = await _colors(canvas, [Vector2(960, 540), Vector2(1160, 540)])
	_check(_red(got[0]) and not _red(got[1]), "写し無しは中央 %s" % [got])
	canvas.queue_free()
	await process_frame
