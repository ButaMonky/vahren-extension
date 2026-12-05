# 人材の下書きで決めた小遣いを、章の下見と本編の報酬・支払い・保存再開で確認する。
extends "res://tests/editor_blank_project_campaign.gd"

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const PersonDialog := preload("res://scripts/strategy/scenario_person_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const SAMPLE := "res://data/strategy/harbor_supply.json"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	var source := Document.new()
	var path := "user://person-reward-%d.json" % OS.get_process_id()
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "未使用のクイックセーブ枠を使用"):
		if _check(source.open(SAMPLE) == OK, "見本から二人の登場人物を読み込む"):
			if await _author(source, path):
				var saved := Document.new()
				if _check(saved.open(path) == OK and saved.data.persons[0].money == 12,
						"作品を開き直してミオの初期所持金12金を確認"):
					await _preview_reward(saved.data)
					await _play_reward(saved.data)
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_bridge.core = null
	print("人材の所持金・章の作者画面と保存再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author(doc: Document, path: String) -> bool:
	var dialog := PersonDialog.new()
	dialog.document = doc
	root.add_child(dialog)
	dialog.popup_centered()
	await process_frame
	var money := dialog.find_child("PersonMoneySpin", true, false) as SpinBox
	var found := _check(money != null and money.is_visible_in_tree() and money.value == 0
			and _visible_text(dialog, "初期所持金"), "従来作品の初期所持金は作者画面で0")
	if found:
		money.get_line_edit().text = "12"
		money.apply()
		found = _check(_press(dialog, "適用") and doc.data.persons[0].get("money") == 12,
				"人材編集でミオの初期所持金を12金に適用")
	dialog.queue_free()
	await process_frame
	if not found: return false
	doc.data.name = "港の灯りを運ぶ手間賃"
	doc.data.intro_events = {"ferrymen": "lantern"}
	doc.data.events = [{"id": "lantern", "name": "灯りの配達", "start": "start", "nodes": [
		{"id": "start", "kind": "branch", "lua": "return person_money('mio') == 12 and person_money('toki') == 0 and faction_money('ferrymen') == 80", "yes": "earn", "no": "wrong"},
		{"id": "earn", "kind": "lua_effect", "lua": "add_person_money('mio', 28)\nset_person_money('toki', 9)", "next": "earned"},
		{"id": "earned", "kind": "dialogue", "speaker": "ミオ", "text": "灯りを届けた。油代を払おう。", "next": "charge"},
		{"id": "charge", "kind": "lua_effect", "lua": "add_person_money('mio', -13)", "next": "verify"},
		{"id": "verify", "kind": "branch", "lua": "return person_money('mio') == 27 and person_money('toki') == 9 and faction_money('ferrymen') == 80", "yes": "paid", "no": "wrong"},
		{"id": "paid", "kind": "end", "text": "油代を精算した。"},
		{"id": "wrong", "kind": "end", "text": "帳面の額が合わない。"}]}]
	return _check(doc.save(path) == OK, "所持金と判定を含む作品を保存　" + doc.problem)


func _preview_reward(doc: Dictionary) -> void:
	var editor := EventEditor.new()
	editor.scenario = doc
	root.add_child(editor)
	await process_frame
	if _check(_press(editor, "冒頭から下見"), "作者画面から章の冒頭を再生"):
		var view = editor._preview
		if _check(view != null and view.flow.current_id == "earned", "初期残高で条件を満たし報酬の台詞に進む"):
			_check(_visible_text(view, "ミオ → 40 金") and _visible_text(view, "トキ → 9 金"), "下見に二人の名前と入金後の金額を表示")
			if _check(_press(view, "次へ") and view.flow.current_id == "paid", "下見の支払い後に27金の分岐を通過"):
				_check(_visible_text(view, "ミオ → 27 金"), "下見に支払い後の残高を表示")
	_check(doc.persons[0].money == 12 and not doc.persons[1].has("money"), "下見後も作者の初期残高を保持")
	editor.queue_free()
	await process_frame


func _play_reward(doc: Dictionary) -> void:
	var game := await _title()
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "タイトルで渡し守を選択"): return
	await process_frame
	if not _check(game._story_view.flow.current_id == "earned" and game.core.persons.mio.money == 40
			and game.core.persons.toki.money == 9 and game.core.faction("ferrymen").money == 80,
			"通常の章で配達報酬を本人に加え、もう一人と勢力は別残高"): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "報酬を受け支払う前の章をF5で保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルから同じ章の途中へ戻る"): return
	await process_frame
	var story = game._story_view
	if not _check(story != null and story.flow.current_id == "earned" and game.core.persons.mio.money == 40
			and game.core.persons.toki.money == 9, "保存再開時に配達報酬を二重に加えない"): return
	if not _check(_press(story, "次へ") and story.flow.current_id == "paid"
			and _visible_text(story, "油代を精算した。"), "章で油代を払い二人と勢力の残高を調べる分岐を通過"): return
	if not _check(_press(story, "閉じる"), "章を閉じ戦略画面に戻る"): return
	await process_frame
	_key(KEY_F5)
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"支払い後の戦略をF5で保存し再開"): return
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_click_item(game.person_list, "mio"), "港でミオを選ぶ"): return
	var balance := game._selected_formation_rows.find_child("PersonMoneyBalance", true, false) as Label
	if _check(balance != null and balance.is_visible_in_tree() and balance.text == "個人の所持金 27 金"
			and game.core.persons.toki.money == 9 and game.core.faction("ferrymen").money == 80,
			"ミオの編成に残高27金を表示し、トキ9金・勢力80金を保持"):
		if DisplayServer.get_name() == "headless": return
		await RenderingServer.frame_post_draw
		var capture := ProjectSettings.globalize_path("user://chapter-person-reward.png")
		_check(root.get_texture().get_image().save_png(capture) == OK, "再開時の人材残高の画面写真")


func _visible_text(node: Node, text: String) -> bool:
	for label: Label in node.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and text in label.text:
			return true
	return false
