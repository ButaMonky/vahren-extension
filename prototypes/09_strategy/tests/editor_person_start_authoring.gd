# 作品の設定で本人として開始できる人材を選び、保存と無効な配置を確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Data := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var world: Dictionary = Data.load_json("res://data/strategy/city_workshop.json")
	world.persons[0].faction = ""
	world.factions[1].leader_person = "marshal"
	_validate(world)
	var editor := Editor.new()
	editor.initial_data = world
	root.add_child(editor)
	await process_frame
	await process_frame
	var win := await _settings(editor)
	var choices := _choices(win)
	if _check(choices.has("pilot") and choices.has("escort"), "在野の本人と家臣を別々に登録できる"):
		_check(not choices.has("keeper") and not choices.has("marshal"), "中立勢力の人材と指揮役は開始候補に出ない")
		_click(win, choices.pilot)
		_check(choices.pilot.button_pressed and not choices.escort.button_pressed, "在野の本人だけにチェックが付く")
		_click(win, win.get_cancel_button())
		await process_frame
		_check(not editor.doc.data.has("person_starts") and not editor._dirty, "取り消すと旧作品の保存形式と状態が保たれる")
		win = await _settings(editor)
		choices = _choices(win)
		_click(win, choices.pilot)
		_click(win, choices.escort)
		var intro := choices.pilot.get_parent().get_node_or_null("PersonIntro") as OptionButton
		if _check(intro != null and intro.visible and intro.item_count == 2, "登録した本人の行で作品の開始時の章を選べる"):
			if DisplayServer.get_name() == "headless":
				intro.select(1)
			else:
				_click(win, intro)
				await process_frame
				var popup := intro.get_popup()
				_check(popup.visible, "画面の選択欄を押すと章のメニューが開く")
				popup.set_focused_item(1)
				for down: bool in [true, false]:
					var enter := InputEventKey.new()
					enter.keycode = KEY_ENTER
					enter.physical_keycode = KEY_ENTER
					enter.pressed = down
					root.push_input(enter, true)
				await process_frame
			_check(intro.get_selected_metadata() == "river_story", "章は名前で選択しIDで参照する")
		_click(win, win.get_ok_button())
		await process_frame
		_check(editor.doc.data.get("person_starts") == ["pilot", "escort"] and editor._dirty, "適用で選んだ2人だけを登録")
		_check(editor.doc.data.get("person_intro_events") == {"pilot": "river_story"}, "選んだ本人にだけ章を指定")
		var path := "user://person-start-choices-%d.json" % OS.get_process_id()
		var reopened := Editor.Document.new()
		_check(editor.doc.save(path) == OK and reopened.open(path) == OK
				and reopened.data.get("person_starts") == ["pilot", "escort"]
				and reopened.data.get("person_intro_events") == {"pilot": "river_story"}, "作品JSONを開き直しても2人のIDと章が戻る")
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		editor.doc.data.person_starts.reverse()
		win = await _settings(editor)
		choices = _choices(win)
		_check(choices.pilot.button_pressed and choices.escort.button_pressed, "次に設定を開くと2人が登録済み")
		intro = choices.pilot.get_parent().get_node_or_null("PersonIntro")
		_check(intro != null and intro.get_selected_metadata() == "river_story", "登録した人材の開始章が選択済み")
		_click(win, win.get_ok_button())
		await process_frame
		_check(editor.doc.data.person_starts == ["escort", "pilot"], "変更しなければ作者が保存した候補順を保つ")
		editor.doc.data.persons.remove_at(0)
		_check(Editor.Document.validate(editor.doc.data).contains("pilot"), "削除された開始人材のIDを作品検査が知らせる")
		win = await _settings(editor)
		choices = _choices(win)
		if _check(choices.has("pilot") and choices.pilot.button_pressed, "削除された人材の登録も外せる"):
			_click(win, choices.pilot)
			_click(win, choices.escort)
			_click(win, win.get_ok_button())
			await process_frame
			_check(not editor.doc.data.has("person_starts") and not editor.doc.data.has("person_intro_events")
					and Editor.Document.validate(editor.doc.data).is_empty(), "登録を外すと本人の開始章も消え、勢力開始のみの作品に戻る")
	editor.queue_free()
	await process_frame
	print("本人開始の作者設定　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _validate(world: Dictionary) -> void:
	for allowed in [[], ["pilot"], ["escort"], ["pilot", "escort"]]:
		var draft := world.duplicate(true)
		draft.person_starts = allowed
		_check(Editor.Document.validate(draft).is_empty(), "正しい開始候補 %s" % str(allowed))
	for invalid in [7, null, {}, "pilot", [2], [""], ["missing"], ["pilot", "pilot"], ["keeper"], ["marshal"]]:
		var draft := world.duplicate(true)
		draft.person_starts = invalid
		_check(not Editor.Document.validate(draft).is_empty(), "不正な開始候補 %s" % str(invalid))
	var hidden := world.duplicate(true)
	hidden.person_starts = ["pilot"]
	hidden.bases[0].kind = "castle"
	hidden.bases[0].hidden_until_revealed = true
	_check(not Editor.Document.validate(hidden).is_empty(), "在野でも初期非公開の拠点には配置できない")
	var misplaced := world.duplicate(true)
	misplaced.person_starts = ["escort"]
	misplaced.persons[1].base = "workshop_east"
	_check(not Editor.Document.validate(misplaced).is_empty(), "家臣は所属勢力の拠点で開始")
	misplaced.persons[1].faction = ""
	_check(Editor.Document.validate(misplaced).is_empty(), "在野は所属を持たず公開拠点で開始")
	misplaced.persons[1].base = ""
	_check(not Editor.Document.validate(misplaced).is_empty(), "配置先のない在野の本人を拒否")
	var sleeping := world.duplicate(true)
	sleeping.factions.append({"id": "sleep", "name": "休眠中", "dormant": true})
	sleeping.persons[0].faction = "sleep"
	sleeping.person_starts = ["pilot"]
	_check(not Editor.Document.validate(sleeping).is_empty(), "休眠中の勢力では本人開始できない")
	sleeping.persons[0].faction = "missing"
	_check(not Editor.Document.validate(sleeping).is_empty(), "所属勢力が消えた本人を拒否")
	sleeping.persons[0].erase("faction")
	_check(not Editor.Document.validate(sleeping).is_empty(), "所属値が欠けた人材を拒否")
	for invalid in [null, [], {"pilot": "missing"}, {"unregistered": "river_story"}, {4: "river_story"}, {"pilot": 7}]:
		var draft := world.duplicate(true)
		draft.person_starts = ["pilot"]
		draft.person_intro_events = invalid
		_check(not Editor.Document.validate(draft).is_empty(), "不正な本人の開始章 %s" % str(invalid))


func _settings(editor: Editor) -> ConfirmationDialog:
	_check(Menu.press_item(editor, "作品の設定…"), "ファイルの作品設定を開く")
	await process_frame
	return editor.find_child("StrategyProjectSettings", true, false) as ConfirmationDialog


func _choices(win: Window) -> Dictionary:
	var result := {}
	var list := win.find_child("StrategyPersonStarts", true, false)
	if list != null:
		for row: CheckBox in list.find_children("*", "CheckBox", true, false):
			result[row.get_meta("person_id")] = row
	return result


func _click(win: Window, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		if button.toggle_mode:
			button.button_pressed = not button.button_pressed
		button.pressed.emit()
		return
	var at := Vector2(win.position) + win.get_final_transform() * button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.global_position = at
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click, true)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
