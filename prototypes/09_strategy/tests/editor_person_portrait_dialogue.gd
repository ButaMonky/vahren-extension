extends "res://tests/editor_scenario_asset_repair.gd"

const PortraitMapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const PortraitArt := preload("res://tests/cutscene_person_cast_fixture.gd")
const PortraitWork := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://portrait-check-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	var art_folder := _folder.path_join("art")
	var art := PortraitArt.make_rig(art_folder, 0)
	if _check(not art.is_empty(), "試験用の自作の基本と表情の絵を用意"):
		await _exercise_portraits(art)
	_bridge.core = null
	_remove_tree(_folder)
	print("人材の顔と会話の表情　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _exercise_portraits(art: String) -> void:
	var editor := PortraitMapEditor.new()
	editor.initial_data = Loader.load_json(PortraitWork)
	root.add_child(editor)
	await process_frame
	var basic := art.get_base_dir().path_join("head.png")
	var blush := art.get_base_dir().path_join("blush.png")
	if not await _register_portraits(editor, basic, blush):
		editor.queue_free()
		return
	var person: Dictionary = editor.doc.data.persons[0]
	if not await _author_portrait_dialogue(editor, person.id):
		editor.queue_free()
		return
	var exported := _folder.path_join("exported")
	var moved := _folder.path_join("moved")
	if not _check(editor.doc.export_portable(exported) == OK and DirAccess.rename_absolute(exported, moved) == OK,
			"人材の絵を作品と一緒に書き出して移動"):
		print(editor.doc.problem)
		editor.queue_free()
		return
	var reopened := RepairDocument.new()
	var path := moved.path_join("シナリオ.json")
	if not _check(reopened.open(path) == OK, "移動先の作品を開く"):
		print(reopened.problem)
		editor.queue_free()
		return
	var portraits: Dictionary = reopened.data.persons[0].portraits
	if not _check(String(portraits.default).begins_with(moved) and String(portraits["赤面"]).begins_with(moved),
			"基本と表情を移動先から読む"):
		editor.queue_free()
		return
	var broken := String(portraits["赤面"])
	var repair := _folder.path_join("retained.png")
	if not _check(DirAccess.rename_absolute(broken, repair) == OK
			and DirAccess.rename_absolute(art.get_base_dir(), _folder.path_join("offline")) == OK,
			"配布用作品から表情だけを外し、元の絵にも頼れなくする"):
		editor.queue_free()
		return
	if await _open_project(editor, path) and await _restore_portrait(editor, person.id, repair):
		var repaired := _folder.path_join("repaired")
		var saved := RepairDocument.new()
		if _check(editor.doc.export_portable(repaired) == OK
				and saved.open(repaired.path_join("シナリオ.json")) == OK,
				"修復版を書き出して読み直す"):
			editor.queue_free()
			await process_frame
			await _view_portraits(saved.data)
			return
	editor.queue_free()


func _register_portraits(editor: Control, basic: String, blush: String) -> bool:
	if not _check(_press(editor, "人材の顔…"), "戦略地図から人材の顔を開く"):
		return false
	var window := _window(editor, "人材の顔")
	if not _check(window != null and _press(window, "PNGを選ぶ…"), "基本の顔PNGを選ぶ"):
		return false
	if not await _file_result(window, basic):
		return false
	var field := window.find_child("PersonPortraitNewExpression", true, false) as LineEdit
	field.text = "赤面"
	if not _check(_press(window, "表情を追加…"), "名前を付けた表情に絵を追加"):
		return false
	if not await _file_result(window, blush):
		return false
	var preview := window.find_child("PersonPortraitPreview", true, false) as TextureRect
	var ok := _check(preview.texture != null and _pixel(preview.texture).is_equal_approx(Color("e35f6f")),
		"登録画面の下見に赤面のPNGが出る")
	(window as AcceptDialog).get_ok_button().pressed.emit()
	await process_frame
	return ok


func _file_result(parent: Node, path: String) -> bool:
	await process_frame
	var chooser := _last_file(parent)
	if not _check(chooser != null, "PNGのファイル選択窓が出る"):
		return false
	chooser.file_selected.emit(path)
	await process_frame
	return true


func _author_portrait_dialogue(editor: Control, person: String) -> bool:
	editor.doc.data.intro_events = {"ferrymen": "portrait_test"}
	editor.doc.data.events = [{"id": "portrait_test", "name": "水門の合図", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "speaker": "", "text": "灯りを確認します。", "next": "end"},
		{"id": "end", "kind": "end", "text": "合図が届いた。"}]}]
	if not _check(_press(editor, "イベントを作る"), "会話の作者画面を開く"):
		return false
	await process_frame
	var events := editor.get_child(editor.get_child_count() - 1) as Control
	if not _check(_pick_portrait_person(events, person) and _press(events, "台詞を足す")
			and _pick_portrait_person(events, person), "同じ人材を二行の話し手に割り当て"):
		return false
	var body := events.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	body.text = "合図を送りました。"
	body.text_changed.emit()
	var ok := _check(_select_caption(events, "ScenarioDialogueExpression", "赤面")
		and _select_caption(events, "ScenarioDialoguePortraitSide", "右"), "二行目で赤面の絵と右位置を選ぶ")
	_press(events, "地図に戻る")
	await process_frame
	return ok


