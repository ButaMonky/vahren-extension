# 通常演出の粒子PNGを作品検査から個別に差し替え、移設した作品で描画する。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Sprites := preload("res://scripts/strategy/cutscene_particle_sprites.gd")
const EVENT := "ember_image_repair"
const SCENE := "show"
const FIRST := ["direct"]
const DEEP := ["outer", "inner", "leaf"]
const SAFE := ["outer", "inner", "safe"]
const RED := Color("#ff1008")
const BLUE := Color("#1048ff")
const GREEN := Color("#08ff24")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_temp_dir().path_join("vahren-particle-repair-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var red_path := folder.path_join("red.png")
	var blue_path := folder.path_join("blue.png")
	if _check(_image(RED).save_png(red_path) == OK and _image(BLUE).save_png(blue_path) == OK,
			"元作品に含めない交換用のPNGを用意する"):
		await _exercise(folder, red_path, blue_path)
	print("演出の粒子画像修復：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _exercise(folder: String, red_path: String, blue_path: String) -> void:
	var document := Document.new()
	if not _check(document.open("res://data/strategy/city_workshop.json") == OK, "通常の作品を開く"):
		return
	var leaf := _band("leaf", 1400.0)
	leaf.emitter.sprite.pivot = [0.25, 0.75]
	var inner := _inline("inner", [leaf, _band("safe", 960.0)])
	var outer := _inline("outer", [inner])
	var shot := {"layer_order": "free", "duration": 2.0, "tracks": [_band("direct", 500.0), outer]}
	document.data.events.append({"id": EVENT, "name": "粒子画像を含む章", "start": SCENE,
		"nodes": [{"id": SCENE, "kind": "shot", "shot": shot, "next": "end"},
			{"id": "end", "kind": "end", "text": ""}]})
	var healthy := folder.path_join("healthy.json")
	if not _check(document.save(healthy) == OK, "同じ作品は正常な粒子画像なら保存できる " + document.problem):
		return
	_sprite(shot, FIRST).png = ""
	_sprite(shot, DEEP).png = "!"
	var broken := folder.path_join("broken.json")
	if not _check(Document._write_document(broken, document.data) == OK, "二つのPNG本体だけが欠けた作品を保存する"):
		return
	var before := FileAccess.get_sha256(broken)
	var invalid := document.data.duplicate(true)
	_sprite(_shot(invalid), DEEP).pivot = [0.25]
	var invalid_path := folder.path_join("invalid-layout.json")
	var invalid_doc := Document.new()
	_check(Document._write_document(invalid_path, invalid) == OK and invalid_doc.open_for_editing(invalid_path) != OK,
		"画像の欠落と一緒に壊れたレイアウト情報は作者用検査でも止まる")
	var normal := Document.new()
	_check(normal.open(broken) != OK and "粒子画像" in normal.problem, "通常の作品読込は修復前に止まる")

	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	if not await _document_file(editor, "開く…", broken):
		return
	if not _check(not _shot(editor.doc.data).is_empty() and editor.doc.repairing_assets,
			"作者の「開く…」から修復を始める " + editor._status.text):
		return
	var intact := _sprite(_shot(editor.doc.data), SAFE).duplicate(true)
	var issues: Array[Dictionary] = editor.doc.asset_issues()
	var normal_rows := Inspector.inspect(editor.doc.data)
	_check(_has_particle_row(issues, FIRST) and _has_particle_row(issues, DEEP)
		and _has_particle_row(normal_rows, FIRST) and _has_particle_row(normal_rows, DEEP)
		and not _has_particle_row(issues, SAFE), "通常の作品検査と修復一覧が同名の二帯をIDで区別する")
	var refused := folder.path_join("refused")
	_check(editor.doc.save(folder.path_join("refused.json")) != OK
		and editor.doc.export_portable(refused) != OK and not DirAccess.dir_exists_absolute(refused),
		"未修復の作品は通常保存と書き出しができない")
	var trials := []
	editor.play_requested.connect(func(data: Dictionary) -> void: trials.append(data))
	_check(_press(editor, "試遊") and trials.is_empty() and "粒子" in editor._status.text,
		"試遊は未修復の粒子画像を使わない")
	var workbench := await _focus_row(editor, FIRST)
	if workbench == null or not await _replace_png(workbench, red_path):
		return
	var edited := _shot(editor.doc.data)
	if not _check(_pixel(edited, FIRST).is_equal_approx(RED) and not Sprites.validate(_sprite(edited, DEEP)).is_empty()
			and _sprite(edited, SAFE) == intact and not _has_particle_row(editor.doc.asset_issues(), FIRST),
			"直下の選んだ帯だけ直り、別の欠落帯と正常な同名帯はそのまま"):
		return
	var parent := Composition.track_at_path(edited, ["outer"])
	parent.locked = true
	workbench = await _focus_row(editor, DEEP, true)
	if not _check(workbench != null and workbench.find_child("StoryParticleImage", true, false) == null
			and not Sprites.validate(_sprite(edited, DEEP)).is_empty(), "親帯に鍵があるときは入れ子の絵を変更できない"):
		return
	parent.locked = false
	workbench = await _focus_row(editor, DEEP)
	if workbench == null or not await _replace_png(workbench, blue_path, parent):
		return
	if not _check(not Sprites.validate(_sprite(edited, DEEP)).is_empty(), "選択窓を開いた後から親帯に鍵をかけても書き換えない"):
		return
	if not await _replace_png(workbench, blue_path):
		return
	edited = _shot(editor.doc.data)
	if not _check(_pixel(edited, DEEP).is_equal_approx(BLUE) and _sprite(edited, DEEP).pivot == [0.25, 0.75]
			and _pixel(edited, FIRST).is_equal_approx(RED) and _sprite(edited, SAFE) == intact,
			"入れ子の帯だけを置換し、画像の支点と他の帯を保つ"):
		return
	_check(editor.doc.asset_issues().is_empty() and Document.validate(editor.doc.data).is_empty(),
		"再検査で二つの欠落が消える")
	_check(editor.doc.save(broken) != OK and FileAccess.get_sha256(broken) == before,
		"修復元のファイルを上書きしない")
	for event_editor: Control in editor.find_children("*", "Control", false, false):
		if event_editor.has_signal("close_requested") and event_editor.has_method("focus_shot_issue"):
			event_editor.close_requested.emit()
	await process_frame
	var repaired := folder.path_join("repaired.json")
	if not await _document_file(editor, "名前を付けて保存…", repaired):
		return
	var saved := Document.new()
	if not _check(saved.open(repaired) == OK and _pixel(_shot(saved.data), DEEP).is_equal_approx(BLUE),
			"別名保存した作品を通常どおり読み直す " + saved.problem):
		return
	var exported := folder.path_join("package")
	var moved := folder.path_join("moved")
	if not _check(saved.export_portable(exported) == OK and DirAccess.rename_absolute(exported, moved) == OK
			and DirAccess.remove_absolute(red_path) == OK and DirAccess.remove_absolute(blue_path) == OK,
			"交換元のPNGなしで書き出した作品を移設する " + saved.problem):
		return
	var reopened := Document.new()
	if not _check(reopened.open(moved.path_join(Document.Assets.FILE_NAME)) == OK
			and _pixel(_shot(reopened.data), FIRST).is_equal_approx(RED)
			and _pixel(_shot(reopened.data), DEEP).is_equal_approx(BLUE)
			and _sprite(_shot(reopened.data), SAFE) == intact,
			"移設した作品の直下と入れ子で差し替えた粒子画像を開く " + reopened.problem):
		return
	editor.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless":
		await _render(_shot(reopened.data))


func _focus_row(editor: Control, path: Array, locked := false) -> Control:
	var row_list := _repair_list(editor)
	if row_list == null:
		Menu.press_item(editor, "作品の検査…")
		await process_frame
		row_list = _repair_list(editor)
	if not _check(row_list != null, "作品検査の修復一覧を開く"):
		return null
	for index in row_list.item_count:
		var issue: Dictionary = row_list.get_item_metadata(index)
		if issue.get("track_path") == path and issue.get("id") == EVENT:
			row_list.select(index)
			if _check(_press(row_list.get_window(), "問題の場所へ"), "該当の帯を作品検査から選ぶ " + str(path)):
				await process_frame
				await process_frame
				for panel: Control in editor.find_children("*", "Control", false, false):
					if not panel.has_method("focus_shot_issue") or panel.is_queued_for_deletion():
						continue
					if panel._shot._repair_track_path == path or (locked and panel._shot.selected == -1
							and "鍵" in panel._shot._track_status.text):
						return panel._shot
			break
	_check(false, "検査が該当の帯の設定を選ぶ " + str(path))
	return null


func _repair_list(editor: Control) -> ItemList:
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if list.get_window().visible and list.is_visible_in_tree():
			return list
	return null


func _replace_png(workbench: Control, path: String, lock_after_open := {}) -> bool:
	var choose := workbench.find_child("StoryParticleImage", true, false) as Button
	if not _check(choose != null and choose.is_visible_in_tree() and not choose.disabled,
			"該当の帯で既存の粒の絵を選べる"):
		return false
	choose.pressed.emit()
	await process_frame
	var picker := workbench.find_child("StoryParticleImageFile", true, false) as FileDialog
	if not _check(picker != null and picker.visible, "PNGのファイル選択窓を開く"):
		return false
	if not lock_after_open.is_empty():
		lock_after_open.locked = true
	picker.file_selected.emit(path)
	await process_frame
	if not lock_after_open.is_empty():
		lock_after_open.locked = false
	return true


func _document_file(editor: Control, action: String, path: String) -> bool:
	if not _check(Menu.press_item(editor, action), "作者画面で「%s」を開く" % action):
		return false
	await process_frame
	for file: FileDialog in editor.find_children("*", "FileDialog", true, false):
		if file.visible:
			file.file_selected.emit(path)
			await process_frame
			await process_frame
			return true
	return _check(false, "ファイル選択窓を開く")


func _has_particle_row(rows: Array[Dictionary], path: Array) -> bool:
	return rows.any(func(issue: Dictionary) -> bool:
		return issue.get("id") == EVENT and issue.get("node") == SCENE \
			and issue.get("track_path") == path and issue.get("field") == "particle_image" \
			and "同じ名前の粒" in issue.get("message", ""))


func _shot(data: Dictionary) -> Dictionary:
	for event: Dictionary in data.get("events", []):
		if event.id == EVENT:
			return event.nodes[0].shot
	return {}


func _inline(id: String, tracks: Array) -> Dictionary:
	return {"id": id, "kind": Cuts.COMPOSITION, "start": 0.0, "end": 2.0,
		"shot": {"layer_order": "free", "duration": 2.0, "tracks": tracks}}


func _band(id: String, x: float) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"continuous": false, "bursts": [[0, 1]], "lifetime": 1.0, "speed": 0.0,
		"gravity": 0.0, "sprite": Sprites.pack_png(_image(GREEN).save_png_to_buffer()).sprite}, true)
	return {"id": id, "title": "同じ名前の粒", "kind": "particle", "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": 500.0, "size": 70.0}, "emitter": emitter}


func _image(color: Color) -> Image:
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _sprite(shot: Dictionary, path: Array) -> Dictionary:
	return Composition.track_at_path(shot, path).get("emitter", {}).get("sprite", {})


func _pixel(shot: Dictionary, path: Array) -> Color:
	var decoded := Sprites.read(_sprite(shot, path))
	return decoded.image.get_pixel(1, 1) if decoded.problem.is_empty() else Color.TRANSPARENT


func _render(shot: Dictionary) -> void:
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.size = Vector2(root.size)
	canvas.present(shot)
	canvas.seek(0.2)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var red := 0
	var blue := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var color := image.get_pixel(x, y)
			red += int(color.r > 0.65 and color.g < 0.35 and color.b < 0.35)
			blue += int(color.b > 0.65 and color.r < 0.35 and color.g < 0.45)
	_check(red > 12 and blue > 12, "移設先の下見で差し替えた直下と入れ子の粒を描く")
	canvas.queue_free()


func _press(panel: Node, caption: String) -> bool:
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("失敗　" + label)
	return ok
