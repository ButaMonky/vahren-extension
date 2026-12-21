# 立ち絵を影絵にするキーと透明部分を、編集画面とゲームの実画素で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const STAGE := Vector2(1920, 1080)
const POINTS := [Vector2(690, 410), Vector2(780, 410), Vector2(690, 250),
	Vector2(1210, 410), Vector2(690, 540)]

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(STAGE)
	folder = "user://silhouette-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = _shot()
	root.add_child(editor)
	editor._open_events()
	var event_editor := editor.get_child(editor.get_child_count() - 1)
	var workbench: Control = event_editor._shot
	var canvas: Control = workbench._canvas
	workbench.select_track(1)
	var before := await _pixels(canvas)
	_check(before[0].r > 0.6 and before[1] == before[4] and before[0] == before[2]
		and before[0] == before[3], "元の絵・透明な抜き・上にはみ出す枠・別の立ち絵を表示する")
	var menu := _options_with(workbench, "影絵の強さ（%）")
	if not _check(menu != null and _select(menu, "影絵の強さ（%）"), "キーフレームの項目から影絵を選ぶ"):
		editor.free()
		_finish()
		return
	var controls := true
	for pair: Array in [[0.0, 0.0], [1.0, 100.0], [2.0, 0.0]]:
		workbench.seek(pair[0])
		controls = _press(workbench, "再生位置にキーを足す") and controls
		var value := workbench.find_child("PortraitSilhouetteKeyValue", true, false) as SpinBox
		if value == null:
			controls = false
		else:
			value.value = pair[1]
	_check(controls, "公開されているキー編集から強さを設定する")
	workbench.seek(1.0)
	var ink := await _pixels(canvas)
	_check(ink[0].r < 0.03 and ink[0].g < 0.03 and ink[0].b < 0.03 and ink[2] == ink[0],
		"100%では枠の内側も上にはみ出した部分も黒くなる")
	_check(ink[1] == before[1] and ink[3] == before[3] and ink[4] == before[4],
		"立ち絵の透明な部分、枠外、別の立ち絵は変わらない")
	workbench.seek(0.5)
	var half := await _pixels(canvas)
	_check(half[0].r > 0.2 and half[0].r < before[0].r - 0.2, "中間では強さに応じて色が暗くなる")
	workbench.seek(0.0)
	_check(await _pixels(canvas) == before, "巻き戻すと元の色に戻る")
	var path := folder.path_join("scenario.json")
	var saved := Author.new()
	var ok: bool = editor.doc.save(path) == OK and saved.open(path) == OK
	editor.free()
	if _check(ok, "演出と影絵のキーを通常の方法で保存し、開き直す"):
		var player := Player.new()
		root.add_child(player)
		player.begin(saved.data.events[0], {})
		player.set_process(false)
		player._canvas.seek(1.0)
		_check(await _pixels(player._canvas) == ink, "ゲーム内の演出でも同じ時刻の画素が一致する")
		player.free()
		var invalid: Dictionary = saved.data.events[0].nodes[0].shot
		invalid.tracks[1].keys.silhouette[1][1] = 101.0
		_check(not Cuts.validate(invalid).is_empty(), "100%を超える影絵の強さは保存できない")
		invalid.tracks[1].keys.silhouette[1][1] = 100.0
		await _test_rig(invalid, ink)
	var capture := OS.get_environment("VAHREN_SILHOUETTE_CAPTURE")
	if not capture.is_empty():
		await _capture_example(capture)
	_finish()


# 四隅のある骨付き素材でも色と透過部分を同じように処理する。
func _test_rig(shot: Dictionary, ink: PackedColorArray) -> void:
	var path := folder.path_join("figure.json")
	var saved := Rig.save_file(path, {
		"format": Rig.FORMAT, "version": Rig.VERSION, "name": "透過部分を持つ立ち絵",
		"bones": [{"id":"root"}, {"id":"corner", "parent":"root"}],
		"parts": [{"id":"body","bone":"root","image":"figure.png","pivot":[40,100],
			"corner_bones":["", "corner", "corner", ""]}],
		"clips": {"idle":{"duration":2.0,"tracks":{}}}
	})
	if not _check(saved == OK, "四隅で変形できる素材を用意する"):
		return
	shot.tracks[1].source = path
	# 骨組みの立ち絵は足元（支点）が X・Y。一枚絵（絵の中央が X・Y）と同じ所に描くよう、絵の高さ100×拡大率5÷2 だけ下げる。
	shot.tracks[1].properties.y += 100.0 * 5.0 * 0.5
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	canvas.seek(1.0)
	_check(await _pixels(canvas) == ink, "骨付き素材でも枠・影絵・透過が一致する")
	canvas.free()


# 水路の街の見本を開き、編集できる影絵の演出を撮る。
func _capture_example(path: String) -> void:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	for event: Dictionary in scenario.events:
		for node: Dictionary in event.nodes:
			if node.kind != "shot":
				continue
			for track: Dictionary in node.shot.tracks:
				if track.get("source", "").ends_with("river_gate_twilight.png"):
					var shot: Dictionary = node.shot
					_check(Cuts.sample(shot, 1.9).portraits[0].pose.silhouette == 100.0
						and Cuts.sample(shot, 2.8).portraits[0].pose.silhouette == 0.0,
						"水路の街の見本では見張りが影絵から色つきに戻る")
					var canvas := Canvas.new()
					root.add_child(canvas)
					canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
					canvas.present(shot)
					canvas.seek(1.9)
					await process_frame
					await RenderingServer.frame_post_draw
					_check(root.get_texture().get_image().save_png(path) == OK, "水路の街の演出例を撮る")
					canvas.free()
					return
	_check(false, "水路の街の演出例を見つける")


# 色が分かる立ち絵の中央に穴を空け、枠と重ねても後ろが見えるようにする。
# 一枚絵の立ち絵は X・Y が絵の中央。足元を y=680 に置くため、絵の高さ100×拡大率5÷2 だけ上げた 430 に置く。
func _shot() -> Dictionary:
	var background := folder.path_join("back.png")
	var portrait := folder.path_join("figure.png")
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color("#304a60"))
	image.save_png(background)
	image = Image.create_empty(80, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(16, 0, 48, 80), Color("#e57851"))
	image.fill_rect(Rect2i(32, 40, 16, 16), Color.TRANSPARENT)
	image.save_png(portrait)
	return {"duration": 2.0, "tracks": [
		{"id":"back","kind":"background","start":0,"end":2,"source":background,"properties":{},"keys":{}},
		{"id":"main","kind":"portrait","start":0,"end":2,"source":portrait,
			"properties":{"x":780,"y":430,"scale":5},"keys":{},
			"frame":{"mode":"open_top","x":610,"y":350,"width":330,"height":180}},
		{"id":"other","kind":"portrait","start":0,"end":2,"source":portrait,
			"properties":{"x":1300,"y":430,"scale":5},"keys":{}}
	]}


func _pixels(canvas: Control) -> PackedColorArray:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := PackedColorArray()
	for point: Vector2 in POINTS:
		result.append(image.get_pixelv(Vector2i(transform * point)))
	return result


func _options_with(parent: Node, label: String) -> OptionButton:
	for child: OptionButton in parent.find_children("*", "OptionButton", true, false):
		for i in child.item_count:
			if child.get_item_text(i) == label:
				return child
	return null


func _select(menu: OptionButton, label: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			menu.select(i)
			menu.item_selected.emit(i)
			return true
	return false


func _press(parent: Node, label: String) -> bool:
	for child in parent.find_children("*", "Button", true, false):
		if child.text == label:
			child.pressed.emit()
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("立ち絵の影絵　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