func _pick_portrait_person(events: Control, person: String) -> bool:
	var menu := events.find_child("ScenarioDialoguePerson", true, false) as OptionButton
	if menu != null:
		for i in menu.item_count:
			if menu.get_item_metadata(i) == person:
				menu.select(i)
				menu.item_selected.emit(i)
				return true
	return false


func _select_caption(events: Control, name: String, caption: String) -> bool:
	var menu := events.find_child(name, true, false) as OptionButton
	if menu != null:
		for i in menu.item_count:
			if menu.get_item_text(i) == caption:
				menu.select(i)
				menu.item_selected.emit(i)
				return true
	return false


func _restore_portrait(editor: Control, person: String, path: String) -> bool:
	var list := await _repair_list(editor)
	if not _check(list != null, "表情の欠落で修復窓が出る"):
		return false
	for i in list.item_count:
		var item: Dictionary = list.get_item_metadata(i)
		if item.get("route") != "repair_person_portrait" or item.get("id") != person or item.get("slot") != "赤面":
			continue
		list.select(i)
		list.item_selected.emit(i)
		_press(_window(editor, "欠落素材を修復"), "問題の場所へ")
		await process_frame
		var dialog := _window(editor, "演出素材の修復")
		if not _check(dialog != null and _press(dialog, "素材を選び直す…"), "人材の欠落行から表情を修復"):
			return false
		return await _file_result(dialog, path) and _check(editor.doc.asset_issues().is_empty(), "欠落が無くなる")
	return _check(false, "人材IDと表情を区別した欠落行を表示")


func _view_portraits(work: Dictionary) -> void:
	var game := await _title()
	game._workshop_scenario = work
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "勢力を選び本編を開始"):
		return
	await process_frame
	var view: Node = game._story_view
	if not _check(is_instance_valid(view), "開始時の会話が開く"):
		return
	_check(_portrait_on_side(view, false, Color("c88664")), "一行目は基本の顔を左に表示")
	var next := view.find_child("ScenarioDialogueNext", true, false) as Button
	if _check(next != null, "次の台詞へ送る"):
		next.pressed.emit()
		_check(_portrait_on_side(view, true, Color("e35f6f")), "二行目は修復した赤面の顔を右に表示")
		var snap := OS.get_environment("VAHREN_PORTRAIT_CAPTURE")
		if not snap.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(snap) == OK, "通常プレイの表情を画像に保存")


func _portrait_on_side(view: Node, right: bool, color: Color) -> bool:
	var face := view.find_child("ScenarioDialoguePortrait", true, false) as TextureRect
	return face != null and face.is_visible_in_tree() and face.texture != null and _pixel(face.texture).is_equal_approx(color) \
		and face.get_index() == (face.get_parent().get_child_count() - 1 if right else 0)


func _pixel(texture: Texture2D) -> Color:
	return texture.get_image().get_pixel(25, 37)
