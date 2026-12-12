# 省略できる値のない古い演出を開き、編集した箇所だけを保存する。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const COLOR := Color("#3979b7")

var _passed := 0
var _failed := 0
var _edits := 0


# ノードの初期化後に、演出を実際の編集画面から開く。
func _initialize() -> void:
	call_deferred("_run")


# 古いシナリオと確認用の画像を試験専用のフォルダーに作る。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://legacy-cutscene-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var original := folder.path_join("original.json")
	var author := Author.new()
	author.data = Loader.load_json("res://data/strategy/city_workshop.json")
	author.data.events[0].nodes[0].shot = {"duration":3.0, "tracks":[
		{"kind":"background", "id":"back", "start":0.0, "end":3.0},
		{"kind":"audio", "id":"voice", "start":0.0, "end":3.0},
		{"kind":"portrait", "id":"actor", "start":0.0, "end":3.0},
		{"kind": "text", "id":"words", "start":0.0, "end":3.0},
	]}
	if _check(author.save(original) == OK and author.open(original) == OK, "省略された欄のある旧作品が仕様上有効"):
		await _exercise(author, folder, original)
	for leaf in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(leaf))
	DirAccess.remove_absolute(folder)
	print("古い演出の編集　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 読み取りだけでは文書を書き換えず、設定変更だけが保存されることを確かめる。
func _exercise(author: RefCounted, folder: String, original: String) -> void:
	var shot: Dictionary = author.data.events[0].nodes[0].shot
	var before: Dictionary = author.data.duplicate(true)
	before.events[0].nodes[0].shot.layer_order = "free"
	var bytes := FileAccess.get_file_as_bytes(original)
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edited.connect(func(): _edits += 1)
	work.edit_shot(shot)
	if not _check(_field(work._fields, work._row_title(work.channel, work._current())) != null,
			"旧形式を開くと項目が編集できる"):
		work.free()
		return
	await process_frame
	work.select_track(1)
	var wave = work._timeline._audio_waveform(work._current())
	_check(wave != null and wave.done and wave.message == "素材未選択",
		"素材未指定の音声帯を表示できる")
	_press(work._fields, "素材と時間")
	var sound := _field(work._fields, "素材ファイル") as LineEdit
	_check(sound != null and sound.text.is_empty(), "音声の未指定を空の欄で表示する")
	work.select_track(2)
	_choose(_field(work._fields, "項目") as OptionButton, "口の形")
	var mouth := work.find_child("PortraitMouthBaseValue", true, false) as OptionButton
	_check(mouth != null and mouth.get_item_text(mouth.selected) == "基本／解除", "立ち絵に素材がなくても口の選択欄を開ける")
	work._select_display(1)
	work._pick_timeline_key("mouth", 1.2, true)
	work._select_display(2)
	_check(work._frame_table.get_root().get_first_child() == null, "キーの省略を空の時間表として開く")
	work.seek(1.5)
	_check(_edits == 0 and author.data == before and FileAccess.get_file_as_bytes(original) == bytes,
		"開く・選ぶ・下見では重ね順の形式だけ補い、保存済みのファイルと未編集の状態を保つ")

	work.select_track(3)
	# テキストの本文はキーを打てない項目なので、右パネルの本文欄（TextBody）で編集する。
	var caption := work._fields.find_child("TextBody", true, false) as TextEdit
	if _check(caption != null and caption.text.is_empty(), "テキストを既定の空欄から編集できる"):
		caption.text = "古い作品の字幕"
		caption.text_changed.emit()
	_choose(_field(work._fields, "項目") as OptionButton, "不透明度")
	work.seek(1.25)
	var added := _press(work._fields, "再生位置にキーを足す")
	var key_value := _field(work._fields, "キーの値") as SpinBox
	if _check(added and key_value != null and is_equal_approx(key_value.value, 1.0), "キーのない字幕に初期値のキーを足す"):
		key_value.value = 0.5
	_check(work._frame_table.get_root().get_first_child() != null, "追加したキーが時間表にも出る")

	var art := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	art.fill(COLOR)
	var png := folder.path_join("background.png")
	_check(art.save_png(png) == OK, "下見の素材を作る")
	work.select_track(0)
	var asset := _field(work._fields, "素材ファイル") as LineEdit
	if _check(asset != null and asset.text.is_empty(), "素材の省略を空の欄から編集できる"):
		asset.text_changed.emit(png)
		work.seek(1.25)
		_check(await _visible_asset(work._canvas), "指定した画像を実際の下見に描く")
	var changed := folder.path_join("edited.json")
	var receiver := Author.new()
	if _check(_edits >= 4 and author.save(changed) == OK and receiver.open(changed) == OK, "編集した作品を保存して開き直せる"):
		var saved: Dictionary = receiver.data.events[0].nodes[0].shot
		var tracks: Array = saved.tracks
		var sample := Cuts.sample(saved, 1.25)
		_check(tracks[0].source == png and sample.texts[0].pose.text == "古い作品の字幕"
			and is_equal_approx(float(sample.texts[0].pose.opacity), 0.5),
			"素材・設定・キーが保存され、開き直した下見にも反映される")
		_check(tracks[1] == before.events[0].nodes[0].shot.tracks[1]
			and tracks[2] == before.events[0].nodes[0].shot.tracks[2],
			"編集しなかった帯は省略されたまま")
	work.free()
	await process_frame


# 同じ見出しの入力欄を実際の並びから探す。
func _field(parent: Node, caption: String) -> Node:
	for i in parent.get_child_count() - 1:
		var node := parent.get_child(i)
		if node is Label and node.text == caption:
			return parent.get_child(i + 1)
	return null


# 編集画面のボタンを見つけて押す。
func _press(parent: Node, caption: String) -> bool:
	for child in parent.get_children():
		if child is Button and child.text.ends_with(caption):
			child.pressed.emit()
			return true
	return false


# 選択欄から見えている項目を選ぶ。
func _choose(options: OptionButton, caption: String) -> void:
	if options != null:
		for i in options.item_count:
			if options.get_item_text(i) == caption:
				options.select(i)
				options.item_selected.emit(i)
				return


# 素材を指定した後、下見画面の位置でピクセルを読む。
func _visible_asset(canvas: Control) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var display: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var pixel := root.get_texture().get_image().get_pixelv(Vector2i(display * Vector2(720, 400)))
	return absf(pixel.r - COLOR.r) < 0.04 and absf(pixel.g - COLOR.g) < 0.04 and absf(pixel.b - COLOR.b) < 0.04


# 不一致だけを出力する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok
