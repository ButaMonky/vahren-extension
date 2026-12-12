# Photoshopのレイヤーを、演出のドロップから移設した章の下見まで照合する。
extends "res://tests/check_cutscene_psd_reader.gd"

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const PsdImport := preload("res://scripts/strategy/cutscene_psd_import.gd")

var _folder := ""
var _unsupported := false
var _cache_folders: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


# 実ファイルを通常の演出ドロップ処理に渡し、取り込み単位の履歴を確かめる。
func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://psd-drop-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var psd := _folder.path_join("レイヤー.psd")
	var psb := _folder.path_join("大きな形式.psb")
	var bad := _folder.path_join("未対応の合成.psd")
	var fixtures_ok := _write_fixture(psd, 1) and _write_fixture(psb, 2)
	_unsupported = true
	fixtures_ok = fixtures_ok and _write_fixture(bad, 1)
	_unsupported = false
	if not _check(fixtures_ok, "レイヤーを持つPSD・PSBと未対応のPSDを生成する"):
		_finish()
		return
	var source_hash := FileAccess.get_sha256(psd)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var empty := {"duration": 2.0, "tracks": []}
	editor.edit_shot(empty.duplicate(true))
	await process_frame
	if await _drop(editor, PackedStringArray([psb])):
		_verify_tracks(editor.shot, "PSB")
		_record_cache(editor.shot.tracks)
	editor.edit_shot(empty.duplicate(true))
	await process_frame
	var unchanged: Dictionary = editor.shot.duplicate(true)
	if await _drop(editor, PackedStringArray([psd, bad])):
		_check(editor.shot == unchanged, "扱えないPSDを混ぜても帯を途中まで追加しない")
	if await _drop(editor, PackedStringArray([psd])) and _verify_tracks(editor.shot, "PSD"):
		_record_cache(editor.shot.tracks)
		var imported: Dictionary = editor.shot.duplicate(true)
		_check(FileAccess.get_sha256(psd) == source_hash, "PSD原本を取り込みで書き換えない")
		_check(editor.undo_edit() and editor.shot.tracks.is_empty() and editor.redo_edit()
			and editor.shot == imported, "全レイヤーを1操作で取り消し、同じIDでやり直す")
		_verify_invalid_clip_model(imported)
		await _verify_nested_edit(editor)
		_animate(editor, 0, 12.0)
		_animate(editor, 1, -9.0)
		_verify_canvas(editor._canvas, editor.shot, "作者の下見")
		var edited: Dictionary = editor.shot.duplicate(true)
		if DisplayServer.get_name() != "headless":
			await _verify_rendered_alpha(edited)
		await _verify_portable(edited, psd)
	editor.queue_free()
	await process_frame
	_finish()


# ファイル順は奥から手前で、子グループのクリッピングはその中の土台を使う。
func _records() -> Array[Dictionary]:
	return [
		{"name": "Base", "compression": 0},
		{"name": "Clipped", "clipped": true, "compression": 1, "blend": "mul " if _unsupported else "norm"},
		{"name": "Hidden", "hidden": true, "compression": 2},
		{"name": "Group boundary", "section": 3},
		{"name": "Child base", "compression": 3},
		{"name": "Child clipped", "clipped": true},
		{"name": "Folder", "section": 2},
		{"name": "Foreground"},
	]


