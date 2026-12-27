extends SceneTree

# 半透明の物に写しの効果（円形配置・ランダム配置・オブジェクト分割・メッシュ変形・立方体・スクリプト制御の obj.draw など）を掛けても、
# 透明度が二重に掛からず、効果の無い物と同じ色で描かれる（描画面の絵は透過を掛けた色で持つため）。
# 再生用と編集下見の Canvas の両方の画素を見る。

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

var canvas: Control
var background := Color.BLACK
var folder := ""
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item

func _shot(effects: Array) -> Dictionary:
	return {"duration": 2.0, "layer_order": "free", "tracks": [{"id": "p", "kind": "portrait", "layer": 1, "start": 0.0, "end": 2.0,
		"source": folder.path_join("half.png"), "properties": {"x": 960.0, "y": 590.0, "scale": 1.0}, "attached_effects": effects}]}

func _read(p: Vector2) -> Color:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var t: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return image.get_pixelv(Vector2i((t * p).round()))

func _run():
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://rim-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 0.0, 0.0, 0.5))
	image.save_png(folder.path_join("half.png"))
	var cases := {
		"none": [],
		"円形配置": [_effect("円形配置", {"effect_54_02": 0.0, "effect_54_05": 1.0}, {"回転無し": true})],
		"ランダム配置": [_effect("ランダム配置", {"effect_55_01": 1.0, "effect_55_02": 0.0})],
		"オブジェクト分割": [_effect("オブジェクト分割")],
		"メッシュ変形": [_effect("メッシュ変形")],
		"立方体(カメラ制御)": [_effect("立方体(カメラ制御)")],
		"スクリプト制御 obj.draw": [_effect("スクリプト制御", {}, {"スクリプト": "obj.draw()"})],
		"スクリプト制御 obj.drawpoly": [_effect("スクリプト制御", {}, {"スクリプト": "obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0)"})],
		"スクリプト制御 obj.draw 透明度0.5": [_effect("スクリプト制御", {}, {"スクリプト": "obj.draw(0,0,0,1,0.5)"})],
	}
	for script in [Canvas, PreviewCanvas]:
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		canvas.present({"duration": 2.0, "layer_order": "free", "tracks": []})
		canvas.seek(0.5)
		background = await _read(Vector2(960, 590))
		var expected := Color.BLACK
		for name in cases:
			var shot := _shot(cases[name])
			var problem := Cuts.validate(shot)
			canvas.present(shot)
			canvas.seek(0.5)
			_check(problem.is_empty(), "作品の検証 " + problem)
			var c := await _read(Vector2(960, 590))
			var label := "%s %s (%d,%d,%d)" % [script.resource_path.get_file(), name, c.r8, c.g8, c.b8]
			if name == "none":
				expected = c
				_check(absi(c.r8 - 135) <= 3, "半分透明の赤 " + label)
			elif name.ends_with("透明度0.5"):
				# 物の透明度 0.5 に描く時の透明度 0.5 を掛けて 0.25。
				var quarter := Color(1, 0, 0) * 0.25 + background * 0.75
				_check(absi(c.r8 - quarter.r8) <= 4 and absi(c.g8 - quarter.g8) <= 4, "透明度を1回ずつ掛ける " + label)
			elif name == "立方体(カメラ制御)":
				# 前と後ろの面が重なる：赤の半透明を2枚重ねた色。
				var two := Color(1, 0, 0) * 0.75 + background * 0.25
				_check(absi(c.r8 - two.r8) <= 4 and absi(c.g8 - two.g8) <= 4, "2面が重なる " + label)
			else:
				_check(absi(c.r8 - expected.r8) <= 3 and absi(c.g8 - expected.g8) <= 3 and absi(c.b8 - expected.b8) <= 3,
					"効果の無い物と同じ色 " + label)
		canvas.queue_free()
		await process_frame
	print("半透明の写し 成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
