# 作品に発光を足し、持ち運んだ地図の両画面と通常戦闘で波と光を確かめる。
extends "res://tests/editor_cutscene_distortion.gd"


# 編集画面の項目から発光の帯を追加し、時間で変わる強さを保存する。
func _make_source(folder: String) -> bool:
	if not super._make_source(folder):
		return false
	var path := folder.path_join(SOURCE)
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "波を保存した作品を発光の編集に使う"):
		return false
	var editor := Editor.new()
	editor.initial_data = doc.data
	root.add_child(editor)
	if not _check(_press(editor, "イベントを作る"), "発光の編集画面を開く"):
		editor.free()
		return false
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	var bench = events._shot
	bench.seek(0.0)
	var picker: OptionButton = bench.find_child("StoryTrackKind", true, false)
	for i in picker.item_count:
		if picker.get_item_metadata(i) == Model.REGION_GLOW:
			picker.select(i)
			break
	var add: Button = bench.find_child("StoryTrackAdd", true, false)
	add.pressed.emit()
	var strength: SpinBox = bench.find_child("GlowBase_strength", true, false)
	if not _check(strength != null, "発光を追加すると強さを入力できる"):
		editor.free()
		return false
	strength.value = 30.0
	var width: SpinBox = bench.find_child("GlowWidth", true, false)
	var show: CheckButton = bench.find_child("GlowShowBounds", true, false)
	width.value = 520.0
	show.button_pressed = true
	_check(bench.find_child("StoryMaskPreviewBounds", true, false).visible, "範囲の枠を下見に表示する")
	var shot: Dictionary = editor.doc.data.events[0].nodes[0].shot
	var glow: Dictionary = shot.tracks[-1]
	_check(is_equal_approx(float(glow.region.width), 520.0), "発光の範囲を数値で変える")
	bench.seek(0.0)
	var at_start := _press(bench, "再生位置にキーを足す")
	bench.seek(0.5)
	var at_peak := _press(bench, "再生位置にキーを足す")
	var key_value: SpinBox = bench.find_child("GlowKey_strength", true, false)
	if not _check(at_start and at_peak and key_value != null, "強さを2時点のキーとして編集できる"):
		editor.free()
		return false
	key_value.value = 220.0
	_check(_strength(shot, 0.0) == 30.0 and _strength(shot, 0.5) == 220.0,
		"再生線を動かすと発光の強さが変わる")
	var saved := _check(editor.doc.save(path) == OK and doc.open(path) == OK
		and _strength(doc.data.events[0].nodes[0].shot, 0.5) == 220.0, "発光とキーを保存し開き直す")
	editor.free()
	return saved


# 発光と波を同じ台本から所定の時刻に読み、戦略と戦闘で共用する。
func _strength(shot: Dictionary, seconds: float) -> float:
	var regions: Array = Model.sample(shot, seconds).glow_regions
	return float(regions[0].pose.strength) if not regions.is_empty() else -1.0


# 両画面の共通下見と実戦へ、保存した強さが届いたことを確かめる。
func _matches(view, time: float) -> bool:
	if not super._matches(view, time):
		return false
	var regions: Array = view._cutscene._pose.glow_regions
	return not regions.is_empty() and is_equal_approx(float(regions[0].pose.strength), 220.0) \
		and _active_glow(view._cutscene)


# 発光中は、その手前を描く画面で波が反映されていることも確かめる。
func _active_wave(canvas: Control) -> bool:
	var source: SubViewport = canvas.get("_glow_scene")
	return super._active_wave(source.get_child(0) if source != null else canvas)


# 時刻から得た値だけでなく、実際の画面コピーと描画を調べる。
func _active_glow(canvas: Control) -> bool:
	var patches: Array = canvas.get("_glows")
	return not patches.is_empty() and patches[0].copy.copy_mode == BackBufferCopy.COPY_MODE_RECT \
		and patches[0].display.visible


# 収録した見本の2場面目で発光を再生し、表示した画面を残す。
func _battle(path: String) -> void:
	await super._battle(path)
	var data: Dictionary = current_scene.get("_workshop_scenario")
	if not _check(not data.is_empty(), "戦略の見本を開いた状態で発光を下見する"):
		return
	var player := Playback.new()
	player.project = data
	root.add_child(player)
	if _check(player.begin(data.events[0], {}), "戦略で発光の見本を再生する"):
		_press(player, "次へ")
		player.set_process(false)
		player._canvas.seek(1.45)
		var region: Array = player._canvas._pose.glow_regions
		_check(player.flow.current_id == "approach" and not region.is_empty()
			and float(region[0].pose.strength) > 200.0 and _active_glow(player._canvas),
			"見本の2場面目で門の明かりが光る")
		var capture := OS.get_environment("VAHREN_GLOW_CAPTURE")
		if not capture.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "発光の見本画面を記録する")
	player.queue_free()
	await process_frame
