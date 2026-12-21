# スクリプト制御の obj.effect の道の分け方（#2673 段階4b）を、実際の画素で確かめる。
# 4b では途中の effect は旧動作の保持で、段階3までと同じ見た目（物全体に掛かる）。順番どおりに掛かるのは 4d から。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}
const SOLID := Color("#e69933")

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _track(id: String, kind: String, properties: Dictionary, source: String, after := []) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	var effects := [script]
	effects.append_array(after)
	return {"id": id, "kind": kind, "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": effects}


func _dark() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "色調補正")
	item.properties["filter_00_01"] = 0.0
	return item


func _window(source: String, after := []) -> Dictionary:
	return _track("w", "message_window", WINDOW, source, after)


func _cases(label: String) -> void:
	var red := Color.RED
	# 15：前置きの単色化の後に draw。窓全体が赤くなり、写しは元の位置から 100 左（500〜900）。
	_show([_window("obj.effect('単色化','色',0xff0000,'輝度を保持する',0); obj.draw(-100,0)")])
	var got: Array = await _read([Vector2(700, 400), Vector2(1000, 400)])
	_check(_near(got[0], red) and _empty(got[1]), "%s 前置きの単色化の後の draw %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 16：退行しない。draw の後の effect も、旧動作の保持で物全体に掛かる（両方の写しが赤）。
	_show([_window("obj.draw(-150,0); obj.effect('単色化','色',0xff0000,'輝度を保持する',0); obj.draw(150,0)")])
	got = await _read([Vector2(600, 400), Vector2(1000, 400)])
	_check(_near(got[0], red) and _near(got[1], red), "%s 途中の effect は物全体に掛かる（旧動作の保持） %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 動きの効果は描く時の物の値に効く（座標 X 300 で窓が右へ）。
	_show([_window("obj.effect('座標','X',300)")])
	got = await _read([Vector2(1000, 400), Vector2(400, 400)])
	_check(_near(got[0], Color("#e69933")) and _empty(got[1]), "%s 動きの効果で窓がずれる %s" % [label, got[0].to_html(false)])


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
