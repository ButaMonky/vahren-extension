# スクリプト制御の input（#2673 段階7a）：写しを Lua がどう読むか、描画面の画素まで届くか、写しを集める Collector を確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const ScriptInput := preload("res://scripts/strategy/cutscene_script_input.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const FOLLOW := "local mx, my = input.mouse()\nobj.ox = mx - obj.x\nobj.oy = my - obj.y\nif input.button('left') then obj.alpha = 0.5 end"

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
	folder = ProjectSettings.globalize_path("user://script-input-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder.path_join("scripts"))
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	_neutral()
	_follow()
	_read_back()
	_require_and_anchor()
	_collector()
	await _pixels()
	Assets.root = "res://data/strategy"
	Assets.clear()
	print("入力の値　成功 %d 失敗 %d" % [passed, failed])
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


func _mouse_source() -> String:
	return "local x, y, i = input.mouse(); obj.ox, obj.oy, obj.oz = x, y, i and 1 or 0"


func _button_source(name: String) -> String:
	return "local d, p, r = input.button(%s); obj.ox, obj.oy, obj.oz = d and 1 or 0, p and 1 or 0, r and 1 or 0" % name


func _clicks_source(name: String) -> String:
	return "obj.ox, obj.oy, obj.oz = input.clicks(%s)" % name


# x=200, y=-100 で左を押している写し。
func _sample_snapshot() -> Dictionary:
	var collector := ScriptInput.Collector.new()
	collector.move(Vector2(200, -100), true)
	collector.press("left", Vector2(200, -100))
	return collector.peek()


func _neutral() -> void:
	_three(_mouse_source(), [0, 0, 0], "写しなしの mouse")
	for name: String in ["'left'", "'right'", "'middle'", ""]:
		_three(_button_source(name), [0, 0, 0], "写しなしの button(%s)" % name)
		_three(_clicks_source(name), [0, 0, 0], "写しなしの clicks(%s)" % name)


func _follow() -> void:
	ScriptInput.use(_sample_snapshot())
	var r := _run_script(FOLLOW)
	_check(is_equal_approx(float(r.ox), 200.0) and is_equal_approx(float(r.oy), -100.0), "付いて来る %s %s" % [r.ox, r.oy])
	_check(is_equal_approx(float(r.alpha), 0.5), "左を押している間は半透明 %s" % r.alpha)
	var released := ScriptInput.Collector.new()
	released.move(Vector2(200, -100), true)
	ScriptInput.use(released.peek())
	_check(is_equal_approx(float(_run_script(FOLLOW).alpha), 1.0), "離すと元の不透明度")
	ScriptInput.use(_sample_snapshot())
	var values := ScriptControl.values_of({}, 0.0, 1.0, 0)
	var text := ScriptControl.expand_text("<?mes(input.mouse())?>", values)
	# 数の書き方は LuaJIT（AviUtl2）と同じ（200.0 は "200"）。
	_check(text == "200", "本文の <?…?> から読める %s" % text)
	ScriptInput.use({})


func _read_back() -> void:
	var collector := ScriptInput.Collector.new()
	collector.move(Vector2(12, 34), true)
	collector.press("right", Vector2(5, 6))
	collector.press("middle", Vector2(7, 8))
	collector.release("middle")
	collector.press("middle", Vector2(9, 10))
	collector.release("middle")
	ScriptInput.use(collector.peek())
	_three(_mouse_source(), [12, 34, 1], "mouse の inside")
	_three(_button_source("'right'"), [1, 1, 0], "right の down・pressed・released")
	_three(_button_source("'middle'"), [0, 1, 1], "middle の down・pressed・released")
	_three(_button_source("'left'"), [0, 0, 0], "押していない left")
	_three(_button_source(""), [0, 0, 0], "省くと left")
	_three(_clicks_source("'right'"), [1, 5, 6], "right の clicks")
	_three(_clicks_source("'middle'"), [2, 9, 10], "middle の clicks")
	_three(_button_source("'wheel'"), [0, 0, 0], "知らない名前")
	_three(_button_source("1"), [0, 0, 0], "数の名前")
	_three(_clicks_source("{}"), [0, 0, 0], "表の名前")
	_three("obj.ox, obj.oy, obj.oz = (obj.input == nil) and 1 or 0, input.mouse(), 0", [1, 12, 0], "obj には出さない")
	ScriptInput.use({})


func _require_and_anchor() -> void:
	var file := FileAccess.open(folder.path_join("scripts/pointer.lua"), FileAccess.WRITE)
	file.store_string("return function() return input.mouse() end")
	file.close()
	Assets.root = folder
	Assets.clear()
	ScriptInput.use(_sample_snapshot())
	_three("local x, y, i = require('pointer')(); obj.ox, obj.oy, obj.oz = x, y, i and 1 or 0", [200, -100, 1], "部品から読める")
	_three("local n = obj.setanchor('input', 1); local x = input.mouse(); obj.ox, obj.oy, obj.oz = n, x, 0", [0, 200, 0],
		"setanchor は input を予約名にする")
	ScriptInput.use({})
	_three(_mouse_source(), [0, 0, 0], "use({}) で決まった値に戻る")


func _collector() -> void:
	var collector := ScriptInput.Collector.new()
	collector.press("left", Vector2(1, 2))
	collector.release("left")
	var first := collector.take()
	var left: Dictionary = first["buttons"]["left"]
	_check(not left["down"] and left["pressed"] and left["released"] and left["count"] == 1, "1コマで押して離す %s" % left)
	var second: Dictionary = collector.take()["buttons"]["left"]
	_check(not second["pressed"] and not second["released"] and second["count"] == 1, "次の take は印が消える %s" % second)
	collector.release("left")
	collector.release("wheel")
	var third: Dictionary = collector.peek()["buttons"]["left"]
	_check(not third["released"] and third["count"] == 1, "押していない release は何もしない %s" % third)
	collector.move(Vector2(3, 4), true)
	collector.reset()
	var fourth := collector.peek()
	_check(fourth["buttons"]["left"]["count"] == 0 and fourth["x"] == 3.0 and fourth["inside"], "reset は位置を残す %s" % fourth)
	collector.press("left", Vector2(3, 4))
	collector.leave()
	var fifth := collector.peek()
	_check(not fifth["inside"] and not fifth["buttons"]["left"]["down"] and fifth["buttons"]["left"]["released"],
		"leave は外・離した扱い %s" % fifth)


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


func _draw_at(at: Vector2, label: String, there: Vector2, not_there: Vector2) -> void:
	var collector := ScriptInput.Collector.new()
	collector.move(at, true)
	canvas.input_snapshot = collector.peek()
	canvas.seek(0.5)
	var got: Array = await _colors(canvas, [there, not_there])
	_check(_red(got[0]) and not _red(got[1]), "%s：%s が赤・%s は赤でない %s" % [label, there, not_there, got])


func _pixels() -> void:
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := _shot(_picture())
	_check(Cuts.validate(shot).is_empty(), "作品の検証 " + Cuts.validate(shot))
	canvas.present(shot)
	await _draw_at(Vector2(200, -100), "付いて来る", Vector2(1160, 440), Vector2(960, 540))
	await _draw_at(Vector2(-300, 200), "同じ時刻で写しを変える", Vector2(660, 740), Vector2(1160, 440))
	_check(ScriptInput.current() == ScriptInput.neutral(), "描いた後の写しは決まった値")
	var nested := {"id": "child", "kind": Cuts.COMPOSITION, "layer": 1, "start": 0.0, "end": 2.0, "shot": _shot(_picture()),
		"properties": {}}
	var outer := _shot(nested)
	_check(Cuts.validate(outer).is_empty(), "入れ子の検証 " + Cuts.validate(outer))
	canvas.present(outer)
	await _draw_at(Vector2(200, -100), "入れ子の中の文", Vector2(1160, 440), Vector2(960, 540))
	# 写しを入れない描画面（2つ目）は (0,0) に描く。
	canvas.visible = false
	var other := Canvas.new()
	root.add_child(other)
	other.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	other.present(_shot(_picture()))
	other.seek(0.5)
	var got: Array = await _colors(other, [Vector2(960, 540), Vector2(1160, 440)])
	_check(_red(got[0]) and not _red(got[1]), "写しを入れない描画面は中央 %s" % [got])
	other.queue_free()
	canvas.queue_free()
	await process_frame