# 展開された各レイヤーは別の画像帯で、位置とクリッピング参照を保持する。
func _verify_tracks(shot: Dictionary, stage: String) -> bool:
	var tracks: Array = shot.tracks
	if not _check(Cuts.validate(shot).is_empty() and tracks.size() == 5,
			"%sを有効な5本の帯として展開する %s" % [stage, Cuts.validate(shot)]):
		return false
	var titles: Array = tracks.map(func(track: Dictionary) -> String: return track.get("name", ""))
	_check(titles == ["Base", "Clipped", "Hidden", "Folder", "Foreground"],
		"%sの奥行き順と名前を保存する" % stage)
	var base: Dictionary = tracks[0]
	var clipped: Dictionary = tracks[1]
	_check(base.kind == "portrait" and clipped.kind == "portrait" and clipped.get("clip_base") == base.id
		and not base.has("clip_base") and base.source != clipped.source,
		"%sのクリッピング先を編集可能な別の画像帯のIDで保持する" % stage)
	var lower := Image.load_from_file(base.source)
	var upper := Image.load_from_file(clipped.source)
	var position := (Cuts.STAGE_SIZE - Vector2(CANVAS_SIZE)) * 0.5 \
		+ Vector2(LAYER_RECT.position) + Vector2(2.0, 2.0)
	_check(lower != null and upper != null and lower.get_data() == PackedByteArray(PIXELS)
		and upper.get_data() == PackedByteArray(PIXELS)
		and Vector2(base.properties.x, base.properties.y).is_equal_approx(position),
		"%sで統合画像を使わず、元のRGBAとPSDに対する位置を保つ" % stage)
	_check(float(tracks[2].get("properties", {}).get("opacity", -1.0)) == 0.0,
		"%sで非表示レイヤーを残し、初期不透明度を0にする" % stage)
	var group: Dictionary = tracks[3]
	var children: Array = group.get("shot", {}).get("tracks", [])
	return _check(group.kind == Cuts.COMPOSITION and children.size() == 2
		and children[0].get("name") == "Child base" and children[1].get("name") == "Child clipped"
		and children[1].get("clip_base") == children[0].id and not group.has("clip_base"),
		"%sで入れ子の帯とその内部のクリッピング先を保つ" % stage)


# 元のIDとの関係は、位置の空きや別の画像を補っても自動で付け替えない。
func _verify_invalid_clip_model(shot: Dictionary) -> void:
	var orphan := shot.duplicate(true)
	var removed: Dictionary = orphan.tracks.pop_front()
	_check(not Cuts.clipping_problem(orphan).is_empty(), "土台を削除したクリッピング帯を検査で拒む")
	removed.id = "replacement_with_new_id"
	orphan.tracks.push_front(removed)
	_check(not Cuts.clipping_problem(orphan).is_empty(),
		"同じ段に別IDの画像を置いても、元のクリッピング先の代わりにしない")
	var wrong_order := shot.duplicate(true)
	wrong_order.tracks[0].layer = shot.tracks[1].layer
	wrong_order.tracks[1].layer = shot.tracks[0].layer
	_check(not Cuts.clipping_problem(wrong_order).is_empty(),
		"クリッピングする帯が土台より奥に来る描画順を拒む")


# 子の編集を閉じたときの取り消しと、親の履歴に一度だけ載る確定を確かめる。
func _verify_nested_edit(editor: Control) -> void:
	var before: Dictionary = editor.shot.duplicate(true)
	var original: Dictionary = before.tracks[3].shot.tracks[0]
	if await _edit_group(editor, false):
		_check(editor.shot == before, "入れ子の編集をキャンセルすると親の場面に反映しない")
	if not await _edit_group(editor, true):
		return
	var after: Dictionary = editor.shot.duplicate(true)
	var children: Array = after.tracks[3].shot.tracks
	var keys: Array = children[0].get("keys", {}).get("x", [])
	_check(keys.size() == 2 and is_equal_approx(float(keys[1][1]), float(original.properties.x) + 5.0)
		and children[1].get("clip_base") == children[0].id and after.tracks[0] == before.tracks[0],
		"確定は子の土台のキーだけを更新し、クリッピング参照を保つ")
	_check(editor.undo_edit() and editor.shot == before and editor.redo_edit() and editor.shot == after,
		"子編集の確定を親の履歴で一度だけ取り消し、やり直す")


# 帯の設定の「シーンを開く…」から、既存の位置欄が使える編集画面へ進む。
func _edit_group(editor: Control, apply: bool) -> bool:
	editor.select_track(3)
	var open_button := editor.find_child("StoryCompositionOpen", true, false) as Button
	if not _check(open_button != null, "シーン帯の設定から子を開く"):
		return false
	open_button.pressed.emit()
	await process_frame
	await process_frame
	var dialog := editor.find_child("StoryCompositionEdit", true, false) as ConfirmationDialog
	if not _check(dialog != null, "子専用の編集画面が出る"):
		return false
	var child := dialog.find_child("StoryCompositionWorkbench", true, false) as Workbench
	if not _check(child != null and child.shot.tracks.size() == 2, "子の編集画面に元の2本の帯が並ぶ"):
		dialog.canceled.emit()
		return false
	var parent_before: Dictionary = editor.shot.duplicate(true)
	_animate(child, 0, 5.0)
	_check(editor.shot == parent_before, "子の編集中は親の場面を変更しない")
	if apply:
		dialog.confirmed.emit()
	else:
		dialog.canceled.emit()
	await process_frame
	return true


