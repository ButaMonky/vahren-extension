# 表情差分のPNGを画面から登録し、戦略演出のキーで使う。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	var maker = editor.motion_maker
	maker.select_handle("part", "helmet")
	for node in maker._toolbar.find_children("*", "Button", true, false):
		if node is Button and node.text == "表情を追加…":
			node.pressed.emit()
			break
	var name_dialog: ConfirmationDialog
	for node in maker.get_children():
		if node is ConfirmationDialog and node.title == "表情を追加":
			name_dialog = node
			break
	_check(name_dialog != null, "表情を足す窓が開く")
	if name_dialog == null:
		editor.free()
		_finish()
		return
	for node in name_dialog.get_children():
		if node is LineEdit:
			node.text = "知らせを聞く"
	name_dialog.get_ok_button().pressed.emit()
	await process_frame
	var chooser: FileDialog
	for node in maker._inspector.find_children("*", "Button", true, false):
		if node is Button and node.text == "表情の PNG を選ぶ…":
			node.pressed.emit()
			break
	for node in maker.get_children():
		if node is FileDialog:
			chooser = node
	_check(chooser != null, "選んだパーツに表情のPNGを割り当てられる")
	if chooser == null:
		editor.free()
		_finish()
		return
	chooser.file_selected.emit(SAMPLE.get_base_dir().path_join("helmet_alert.png"))
	_check(_helmet(maker.current_pose()).get_file() == "helmet_alert.png", "登録した絵がボーン下見に出る")
	maker.undo()
	_check(_helmet(maker.current_pose()).get_file() == "helmet.png", "差し替えを取り消すと基本の絵に戻る")
	maker.redo()
	var folder := "user://portrait-check-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var motion_file := folder.path_join("guard.json")
	maker._save_to(motion_file)
	var motion := Rig.load_file(motion_file)
	var image: String = motion.get("expressions", {}).get("知らせを聞く", {}).get("helmet", "")
	_check(not image.is_empty() and not image.is_absolute_path() and
		FileAccess.file_exists(Rig.image_path(motion_file, image)), "JSONと一緒に表情PNGを保存する")
	editor.free()
	await process_frame
	var map := MapEditor.new()
	map.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	var track: Dictionary = map.initial_data.events[0].nodes[0].shot.tracks[1]
	track.source = motion_file
	root.add_child(map)
	await process_frame
	map._open_events()
	var event_editor: Control = map.get_child(map.get_child_count() - 1)
	var shot = event_editor._shot
	shot.select_track(1)
	shot.channel = "expression"
	shot.selected_key = 1
	shot._rebuild()
	var assigned := false
	for node in shot._fields.get_children():
		if node is OptionButton and node.get_index() > 0:
			var caption: Node = shot._fields.get_child(node.get_index() - 1)
			if not caption is Label or caption.text != "キーの値":
				continue
			for i in node.item_count:
				if node.get_item_text(i) == "知らせを聞く":
					node.select(i)
					node.item_selected.emit(i)
					assigned = true
	_check(assigned and shot.shot.tracks[1].keys.expression[1][1] == "知らせを聞く" and
		not shot.shot.tracks[1].properties.has("expression"), "再読込した表情をキーの選択欄から選ぶ")
	var scene_file := folder.path_join("scenario.json")
	_check(map.doc.save(scene_file) == OK, "演出の表情キーを保存できる")
	var read := MapEditor.Document.new()
	var reopened := read.open(scene_file) == OK
	_check(reopened, "演出を開き直せる")
	if reopened:
		shot.edit_shot(read.data.events[0].nodes[0].shot)
		shot.seek(1.1)
		_check(shot._canvas._pose.portraits[0].pose.expression == "知らせを聞く" and
			_helmet(Rig.sample(motion, "idle", 1.1, "near", null, "知らせを聞く")) == image,
			"キーの時刻に表情が切り替わる")
		var capture := OS.get_environment("VAHREN_EXPRESSION_SCREENSHOT")
		if not capture.is_empty():
			shot.select_track(1)
			shot.channel = "expression"
			shot.selected_key = 1
			shot._rebuild()
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "演出の実画面を記録")
		shot.seek(1.09)
		_check(shot._canvas._pose.portraits[0].pose.expression == "", "巻き戻すと直前の表情に戻る")
	map.free()
	await process_frame
	_finish()

func _helmet(pose: Dictionary) -> String:
	for part: Dictionary in pose.get("parts", []):
		if part.id == "helmet":
			return part.image
	return ""

func _check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)

func _finish() -> void:
	print("表情差分　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
