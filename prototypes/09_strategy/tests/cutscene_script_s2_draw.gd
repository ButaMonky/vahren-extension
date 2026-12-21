# スクリプト制御の描き手と obj.draw（#2673 段階2b）を、実際の画素で確かめる。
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
	_pure()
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


# 画面なしで確かめる計算の部品。
func _pure() -> void:
	var list := [{"op": "draw", "to": "frm", "v": [10.0, 0.0, 0.0, 0.5, 0.5, 0.0, 0.0, 0.0], "billboard": 0,
		"d": {"ox": -20.0, "zoom": 2.0, "alpha": 2.0}}, {"op": "poly", "to": "frm"}, {"op": "draw", "to": "tmp", "v": [0, 0, 0, 1, 1, 0, 0, 0]}]
	var places := Render.places_of(list)
	_check(places.size() == 1 and absf(places[0].ox + 10.0) < 1e-9 and absf(places[0].zoom - 1.0) < 1e-9
		and absf(places[0].alpha - 1.0) < 1e-9, "呼んだ時の値の差を足す（frm の draw だけ）")
	_check(absf(Render.tilt_matrix(60.0, 0.0).determinant() - 0.5) < 1e-6, "X軸回転60度で縦が半分")
	_check(absf(Render.tilt_matrix(0.0, 90.0).determinant()) < Render.FLAT_LIMIT, "Y軸回転90度は幅が0")
	_check(Render.blend_key("add") == "add" and Render.blend_key("sub") == "subtract" and Render.blend_key("diff") == "difference"
		and Render.blend_key("none") == "normal" and Render.blend_key("alpha_max") == "normal", "合成モードの名前を13種に直す")
	var stage := Render.make_stage({"draw_state": false}, 1.0)
	_check(stage.is_empty(), "frm に描かない文は段を作らない")
	var item := {"script_draw": {"places": [{"ox": 0.0, "oy": 0.0, "oz": 0.0, "zoom": 1.0, "alpha": 1.0, "rx": 0.0, "ry": 0.0,
		"rz": 0.0, "billboard": 0}], "scale": 1.0}}
	_check(Render.pieces(item, Transform2D.IDENTITY, Vector2(100, 100)).size() == 1, "描く回が1つなら四角が1つ")
	item.script_draw.places[0].rx = 90.0
	_check(Render.pieces(item, Transform2D.IDENTITY, Vector2(100, 100)).is_empty(), "幅0の面は描かない")
	item.script_draw.places[0].oz = -2000.0
	item.script_draw.places[0].rx = 0.0
	_check(Render.pieces(item, Transform2D.IDENTITY, Vector2(100, 100)).is_empty(), "カメラの後ろは描かない")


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
	var got: Array = []
	# 1：X軸回転60度で縦が半分。
	_show([_window("obj.draw(0,0,0,1,1,60)")])
	got = await _read([Vector2(800, 365), Vector2(800, 435), Vector2(800, 470), Vector2(800, 330)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID) and _empty(got[2]) and _empty(got[3]), "%s rx60 は縦が半分" % label)
	# 2：Y軸回転60度で横が半分。
	_show([_window("obj.draw(0,0,0,1,1,0,60)")])
	got = await _read([Vector2(720, 400), Vector2(880, 400), Vector2(930, 400), Vector2(670, 400)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID) and _empty(got[2]) and _empty(got[3]), "%s ry60 は横が半分" % label)
	# 3：X軸90度は何も見えない。
	_show([_window("obj.draw(0,0,0,1,1,90)")])
	got = await _read([Vector2(800, 400), Vector2(800, 420)])
	_check(_empty(got[0]) and _empty(got[1]), "%s rx90 は何も見えない" % label)
	# 4：呼んだ時の値の差（1つ目は -600、2つ目は 0）。
	_show([_window("obj.ox=-300; obj.draw(); obj.ox=300; obj.draw()")])
	got = await _read([Vector2(500, 400), Vector2(1100, 400), Vector2(800, 400)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID) and _empty(got[2]), "%s ox を変えながら draw %s" % [label, got[2].to_html(false)])
	# 5：描く命令の無い文では子画面が増えない。
	_show([])
	var base := _surfaces()
	_show([_window("obj.ox = 10")])
	await _read([Vector2(10, 10)])
	_check(_surfaces() == base, "%s 描かない文では子画面が増えない %d/%d" % [label, _surfaces(), base])
	# 6：draw_state だけ真だと物を描かない。
	_show([_window("obj.setoption('draw_state', true)")])
	got = await _read([Vector2(800, 400)])
	_check(_empty(got[0]), "%s draw_state だけでは何も見えない" % label)
	# 7：後のフィルタ効果。描いたら外れる、obj.effect() があれば前へ移る、描かなければ掛かる。
	_show([_window("obj.draw()", [_dark()])])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], SOLID), "%s draw した後の色調補正は外れる %s" % [label, got[0].to_html(false)])
	_show([_window("obj.effect()\nobj.draw()", [_dark()])])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color.BLACK, 6) and not _empty(got[0]) or _near(got[0], Color.BLACK, 6),
		"%s obj.effect() で後の効果が前へ移る %s" % [label, got[0].to_html(false)])
	_show([_window("obj.ox = 0", [_dark()])])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color.BLACK, 6), "%s 描かない文では後の効果が掛かる %s" % [label, got[0].to_html(false)])
	# 8：下の段の青い窓に add で重ねると足し算の色。
	_show([{"id": "b", "kind": "message_window", "start": 0.0, "end": 2.0, "properties": BLUE},
		_window("obj.setoption('blend','add'); obj.draw()")])
	got = await _read([Vector2(800, 400)])
	var added := Color(SOLID.r, SOLID.g, 1.0)
	_check(_near(got[0], added, 6), "%s blend add は足し算の色 %s" % [label, got[0].to_html(false)])
	_show([{"id": "b", "kind": "message_window", "start": 0.0, "end": 2.0, "properties": BLUE},
		_window("obj.draw()")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], SOLID, 6), "%s blend 指定なしは普通に重なる %s" % [label, got[0].to_html(false)])
	# 9：billboard 3 で回転が消える。
	_show([_window("obj.setoption('billboard',3); obj.draw(0,0,0,1,1,60)")])
	got = await _read([Vector2(800, 335), Vector2(800, 465)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID), "%s billboard 3 で縦が元のまま" % label)
	# 10：同じ文のまま進めても子画面が増えない。物を消すと元に戻る。
	_show([_window("obj.draw(-300,0)\nobj.draw(300,0)")])
	await _read([Vector2(10, 10)])
	var first := _surfaces()
	for i in 10:
		canvas.seek(0.5 + 0.05 * (i + 1))
		await process_frame
	_check(_surfaces() == first, "%s 10コマ進めても子画面が増えない %d/%d" % [label, _surfaces(), first])
	_show([])
	await _read([Vector2(10, 10)])
	_check(_surfaces() == base, "%s 物を消すと子画面が戻る %d/%d" % [label, _surfaces(), base])


func _surfaces() -> int:
	return canvas.find_children("*", "SubViewport", true, false).size()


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
