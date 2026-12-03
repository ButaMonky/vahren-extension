# 立ち絵と入れ子に合成方法を設定し、保存した作品を移して同じ画素になるか確かめる。
extends "res://tests/editor_cutscene_compositions.gd"

const ROOT_ALPHA := 0.65
const CHILD_ALPHA := 0.55

var _configured := false
var _authored_color := Color.TRANSPARENT


# 実際の戦略の演出画面で、2種類の帯を編集して保存する。
func _author(source: String) -> bool:
	if not await super._author(source):
		return false
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "旧作を読み直す"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[1].properties = {"opacity": CHILD_ALPHA}
	shot.tracks[1].mask = {"kind":"rectangle", "x":570.0, "y":100.0, "width":330.0, "height":650.0}
	var portrait := _track("visible_portrait", "portrait", 3.0, source.path_join("gold.png"),
		{"x": OUTSIDE.x, "y": OUTSIDE.y + 55.0, "scale": 10.0, "opacity": ROOT_ALPHA})
	var title_back: Dictionary = shot.tracks[0]
	# 下側の子の中で、背景と立ち絵を先に合成する。
	var event: Dictionary = doc.data.events[1]
	event.nodes.append(_node("blended_backdrop", {"duration":3.0, "tracks":[title_back, portrait]}))
	shot.tracks[0] = {"id":"backdrop", "kind":"composition", "start":0.0, "end":3.0,
		"shot_ref":{"event":"clips", "node":"blended_backdrop"}}
	var editor := Editor.new()
	editor.initial_data = doc.data
	root.add_child(editor)
	if not _press(editor, "イベントを作る"):
		editor.queue_free()
		return _check(false, "イベントの画面を開く")
	var events = editor.get_child(editor.get_child_count() - 1)
	var workbench: Control = events._shot
	events.select_event(1)
	workbench.select_track(0)
	_check(_set_blend(workbench, "乗算", "multiply"), "透明な子画面でも立ち絵に乗算を選べる")
	var node_index: int = event.nodes.size() - 1
	events.select_node(node_index)
	workbench.select_track(1)
	_check(_set_blend(workbench, "スクリーン", "screen"), "立ち絵の合成を選べる")
	events.select_event(0)
	workbench.select_track(1)
	var modes := ["通常", "加算", "乗算", "スクリーン"]
	var ids := ["normal", "add", "multiply", "screen"]
	for i in modes.size():
		workbench.seek(0.75)
		var selected := _set_blend(workbench, modes[i], ids[i])
		var actual := await _pixel(workbench._canvas, FOCUS)
		var expected := BACK.lerp(_mixed(GOLD, ids[i]), CHILD_ALPHA)
		_check(selected and _close(actual, expected), "入れ子の%sの画素 %s ／ %s" % [modes[i], actual, expected])
	_check(_set_blend(workbench, "加算", "add"), "移動先で再生する合成を保存する")
	_scrub(workbench._timeline, 2.3, 0.75)
	_configured = true
	_authored_color = await _pixel(workbench._canvas, FOCUS)
	var preview_ok := await _picture(workbench._canvas, true)
	_check(preview_ok, "加算・半透明・四角いマスクと立ち絵のスクリーンが編集画面に出る")
	var capture := OS.get_environment("VAHREN_BLEND_CAPTURE")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "合成方法を選ぶ実画面を保存する")
	_check(editor.doc.save(source.path_join(SOURCE)) == OK, "合成を付けた作品を保存する")
	editor.queue_free()
	await process_frame
	return preview_ok


# 同じポップアップの選択信号を通し、変更がタイムラインの帯に保存されるか確かめる。
func _set_blend(editor: Control, label: String, id: String) -> bool:
	if editor.find_child("StoryLayerBlend", true, false) == null:
		for button: Button in editor._fields.find_children("*", "Button", true, false):
			if button.text.contains("素材と時間"):
				button.pressed.emit()
				break
	var picker := editor.find_child("StoryLayerBlend", true, false) as OptionButton
	if picker == null:
		return false
	for i in picker.item_count:
		if picker.get_item_text(i) == label:
			picker.select(i)
			picker.item_selected.emit(i)
			return editor._current().get("blend", "normal") == id
	return false


# 移設先で、作品の戦略画面を先へ送り、巻き戻して再生する。
func _play_story() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var player := Player.new()
	player.project = _received
	layer.add_child(player)
	if _check(player.begin(_received.events[0], {}), "移設先の戦略イベントを始める"):
		player.set_process(false)
		var canvas: Control = player._canvas
		canvas.seek(0.75, true)
		_check(await _picture(canvas, true), "保存した合成が移設先の戦略イベントで一致する")
		canvas.seek(2.3)
		_check(await _picture(canvas, false, false), "帯の終了位置では合成済みの絵を残さない")
		canvas.seek(0.75)
		_check(await _picture(canvas, true), "巻き戻すと同じ画素へ戻る")
		await _measure(canvas)
	layer.queue_free()
	await process_frame


# 親テストの戦闘経路も、移設元の下見と同じ画素を確かめる。
func _picture(canvas: Control, grandchild: bool, child := true) -> bool:
	if not _configured:
		return await super._picture(canvas, grandchild, child)
	var inner := await _pixel(canvas, FOCUS)
	var clipped := await _pixel(canvas, SECOND)
	var portrait := await _pixel(canvas, OUTSIDE)
	var focus_expected := BACK.lerp(_mixed(GOLD, "add"), CHILD_ALPHA) if child else BACK
	if child and not _close(inner, _authored_color):
		print("NG画素: 合成の下見 %s ／ この画面 %s" % [_authored_color, inner])
	return _close(inner, focus_expected) and (not child or _close(inner, _authored_color)) \
		and _close(clipped, BACK) and _close(portrait, BACK.lerp(_mixed(GOLD, "screen"), ROOT_ALPHA))


# 画素期待値をシェーダーに依存せず求める。
func _mixed(front: Color, mode: String) -> Color:
	match mode:
		"add":
			return Color(minf(BACK.r + front.r, 1.0), minf(BACK.g + front.g, 1.0), minf(BACK.b + front.b, 1.0))
		"multiply":
			return Color(BACK.r * front.r, BACK.g * front.g, BACK.b * front.b)
		"screen":
			return Color(1.0 - (1.0 - BACK.r) * (1.0 - front.r),
				1.0 - (1.0 - BACK.g) * (1.0 - front.g), 1.0 - (1.0 - BACK.b) * (1.0 - front.b))
	return front


# 色を8ビット化した誤差と、表示位置が変わったときの補間の差を含める。
func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.035 and absf(a.g - b.g) < 0.035 and absf(a.b - b.b) < 0.035
