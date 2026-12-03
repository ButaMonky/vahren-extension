# 透明な子の粒子を制作画面・移設先の戦略演出・通常戦闘で比べる。
extends "res://tests/editor_cutscene_compositions.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const SMOKE := Color("#34748380")
const FEATHER := Color("#34748340")
const SPARK := Color("#af673780")
const ASH := Color("#b72a8180")
const COLOR_WASH := Color("#12063828")
const CHILD_OPACITY := 0.75
const EDGE := FOCUS + Vector2(-50, 0)
const CLEAR := FOCUS + Vector2(-65, 0)
const SPARK_ONLY := FOCUS + Vector2(0, -60)
const FRONT := FOCUS + Vector2(15, 0)
const CAPTION_POS := Vector2(1050, 875)

var _configured := false
var _reference: Array[Color] = []


func _author(source: String) -> bool:
	if not await super._author(source):
		return false
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "作成した作品を読み直して粒子を加える"):
		return false
	var shot: Dictionary = doc.data.events[1].nodes[0].shot
	shot.tracks[0].properties.opacity = 0.0
	var parent_track: Dictionary = doc.data.events[0].nodes[0].shot.tracks[1]
	parent_track.properties = {"opacity": CHILD_OPACITY}
	var smoke := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	var spark := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	smoke.fill_rect(Rect2i(5, 5, 15, 15), SMOKE)
	smoke.fill_rect(Rect2i(3, 5, 2, 15), FEATHER)
	spark.fill_rect(Rect2i(7, 7, 10, 10), SPARK)
	spark.fill_rect(Rect2i(10, 1, 4, 3), SPARK)
	var ash := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	ash.fill(ASH)
	shot.tracks.append(_particle("smoke", FOCUS, 144.0, smoke))
	shot.tracks.append(_particle("spark", FOCUS, 144.0, spark))
	shot.tracks.append(_particle("ash", FRONT, 16.0, ash))
	shot.tracks.append(_track("wash", "effect", 2.0, "", {"color": "#" + COLOR_WASH.to_html()}))
	shot.tracks.append(_track("caption", "caption", 2.0, "",
		{"text": "風に流れる煙と火花", "x": CAPTION_POS.x, "y": CAPTION_POS.y}))
	var editor := Editor.new()
	editor.initial_data = doc.data
	root.add_child(editor)
	if not _check(_press(editor, "イベントを作る"), "戦略地図から粒子のある場面を開く"):
		editor.queue_free()
		return false
	var events = editor.get_child(editor.get_child_count() - 1)
	events.select_event(1)
	var workbench: Control = events._shot
	workbench.select_track(4)
	workbench.seek(0.75)
	await process_frame
	_check(workbench._canvas._particle_layer == null, "通常の粒子だけなら描画先と画面コピーを増やさない")
	if not _check(_set_emitter_blend(workbench, "加算", "add"), "火花の帯で通常と加算から加算を選ぶ"):
		editor.queue_free()
		return false
	await process_frame
	_check(workbench._canvas._particle_outputs.size() == 3, "煙→加算の火花→通常の灰の順を維持")
	_check(_set_emitter_blend(workbench, "通常", "normal") and not workbench._current().has("blend")
		and workbench._canvas._particle_layer == null, "同じ時刻で通常に戻すと追加の描画先を片付ける")
	_check(_set_emitter_blend(workbench, "加算", "add"), "加算を選び直す")
	var capture := OS.get_environment("VAHREN_PARTICLE_BLEND_CAPTURE")
	if not capture.is_empty():
		var author_view := await _read_picture(workbench._canvas)
		_check((author_view.image as Image).save_png(capture) == OK, "粒子の帯で加算を選んだ制作画面を保存")
		print("粒子の合成の描画寸法 %s" % str((author_view.image as Image).get_size()))
	events.select_event(0)
	workbench.seek(0.25)
	_scrub(workbench._timeline, 0.25, 0.75)
	var reading := await _read_picture(workbench._canvas)
	_reference = reading.colors
	_configured = true
	var preview_ok := _check(_picture_matches(reading, true), "透明な子で煙の縁、加算、後の灰、画面色と字幕を照合")
	_check(editor.doc.save(source.path_join(SOURCE)) == OK, "合成方法と素材を保存")
	var reopened := Editor.Document.new()
	_check(reopened.open(source.path_join(SOURCE)) == OK
		and reopened.data.events[1].nodes[0].shot.tracks[4].get("blend") == "add"
		and not reopened.data.events[1].nodes[0].shot.tracks[3].has("blend"),
		"保存した加算だけが読み直した発生器に残る")
	editor.queue_free()
	await process_frame
	return preview_ok


