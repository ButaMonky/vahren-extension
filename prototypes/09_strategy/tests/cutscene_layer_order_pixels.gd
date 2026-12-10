# 作業前の見本の描画を保存し、改修後に同じ時刻の画像と比べる。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
var samples: Array[Dictionary] = []
var canvas: Control
var count := 0
var failed := 0
var mode := OS.get_environment("VAHREN_LAYER_CAPTURE_MODE")
var folder := OS.get_environment("VAHREN_LAYER_PIXELS")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if DisplayServer.get_name() == "headless" or folder.is_empty():
		printerr("描画のある環境で基準画像のフォルダーを指定してください。")
		quit(1)
		return
	root.size = Vector2i(960, 540)
	await process_frame
	for entry in DirAccess.get_files_at("res://data/strategy"):
		if not entry.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/strategy/" + entry))
		if data is Dictionary:
			scan(data, data, entry.get_basename())
	# 配布作品の素材は各作品の保存先から解決して比較する。
	var reports := ProjectSettings.globalize_path("res://../../docs/codex/reports").simplify_path()
	for relative: String in ["cape-mesh-loop/作品/シナリオ.json", "vfx-scene-authoring-fixture/シナリオ.json", "issue297/作品/シナリオ.json"]:
		var document := Document.new()
		var asset := reports.path_join(relative)
		var status := document.open(asset, true, true)
		check(status == OK, "配布作品を開く " + relative)
		if status == OK:
			scan(document.data, document.data, relative)
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for sample: Dictionary in samples:
		canvas.present(sample.shot)
		for step in range(floori(float(sample.shot.duration) * 2.0) + 1):
			canvas.seek(step * 0.5)
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var file := folder.path_join("%03d.png" % count)
			if mode == "capture":
				check(image.save_png(file) == OK, "基準画像 %s %.1f" % [sample.file, step * 0.5])
			else:
				var expected := Image.load_from_file(file)
				check(expected != null and expected.get_format() == image.get_format() and expected.get_data() == image.get_data(),
					"基準画像 %s %.1f" % [sample.file, step * 0.5])
			count += 1
	var legacy_failures := failed
	if mode != "capture":
		await check_new_order()
		print("自由な重ね順の描画 成功 %d、失敗 %d" % [8 - failed + legacy_failures, failed - legacy_failures])
	canvas.free()
	print("既存演出の画素比較 見本 %d、成功 %d、失敗 %d" % [samples.size(), count - legacy_failures, legacy_failures])
	quit(int(failed != 0 or count == 0))


func scan(value: Variant, document: Dictionary, file: String) -> void:
	if value is Array:
		for item: Variant in value:
			scan(item, document, file)
	elif value is Dictionary:
		if value.has("duration") and value.get("tracks") is Array:
			var compiled := Composition.resolve(value, document)
			check(compiled.problem.is_empty(), file + " の演出を読む")
			if compiled.problem.is_empty():
				samples.append({"shot": compiled.shot, "file": file})
			return
		for item: Variant in value.values():
			scan(item, document, file)


func check(ok: bool, title: String) -> void:
	if not ok:
		failed += 1
		print("NG: " + title)


# 異なる種類の帯も同じ順に並び、範囲効果がその時点までの絵を読む。
func check_new_order() -> void:
	var files := {}
	for row: Array in [["blue", Color("#305bba")], ["red", Color("#e63250")], ["green", Color("#32af52")]]:
		var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		image.fill(row[1])
		var path := ProjectSettings.globalize_path("user://layers-%s-%d.png" % [row[0], Time.get_ticks_usec()])
		image.save_png(path)
		files[row[0]] = path
	var bg := make_band("bg", "background", files.blue)
	var red := make_band("red", "portrait", files.red, {"x": 960.0, "y": 650.0, "scale": 9.0})
	var green := make_band("green", "portrait", files.green, {"x": 960.0, "y": 650.0, "scale": 9.0})
	var center := Vector2i(480, 270)
	var corner := Vector2i(40, 40)
	var drawing := await render_layers([bg, red, green])
	check(drawing.get_pixelv(center).g > drawing.get_pixelv(center).r, "同種の立ち絵を重ねると後ろの段が手前")
	drawing = await render_layers([bg, green, red])
	check(drawing.get_pixelv(center).r > drawing.get_pixelv(center).g, "二つの立ち絵を入れ替えると重なる色も逆になる")
	var gray := make_band("gray", "region_grayscale")
	gray.region = {"x": 0, "y": 0, "width": 1920, "height": 1080}
	drawing = await render_layers([bg, gray, red])
	check(is_gray(drawing.get_pixelv(corner)) and not is_gray(drawing.get_pixelv(center)),
		"白黒はその前の背景だけに効く")
	var caption := make_band("caption", "caption", "", {"text": "赤い台詞", "x": 500.0, "y": 350.0, "color": "#ff0000"})
	drawing = await render_layers([bg, red, caption, gray])
	check(is_gray(drawing.get_pixelv(corner)) and is_gray(drawing.get_pixelv(center))
		and tinted_pixels(drawing, Rect2i(195, 155, 110, 38)) == 0, "最後に置いた白黒は手前の立ち絵と文字にも効く")
	drawing = await render_layers([bg, gray, caption, red])
	check(tinted_pixels(drawing, Rect2i(195, 155, 110, 38)) > 0, "白黒より手前の文字は色が残る")

	var nested := make_band("nested", "composition")
	nested.shot = {"duration": 2.0, "tracks": [green]}
	red.mask = {"kind": "rectangle", "x": 630, "y": 390, "width": 530, "height": 290, "feather": 0.0, "invert": false}
	drawing = await render_layers([bg, nested, red])
	check(drawing.get_pixelv(center).r > drawing.get_pixelv(center).g, "マスク付き立ち絵を入れ子より前に置ける")
	drawing = await render_layers([bg, red, nested])
	check(drawing.get_pixelv(center).g > drawing.get_pixelv(center).r, "入れ子をマスク付き立ち絵より前に置ける")

	var particle := make_band("fire", "particle", "", {"x": 960.0, "y": 540.0, "size": 140.0, "color": "#ffdc46"})
	particle.blend = "add"
	particle.emitter = Canvas.Cuts.EMITTER_DEFAULT.duplicate(true)
	particle.emitter.merge({"continuous": false, "bursts": [[0, 1]], "lifetime": 2.0, "speed": 0.0, "gravity": 0.0}, true)
	drawing = await render_layers([bg, particle, red])
	var behind := drawing.get_pixelv(center)
	drawing = await render_layers([bg, red, particle])
	var in_front := drawing.get_pixelv(center)
	check(in_front.g > behind.g + 0.12, "加算粒子は帯の位置より背後の絵だけと合成")
	for path: String in files.values():
		DirAccess.remove_absolute(path)


func render_layers(tracks: Array) -> Image:
	canvas.present({"duration": 2.0, "layer_order": "free", "tracks": tracks})
	canvas.seek(0.25)
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func make_band(id: String, kind: String, source := "", properties := {}) -> Dictionary:
	return {"id": id, "kind": kind, "source": source, "start": 0.0, "end": 2.0, "properties": properties}


func is_gray(color: Color) -> bool:
	return absf(color.r - color.g) < 0.025 and absf(color.r - color.b) < 0.025


func tinted_pixels(image: Image, box: Rect2i) -> int:
	var total := 0
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			if not is_gray(image.get_pixel(x, y)):
				total += 1
	return total
