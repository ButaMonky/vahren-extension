# コマの不均等な長さと名前付き区間を、制作から移設した戦略・通常戦闘まで確かめる。
extends "res://tests/editor_cutscene_particle_spaces.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const FRAME_KIND := "frame_clip"
const WORLD := "見本棚"
const SEQ := "sequence_test"
const SHEET := "sheet_test"
const CLIP0 := Vector2(480, 720)
const CLIP1 := Vector2(1380, 720)
const FIRST := 0.25
const SECOND := 0.6
const CUT := 0.53
const TAG := "後半"
const NEW_MAP := "コマの試験戦場.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_environment("VAHREN_CUTSCENE_FRAME_FIXTURE")
	if folder.is_empty():
		folder = ProjectSettings.globalize_path("user://cutscene-frames-%d" % Time.get_ticks_usec())
	else:
		folder = ProjectSettings.globalize_path(folder).replace("\\", "/").simplify_path()
		var temp := OS.get_environment("TEMP").replace("\\", "/").simplify_path()
		if folder.get_base_dir() != temp or not folder.get_file().begins_with("vahren-540-relocated-"):
			_check(false, "移設先にはTEMP内のvahren-540-relocated-で始まる専用フォルダーを指定する")
			quit(1)
			return
	var phase := OS.get_environment("VAHREN_CUTSCENE_FRAME_PHASE")
	if phase != "read":
		var source := folder.path_join("source")
		var library := source.path_join("library")
		DirAccess.make_dir_recursive_absolute(source)
		if _make_source(source) and _make_library(library, [Color.RED, Color.LIME, Color.BLUE]) \
				and await _author_frames(library, source):
			var map := await _import_frames(folder, source)
			if not map.is_empty():
				_export_box(folder, source, map)
	if phase != "write" and _fails == 0:
		# 受け取り側では、書き出しに使った地図画面のカメラを引き継がない。
		if current_scene != null:
			unload_current_scene()
			await process_frame
		await _play_box(folder)
	if phase != "write":
		_remove(folder)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	print("演出のコマ送り　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _make_library(library: String, colors: Array) -> bool:
	var world := library.path_join(WORLD)
	DirAccess.make_dir_recursive_absolute(world.path_join("anims"))
	var files := []
	var sheet := Image.create_empty(144, 52, false, Image.FORMAT_RGBA8)
	for i in colors.size():
		var image := Image.create_empty(48, 52, false, Image.FORMAT_RGBA8)
		var bounds := Rect2i(Vector2i.ZERO, image.get_size())
		image.fill_rect(Rect2i(12, 8, 26, 26), colors[i])
		var file := "anims/コマ%d.png" % i
		if image.save_png(world.path_join(file)) != OK:
			return _check(false, "連番画像を作る")
		sheet.blit_rect(image, bounds, Vector2i(i * 48, 0))
		files.append(file)
	var sheet_path := "anims/一列.png"
	if sheet.save_png(world.path_join(sheet_path)) != OK:
		return _check(false, "シート画像を作る")
	var shared := {"frames": 3, "fps": 12, "durations_ms": [80, 190, 470], "tags": {TAG:[1, 2]}, "foot":[18, 40]}
	var seq := shared.duplicate(true)
	seq.merge({"name":"連番の光", "sequence":files})
	var atlas := shared.duplicate(true)
	atlas.merge({"name":"一列の光", "image":sheet_path})
	var book := FileAccess.open(world.path_join("library.json"), FileAccess.WRITE)
	if book == null:
		return _check(false, "素材台帳を作る")
	book.store_string(JSON.stringify({"anims":{SEQ:seq, SHEET:atlas}}))
	book.close()
	return _check(true, "80、190、470msと名前付き区間を登録した素材台帳を作る")


func _author_frames(library: String, source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "作品の演出を開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks.clear()
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot(shot)
	var kinds := work.find_child("StoryTrackKind", true, false) as OptionButton
	var add := work.find_child("StoryTrackAdd", true, false) as Button
	if not _check(_choose_metadata(kinds, FRAME_KIND), "帯を足す一覧から「コマ送りの絵」を選ぶ"):
		work.queue_free()
		await process_frame
		return false
	work.set("frame_library_root", library)
	for i in 2:
		add.pressed.emit()
		var material := work.find_child("StoryFrameClipAsset", true, false) as OptionButton
		if not _check(_choose_metadata(material, [WORLD, SEQ if i == 0 else SHEET]), "素材名でPNGを選ぶ"):
			work.queue_free()
			await process_frame
			return false
		var clip := work.find_child("StoryFrameClipTag", true, false) as OptionButton
		if not _check(_choose_metadata(clip, TAG), "2〜3番目の名前付き区間を選ぶ"):
			work.queue_free()
			await process_frame
			return false
		var start := work.find_child("StoryTrackStart", true, false) as SpinBox
		start.value = 0.2
		work._current().properties.merge({"x":CLIP0.x if i == 0 else CLIP1.x, "y":CLIP0.y, "scale":6.0}, true)
		work._changed("配置")
	work.select_track(0)
	work.seek(0.2)
	_press(work._fields, "再生位置にキーを足す")
	work.seek(1.5)
	_press(work._fields, "再生位置にキーを足す")
	shot.tracks[0].keys.x[0] = [0.0, CLIP0.x, "in"]
	shot.tracks[0].keys.x[1] = [1.3, CLIP0.x + 130.0]
	work._changed("横位置のイージング")
	await process_frame
	_drag_to(work._timeline, 0.21, FIRST)
	if not _check(is_equal_approx(work.time, FIRST) and _frame_indexes(work._canvas, 1), "両形式の緑のコマをドラッグで出す"):
		work.queue_free()
		await process_frame
		return false
	var first := await _pixels()
	_drag_to(work._timeline, FIRST, SECOND)
	_check(is_equal_approx(work.time, SECOND) and _frame_indexes(work._canvas, 2), "両形式の青のコマへ進む")
	var posed_x: float = work._canvas._pose.portraits[0].pose.x
	_check(posed_x > CLIP0.x and posed_x < CLIP0.x + 40.0, "横位置は設定したイーズインで移動する")
	var second := await _pixels()
	_check(_frames_at(work._canvas, 0.38999, 1) and _frames_at(work._canvas, 0.39, 2)
		and _frames_at(work._canvas, 0.86, 1), "190msの境目で次へ進み、470msの後に区間の頭へ戻る")
	_drag_to(work._timeline, SECOND, FIRST)
	_check(is_equal_approx(work.time, FIRST) and _frame_indexes(work._canvas, 1), "巻き戻すと同じコマに戻る")
	if _headed():
		var again := await _pixels()
		_check(_colors(work._canvas, first, Color.LIME) and _colors(work._canvas, again, Color.LIME),
			"戻した時刻に緑の画素が同じ位置に出る")
		work.seek(SECOND)
		_check(_colors(work._canvas, second, Color.BLUE), "キーで動かした先の位置に青の画素が出る")
		var capture := OS.get_environment("VAHREN_CUTSCENE_FRAME_CAPTURE")
		if not capture.is_empty():
			_check(second.save_png(capture) == OK, "制作画面の画像を残す")
	work.select_track(0)
	if not work._settings_open:
		_open_settings(work)
	var interval := work.find_child("StoryFrameClipTag", true, false) as OptionButton
	_check(_choose_metadata(interval, "") and work.undo_edit() and work._current().frame_tag == TAG,
		"区間の変更を一回で取り消す")
	work.seek(CUT)
	var split := work.find_child("StoryTrackSplit", true, false) as Button
	split.pressed.emit()
	_check(shot.tracks.size() == 3 and _frames_at(work._canvas, CUT - 0.001, 2)
		and _frames_at(work._canvas, CUT, 2), "分割をまたいでも途中の青を続ける")
	_check(Cuts.validate(shot).is_empty() and shot.tracks[1].frame_clip.durations_ms == [80.0, 190.0, 470.0],
		"位置と分割の変更は各コマの長さを変えない")
	var saved := doc.save(source.path_join(SOURCE)) == OK
	work.queue_free()
	await process_frame
	var reopened := Editor.Document.new()
	return _check(saved and reopened.open(source.path_join(SOURCE)) == OK
		and reopened.data.events[0].nodes[0].shot.tracks == JSON.parse_string(JSON.stringify(shot.tracks)), "区間・キー・分割・素材を保存して開き直す")


func _choose_metadata(pick: OptionButton, wanted: Variant) -> bool:
	if pick == null:
		return false
	for i in pick.item_count:
		if pick.get_item_metadata(i) == wanted:
			pick.select(i)
			pick.item_selected.emit(i)
			return true
	return false


func _drag_to(line: Control, from: float, target: float) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(line.pixel(from), 10.0)
	line._gui_input(click)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(line.pixel(target), 10.0)
	line._gui_input(drag)
	click.position = drag.position
	click.pressed = false
	line._gui_input(click)


func _frames_at(canvas: Control, at: float, expected: int) -> bool:
	canvas.seek(at)
	return _frame_indexes(canvas, expected)


func _frame_indexes(canvas: Control, expected: int) -> bool:
	if canvas._pose.portraits.size() != 2:
		return false
	for frame: Dictionary in canvas._pose.portraits:
		if canvas._frame_clip_art(frame).get("index", -1) != expected:
			return false
	return true


func _colors(canvas: Control, screen: Image, expected: Color) -> bool:
	if not _headed():
		return true
	for frame: Dictionary in canvas._pose.portraits:
		var p: Dictionary = frame.pose
		var point := _stage_at(canvas, Vector2(p.x + 6.0, p.y - 120.0))
		if not _at(screen, point).is_equal_approx(expected):
			return false
	return true


func _import_frames(folder: String, source: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var ed := current_scene
	ed.new_tab(24, 18)
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(0.0)
	var menu: PopupMenu = tool._add_track.get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(i))
			break
	if not _check(_press(tool._props, "演出を読み込む…"), "マップギミックへ演出を読み込む"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var choice := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(choice != null, "保存した演出を選ぶ"):
		return ""
	choice.confirmed.emit()
	await process_frame
	var map := folder.path_join(NEW_MAP)
	return map if _check(ed._export_map(map), "演出を含むゲーム用地図を書き出す") else ""


func _export_box(folder: String, source: String, map: String) -> void:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "作者の作品を開く"):
		return
	doc.get_base("workshop_city").maps.default = map
	var out := folder.path_join("original")
	if not _check(doc.export_portable(out) == OK, "戦略と戦闘のPNGを一緒に書き出す：" + doc.problem):
		return
	_check(DirAccess.rename_absolute(out, folder.path_join("received")) == OK
		and DirAccess.rename_absolute(source, folder.path_join("offline")) == OK
		and DirAccess.rename_absolute(map, folder.path_join("old-map.json")) == OK,
		"作品を移す前の地図と素材台帳を参照できない場所へ外す")


func _play_box(folder: String) -> void:
	var path := folder.path_join("received").path_join(SCENARIO)
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "移設先の作品を開く：" + doc.problem):
		return
	if OS.has_environment("VAHREN_CUTSCENE_FRAME_COLLISION"):
		var collision := Cuts.FrameClip.Library.load_anim(SEQ)
		_check(not collision.is_empty() and collision._img.get_pixel(16, 12).is_equal_approx(Color.YELLOW),
			"受け取り側に同じIDで別の色の素材がある")
	var clip: Dictionary = doc.data.events[0].nodes[0].shot.tracks[0].frame_clip
	var png: String = clip.images[1].source
	_check(png.begins_with(path.get_base_dir()) and FileAccess.file_exists(png), "元の台帳を探さず同梱PNGを開く")
	if _check(DirAccess.rename_absolute(png, png + ".off") == OK, "欠落の状態を作る"):
		var broken := Editor.Document.new()
		_check(broken.open(path) != OK and broken.problem.contains(CUT_TITLE)
			and broken.problem.contains("帯") and broken.problem.contains("連番の光"), "通常の作品読込でも欠けたコマを使用箇所まで示す")
		var error := broken.open(path, false, true)
		var problems := broken.asset_issues()
		_check(error == OK and problems.any(func(found: Dictionary) -> bool:
			return found.message.contains(CUT_TITLE) and found.message.contains("帯") and found.message.contains("連番の光")),
			"欠落を場面・帯・素材の名前で知らせる")
		DirAccess.rename_absolute(png + ".off", png)
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if not _check(player.begin(doc.data.events[0], {}), "戦略イベントから演出を再生する"):
		player.queue_free()
		return
	player.set_process(false)
	for at: float in [FIRST, SECOND]:
		var expected := 1 if at == FIRST else 2
		_check(_frames_at(player._canvas, at, expected), "移設した戦略イベントのコマを照合")
		if _headed():
			_check(_colors(player._canvas, await _pixels(), Color.LIME if expected == 1 else Color.BLUE),
				"移設した戦略イベントの画素を照合")
	player.queue_free()
	await process_frame
	await _play_map(doc.get_base("workshop_city").maps.default)


func _play_map(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":{"map": path, "_attack_team":0, "_seed":711,
		"sides":{"0":{"role":"attack", "dir":"west"}, "1":{"role":"defend"}},
		"squads":[{"team":0, "leader":"soldier", "x":2, "y":4, "facing":[1,0], "troops":[]},
			{"team":1, "leader":"soldier", "x":20, "y":14, "facing":[-1,0], "troops":[]}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	for at: float in [FIRST, SECOND]:
		_tick_to(battle, at)
		battle._process(0.0)
		var view = battle.gimmick_view
		var expected := 1 if at == FIRST else 2
		if _check(_visible(view) and absf(view._cutscene.seconds - at) < 0.04
				and _frame_indexes(view._cutscene, expected), "通常戦闘が進めた演出時刻のコマを照合"):
			if _headed():
				_check(_colors(view._cutscene, await _pixels(), Color.LIME if expected == 1 else Color.BLUE),
					"移設した通常戦闘の画素を照合")
	battle.queue_free()
	await process_frame