# 既存の位置欄とキー追加を通って、別々の帯へ異なる移動を入れる。
func _animate(editor: Control, index: int, delta: float) -> void:
	editor.select_track(index)
	var track: Dictionary = editor.shot.tracks[index]
	var start := float(track.properties.x)
	editor.seek(0.0)
	editor._add_property_row_key("x")
	editor.seek(1.0)
	editor._add_property_row_key("x")
	editor._edit_property_row(start + delta, track.id, "x")
	var keys: Array = editor.shot.tracks[index].get("keys", {}).get("x", [])
	_check(keys.size() == 2 and is_equal_approx(float(keys[0][1]), start)
		and is_equal_approx(float(keys[1][1]), start + delta),
		"位置欄で%sの帯だけに別の移動キーを設定する" % track.get("name", ""))


# 同じ帯が時刻に応じて個別に動き、通常の描画側で土台を使うことを確かめる。
func _verify_canvas(canvas: Control, shot: Dictionary, stage: String) -> void:
	var base: Dictionary = shot.tracks[0]
	var clipped: Dictionary = shot.tracks[1]
	canvas.seek(0.0)
	var initial_base := _frame(canvas, base.id)
	var initial_clip := _frame(canvas, clipped.id)
	canvas.seek(1.0)
	var later_base := _frame(canvas, base.id)
	var later_clip := _frame(canvas, clipped.id)
	if not _check(not initial_base.is_empty() and not initial_clip.is_empty()
			and not later_base.is_empty() and not later_clip.is_empty(), "%sで同じ画像帯を選ぶ" % stage):
		return
	_check(is_equal_approx(float(later_base.pose.x) - float(initial_base.pose.x), 12.0)
		and is_equal_approx(float(later_clip.pose.x) - float(initial_clip.pose.x), -9.0),
		"%sで土台とクリッピングする帯が別々に動く" % stage)
	_check(later_clip.get("clip_base", later_clip.get("track", {}).get("clip_base", "")) == base.id
		and canvas._clip_groups.has(base.id), "%sで通常の描画が同じ土台を参照する" % stage)


# 現在の下見・章再生で使われている個々の画像帯を取り出す。
func _frame(canvas: Control, id: String) -> Dictionary:
	for frame: Dictionary in canvas._pose.get("portraits", []):
		if frame.id == id:
			return frame
	return {}


# 描画可能な環境では背景が透過した面で、半透明の土台のアルファを直接照合する。
func _verify_rendered_alpha(document: Dictionary) -> void:
	var shot := document.duplicate(true)
	for index in shot.tracks.size():
		var track: Dictionary = shot.tracks[index]
		track.keys = {}
		track.properties.x = 63.0 if index == 1 else 64.0
		track.properties.y = 64.0
		if index > 1:
			track.properties.opacity = 0.0
	var viewport := SubViewport.new()
	viewport.size = Vector2i(Cuts.STAGE_SIZE)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas := Canvas.new()
	canvas._inside_composition = true
	viewport.add_child(canvas)
	canvas.size = Cuts.STAGE_SIZE
	var pixels := await _draw_pixels(canvas, viewport, shot)
	if _check(pixels != null and not pixels.is_empty(), "実際のクリッピング描画の画素を取得する"):
		var outside := pixels.get_pixel(62, 62)
		var half := pixels.get_pixel(63, 62)
		_check(outside.a < 0.04 and absf(half.a - 128.0 / 255.0) < 0.06,
			"クリッピングは土台の透明部分に描かず、半透明のアルファを1回だけ使う")
		shot.tracks[4].properties.merge({"x": 63.0, "y": 63.0, "opacity": 1.0}, true)
		var front := (await _draw_pixels(canvas, viewport, shot)).get_pixel(63, 62)
		_check(front.a > half.a + 0.2 and front.r < half.r - 0.1,
			"無関係な前景の帯はクリッピングされず、合成グループより手前に描く")
		shot.tracks[4].properties.opacity = 0.0
		shot.tracks[0].properties.x = 74.0
		var moved_base := await _draw_pixels(canvas, viewport, shot)
		var bare := moved_base.get_pixel(73, 62)
		shot.tracks[1].properties.x = 73.0
		var together := (await _draw_pixels(canvas, viewport, shot)).get_pixel(73, 62)
		_check(moved_base.get_pixel(63, 62).a < 0.04 and absf(bare.a - together.a) < 0.06
			and together.r > bare.r + 0.2,
			"土台を動かすと元の場所のクリップが消え、上の帯を動かすと新しい位置だけに描く")
		shot.tracks[0].properties.opacity = 0.0
		var hidden_base := (await _draw_pixels(canvas, viewport, shot)).get_pixel(73, 62)
		shot.tracks[0].properties.opacity = 1.0
		shot.tracks[0].end = 0.5
		var ended_base := (await _draw_pixels(canvas, viewport, shot, 1.0)).get_pixel(73, 62)
		_check(hidden_base.a < 0.04 and ended_base.a < 0.04,
			"見えない土台や終了した土台に結び付く帯を単独では描かない")
	viewport.queue_free()


# 変更後の描画を待ち、GPUが作ったRGBA画像を取り出す。
func _draw_pixels(canvas: Control, viewport: SubViewport, document: Dictionary, at := 0.0) -> Image:
	canvas.present(document)
	canvas.seek(at)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


# 元のPSDと生成キャッシュなしで、配布先を厳格に読み直し、章を通常の画面で再生する。
func _verify_portable(shot: Dictionary, psd: String) -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "editable_psd", "name": "PSDの章", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "完"}]}]
	data.intro_events = {"blue": "editable_psd"}
	var saved := _folder.path_join("作品.json")
	var exported := _folder.path_join("同梱")
	var moved := _folder.path_join("移設")
	var doc := Document.new()
	doc.begin_trial_edit(data, {})
	var received := Document.new()
	if not _check(doc.save(saved) == OK and received.open(saved) == OK and received.export_portable(exported) == OK,
			"通常の保存と厳格な再読込を通り、PSDから生成した画像を同梱する " + doc.problem + received.problem):
		return
	var original_png: String = shot.tracks[0].source
	var original_hash := FileAccess.get_sha256(original_png)
	for cache in _cache_folders:
		PsdImport.discard(cache)
	_cache_folders.clear()
	if not _check(DirAccess.rename_absolute(psd, psd + ".offline") == OK
			and DirAccess.rename_absolute(exported, moved) == OK and not FileAccess.file_exists(original_png),
			"元のPSDと生成キャッシュを使わず、配布フォルダーを移設する"):
		return
	if not _check(received.open(moved.path_join(Document.Assets.FILE_NAME)) == OK,
			"移設した同梱作品を厳格に開く " + received.problem):
		return
	var chapter: Dictionary = received.data.events[0]
	var relocated: Dictionary = chapter.nodes[0].shot
	var source: String = relocated.tracks[0].source
	_check(source.begins_with(moved + "/") and FileAccess.get_sha256(source) == original_hash
		and relocated.tracks[1].clip_base == relocated.tracks[0].id,
		"移設先で同じPNGの内容とクリッピング参照を保つ")
	var game := Player.new()
	game.project = received.data
	root.add_child(game)
	if _check(game.begin(chapter, {}) and game._shot_active, "通常の戦略イベントで移設した章を始める"):
		game.set_process(false)
		_verify_canvas(game._canvas, relocated, "移設先の章再生")
	game.queue_free()
	await process_frame


# 変換はワーカーに任せるので、帯が反映されるまでフレームを進める。
func _drop(editor: Control, paths: PackedStringArray) -> bool:
	editor._import_dropped_media(paths)
	var deadline := Time.get_ticks_msec() + 10000
	while editor._media_import_thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(editor._media_import_thread == null, "PSDのドロップ処理が終了する")


# 試験で取り込んだ画像があるフォルダーだけを控える。
func _record_cache(tracks: Array) -> void:
	for track: Dictionary in tracks:
		if track.kind == Cuts.COMPOSITION:
			_record_cache(track.shot.tracks)
		elif track.kind == "portrait":
			var directory := String(track.source).get_base_dir()
			if directory not in _cache_folders:
				_cache_folders.append(directory)


# 試験で作ったPSDの変換素材を片付け、比較の件数を残す。
func _finish() -> void:
	for cache in _cache_folders:
		PsdImport.discard(cache)
	print("PSDの帯展開　成功 %d、失敗 %d" % [_ok, _failed])
	quit(int(_failed != 0))