# 元のPNGの色・透過を残し、寿命途中も値を一定にして色の式だけを比べる。
func _particle(id: String, point: Vector2, diameter: float, image: Image) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"continuous": false, "bursts": [[0, 1]], "lifetime": 2.0, "speed": 0.0, "gravity": 0.0,
		"lifetime_curves": {"opacity": [[0.0, 100.0], [1.0, 100.0]]},
		"sprite": Cuts.ParticleSprites.pack_png(image.save_png_to_buffer(), Vector2(0.5, 0.5)).sprite}, true)
	return {"id": id, "kind": "particle", "start": 0.0, "end": 2.0, "emitter": emitter,
		"properties": {"x": point.x, "y": point.y, "size": diameter}}


func _set_emitter_blend(editor: Control, label: String, mode: String) -> bool:
	if editor.find_child("StoryLayerBlend", true, false) == null:
		for button: Button in editor._fields.find_children("*", "Button", true, false):
			if button.text.contains("素材と時間"):
				button.pressed.emit()
				break
	var picker := editor.find_child("StoryLayerBlend", true, false) as OptionButton
	if picker == null or picker.item_count != 2:
		return false
	for i in picker.item_count:
		if picker.get_item_text(i) == label:
			picker.select(i)
			picker.item_selected.emit(i)
			return editor._current().get("blend", "normal") == mode
	return false


func _play_story() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var player := Player.new()
	player.project = _received
	layer.add_child(player)
	if _check(player.begin(_received.events[0], {}), "元素材を外した移設先で戦略イベントを開始"):
		player.set_process(false)
		var canvas: Control = player._canvas
		canvas.seek(0.75, true)
		_check(await _picture(canvas, true) and canvas._playing.size() == 2, "移設先の戦略で粒子・字幕・子の音が一致")
		canvas.seek(2.3)
		_check(await _picture(canvas, false, false), "帯の終了で粒子と字幕を消す")
		canvas.seek(0.75)
		_check(await _picture(canvas, true), "逆シークで加算と縁の画素が戻る")
	layer.queue_free()
	await process_frame


# 親試験の地図下見と実戦でも同じ画素を使う。
func _picture(canvas: Control, grandchild: bool, child := true) -> bool:
	if not _configured:
		return await super._picture(canvas, grandchild, child)
	var reading := await _read_picture(canvas)
	if not _picture_matches(reading, child):
		return false
	for i in _reference.size():
		if child and not _close(_reference[i], reading.colors[i]):
			return false
	return true


func _read_picture(canvas: Control) -> Dictionary:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var colors: Array[Color] = []
	for point: Vector2 in [FOCUS, EDGE, CLEAR, SPARK_ONLY, FRONT, SECOND]:
		colors.append(image.get_pixelv(Vector2i(transform * point)))
	var lettering := 0
	for y in range(-42, 5, 2):
		for x in range(-140, 141, 2):
			var ink := image.get_pixelv(Vector2i(transform * (CAPTION_POS + Vector2(x, y))))
			if minf(ink.r, minf(ink.g, ink.b)) > 0.73:
				lettering += 1
	return {"colors": colors, "lettering": lettering, "image": image}


func _picture_matches(reading: Dictionary, active: bool) -> bool:
	var glow := _over(SPARK, SMOKE, true)
	var expected := [glow, FEATHER, Color.TRANSPARENT, SPARK, _over(ASH, glow), GREEN]
	for i in expected.size():
		var child_color := _over(COLOR_WASH, expected[i])
		child_color.a *= CHILD_OPACITY
		var target := _over(child_color, BACK) if active else BACK
		if not _close(reading.colors[i], target):
			print("画素 %d が異なる %s / %s" % [i, reading.colors[i], target])
			return false
	return (int(reading.lettering) > 15) if active else int(reading.lettering) == 0


# W3Cのソース・オーバー式で、透過のある下地を含めて期待値を計算する。
func _over(source: Color, behind: Color, add := false) -> Color:
	var mix_color := Color(minf(source.r + behind.r, 1.0), minf(source.g + behind.g, 1.0),
		minf(source.b + behind.b, 1.0))
	var top := source.lerp(mix_color, behind.a) if add else source
	top.a = source.a
	return behind.blend(top)


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.035 and absf(a.g - b.g) < 0.035 and absf(a.b - b.b) < 0.035
