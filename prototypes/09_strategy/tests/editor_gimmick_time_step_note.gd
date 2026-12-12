# #1166：戦闘台本の時刻欄に小数を入力したとき、丸める単位と実際に使われる秒（当たり判定は刻み番号）が
# 欄の下に出て、保存・開き直した後の値と表示が一致することを作者画面で確かめる。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(48, 36))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	await process_frame
	# 台本全体の開始は0.5秒ごと。
	var start := editor.find_child("GimmickStartTime", true, false) as SpinBox
	var start_note := editor.find_child("GimmickStartTimeNote", true, false) as Label
	if _check(start != null and start_note != null, "台本全体の開始の下に時刻の説明がある"):
		_check(start_note.text.begins_with("0.5秒ごとに丸めます") and start_note.text.ends_with("0.0秒"),
			"入力前に台本全体の開始の調整単位が分かる：" + start_note.text)
		_type(start, "1.249")
		_check(is_equal_approx(start.value, 1.0) and start_note.text.ends_with("使われる時刻：1.0秒"),
			"1.249 を確定すると使われる 1.0 秒が出る：" + start_note.text)
		_type(start, "1.251")
		_check(is_equal_approx(start.value, 1.5) and start_note.text.ends_with("使われる時刻：1.5秒"),
			"1.251 を確定すると使われる 1.5 秒が出る：" + start_note.text)
	# 台本内の戦略演出は0.1秒ごと。
	var cutscene := _add_track(tool, "戦略演出")
	var at := editor.find_child("GimmickTrack_at", true, false) as SpinBox
	var at_note := editor.find_child("GimmickTrackTimeNote_at", true, false) as Label
	if _check(at != null and at_note != null, "戦略演出の始める時刻の下に時刻の説明がある"):
		_check(at_note.text.begins_with("0.1秒ごとに丸めます"), "入力前に戦略演出の調整単位が分かる：" + at_note.text)
		_type(at, "1.125")
		_check(is_equal_approx(float(cutscene.at), 1.1) and at_note.text.ends_with("使われる時刻：1.1秒"),
			"1.125 を確定すると演出は 1.1 秒で始まると分かる：" + at_note.text)
	# 当たり判定は戦闘の刻み（1/30秒）で判定する。
	var hazard := _add_track(tool, "当たり判定")
	var t0 := editor.find_child("GimmickTrack_t0", true, false) as SpinBox
	var t0_note := editor.find_child("GimmickTrackTimeNote_t0", true, false) as Label
	var t1_note := editor.find_child("GimmickTrackTimeNote_t1", true, false) as Label
	if _check(t0 != null and t0_note != null and t1_note != null, "当たり判定の始まり・終わりの下に時刻の説明がある"):
		_check(t0_note.text.begins_with("1/30秒（戦闘の1刻み）ごとに丸めます"), "入力前に当たり判定の刻みが分かる：" + t0_note.text)
		_type(t0, "1.115")
		_check(roundi(float(hazard.t0) * 30) == 33 and t0_note.text.ends_with("使われる時刻：1.1秒（33刻み目）"),
			"1.115 を確定すると 33 刻み目と分かる：" + t0_note.text)
		_type(t0, "1.125")
		_check(roundi(float(hazard.t0) * 30) == 34 and t0_note.text.ends_with("使われる時刻：1.1333秒（34刻み目）"),
			"1.125 を確定すると 34 刻み目と分かる：" + t0_note.text)
		_check(t1_note.text.ends_with("刻み目）"), "当たり判定の終わりにも刻み番号が出る：" + t1_note.text)
	# 保存して開き直しても、同じ値と同じ説明になる。
	var saved: Variant = JSON.parse_string(Map.dict_to_text(editor.map_for_save()))
	editor._open_dict(saved)
	editor.set_mode("gimmick")
	tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	await process_frame
	var reopened: Array = tool.tracks()
	var event: Dictionary = tool.doc()
	_check(reopened.size() == 2 and is_equal_approx(float(event.start.t), 1.5) and is_equal_approx(float(reopened[0].at), 1.1)
		and roundi(float(reopened[1].t0) * 30) == 34, "保存・再読込後も 1.5 秒・1.1 秒・34 刻み目を保つ")
	var start_again := editor.find_child("GimmickStartTimeNote", true, false) as Label
	_check(start_again != null and start_again.text.ends_with("使われる時刻：1.5秒"), "開き直した台本全体の開始の表示が一致する")
	_check(_note_after_select(editor, tool, 0, "at").ends_with("使われる時刻：1.1秒"), "開き直した戦略演出の表示が一致する")
	_check(_note_after_select(editor, tool, 1, "t0").ends_with("使われる時刻：1.1333秒（34刻み目）"),
		"開き直した当たり判定の表示が一致する")
	editor.queue_free()
	for i in 4:
		await process_frame
	print("戦闘台本の時刻欄の丸め表示　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 追加メニューから種類を選んで帯を足し、その設定欄を開く。
func _add_track(tool: Variant, label: String) -> Dictionary:
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with(label):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	tool.selected = tool.tracks().size() - 1
	tool._build_props()
	return tool.tracks()[-1]


# 数値欄に文字で打ち込み、Enter と同じく確定する。
func _type(spin: SpinBox, text: String) -> void:
	spin.get_line_edit().text = text
	spin.apply()


# 帯を選び直して、その時刻欄の説明を読む。
func _note_after_select(editor: Node, tool: Variant, index: int, key: String) -> String:
	tool.selected = index
	tool._build_props()
	var note := editor.find_child("GimmickTrackTimeNote_" + key, true, false) as Label
	return note.text if note != null else ""


func _check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
		print("OK " + label)
	else:
		failed += 1
		print("NG " + label)
	return condition
