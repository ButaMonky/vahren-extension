# 通常のイベント編集窓が受けた画像を、そのまま持ち運んで実際の章で再生する。
extends "res://tests/check_battle_cutscene.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://cutscene-drop-%d" % Time.get_ticks_usec())
	var source := folder.path_join("作品")
	var assets := folder.path_join("絵")
	DirAccess.make_dir_recursive_absolute(source)
	DirAccess.make_dir_recursive_absolute(assets)
	if _make_source(source):
		await _exercise(folder, source, assets)
	_remove(folder)
	print("演出の画像ドロップ　成功 %d、失敗 %d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


func _exercise(folder: String, source: String, assets: String) -> void:
	var red := assets.path_join("灯10.png")
	var green := assets.path_join("灯2.png")
	for file: String in [red, green]:
		var width := 64 if file == red else 24
		var image := Image.create_empty(width, width, false, Image.FORMAT_RGBA8)
		image.fill(Color.RED if file == red else Color.GREEN)
		_check(image.save_png(file) == OK, "試験用の絵を用意する")
	var broken := folder.path_join("破損.png")
	var bad := FileAccess.open(broken, FileAccess.WRITE)
	bad.store_line("画像ではない")
	bad.close()
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "元の場面を読み込む"):
		return
	for track: Dictionary in doc.data.events[0].nodes[0].shot.tracks:
		if not String(track.get("source", "")).is_empty():
			track.source = source.path_join(track.source)
	var map := Editor.new()
	map.initial_data = doc.data
	root.add_child(map)
	var events := map._open_events("chapter", "opening")
	var cut = events._shot
	await process_frame
	await process_frame
	var before: Array = cut.shot.tracks.duplicate(true)
	var actor_index := before.find_custom(func(t: Dictionary): return t.id == "actor")
	cut.select_track(actor_index)
	cut.seek(0.5)
	await _point_at(cut._canvas)
	cut._open_scene_motion()
	await process_frame
	var child := cut.find_child("StoryMotionEditorWindow", true, false) as Window
	if _check(child != null and child.visible, "動きの編集を子窓で開く"):
		if DisplayServer.get_name() != "headless":
			_check(not child.is_embedded(), "エクスプローラーのドロップを受け取れる独立窓")
		child.files_dropped.emit(PackedStringArray([red]))
		root.files_dropped.emit(PackedStringArray([red]))
		_check(cut.shot.tracks == before and not cut.can_undo_edit(), "子窓の編集中は親の帯や履歴に追加しない")
		cut._close_scene_motion(child)
	await process_frame
	events.select_node(1)
	root.files_dropped.emit(PackedStringArray([red]))
	events.select_node(0)
	_check(cut.shot.tracks == before, "演出以外の場面では追加しない")
	await _point_at(cut._canvas)
	root.files_dropped.emit(PackedStringArray([green, broken]))
	root.files_dropped.emit(PackedStringArray([source.path_join(SOURCE)]))
	_check(cut.shot.tracks == before and not cut.can_undo_edit(), "誤った素材や対象外のファイルで部分追加しない")
	root.files_dropped.emit(PackedStringArray([red, assets, red]))
	var tracks: Array = cut.shot.tracks
	if not _check(tracks.size() == before.size() + 2, "複数ファイルとフォルダーの重複を除いた二つの帯"):
		map.queue_free()
		await process_frame
		return
	var a: Dictionary = tracks[-2]
	var b: Dictionary = tracks[-1]
	_check(a.kind == "portrait" and b.kind == "portrait" and a.id != b.id and
			ProjectSettings.globalize_path(a.source) == red and ProjectSettings.globalize_path(b.source) == green,
			"指定順の各PNGを独立した立ち絵として参照する")
	_check(a.start == 0.0 and b.start == 0.0 and a.end == 2.0 and b.end == 2.0 and
			cut.selected == tracks.size() - 1, "場面の長さにそろえて末尾の帯を選ぶ")
	var imported: Array = tracks.duplicate(true)
	_check(cut.get_edit_history().position == 1 and cut.undo_edit() and cut.shot.tracks == before,
			"一度の取り消しで追加前に戻る")
	_check(cut.redo_edit() and cut.shot.tracks == imported, "一度のやり直しで順番・IDも含めて戻る")
	var saved := folder.path_join("編集後.json")
	var reopened := Editor.Document.new()
	if _check(map.doc.save(saved) == OK and reopened.open(saved) == OK, "編集した作品を保存して開き直す"):
		await _portable_playback(reopened, folder, assets)
	map.queue_free()
	await process_frame


func _point_at(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	if DisplayServer.get_name() == "headless":
		# 画面なしではOSのポインターが原点固定なので、編集面をそこへ合わせる。
		root.canvas_transform = Transform2D(0.0, -point)
		point = Vector2.ZERO
	else:
		root.warp_mouse(point)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame


func _portable_playback(doc, folder: String, assets: String) -> void:
	var outgoing := folder.path_join("書き出し")
	var received := folder.path_join("別の場所")
	if not _check(doc.export_portable(outgoing) == OK, "素材付きで書き出す　" + doc.problem):
		return
	var moved := DirAccess.rename_absolute(outgoing, received)
	var disabled := DirAccess.rename_absolute(assets, folder.path_join("元の素材を外す"))
	var loaded := Editor.Document.new()
	if not _check(moved == OK and disabled == OK and loaded.open(received.path_join(SCENARIO)) == OK,
			"元画像を参照できない場所に移した作品を開く"):
		return
	var event: Dictionary = loaded.data.events[0]
	var tracks: Array = event.nodes[0].shot.tracks
	for index in [-2, -1]:
		var path := ProjectSettings.globalize_path(tracks[index].source)
		_check(path.begins_with(received + "/") and FileAccess.file_exists(path), "移動先に絵が同梱されている")
	var player := Player.new()
	player.project = loaded.data
	root.add_child(player)
	_check(player.begin(event, {}) and player._shot_active, "移した章の実際の再生画面を開く")
	player.set_process(false)
	player._canvas.seek(0.5)
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var frame: Transform2D = root.get_final_transform() * player._canvas.get_global_transform_with_canvas() * player._canvas._stage_view()
		var outer := image.get_pixelv(Vector2i(frame * Vector2(1090, 790)))
		var inner := image.get_pixelv(Vector2i(frame * Vector2(960, 850)))
		_check(outer.r > 0.9 and outer.g < 0.1 and inner.g > 0.9 and inner.r < 0.1,
				"実画面の外側に先の赤い絵、内側に後から重ねた緑の絵が見える")
	player.queue_free()
	await process_frame
