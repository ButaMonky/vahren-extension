# 台本の合図を制作画面で設定し、履歴と地図の保存を確認する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.hide()
	editor._open_dict(editor.BattleMap.blank_dict(32, 24))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	(editor.find_child("GimmickEventNew", true, false) as Button).pressed.emit()
	var field := editor.find_child("GimmickResultSignal", true, false) as LineEdit
	check("新しい台本の合図欄は空で、ちょうど従来の台本を作る",
		field != null and field.text.is_empty() and not tool.doc().has("result_signal"))
	if field == null:
		quit(1)
		return
	var before: Dictionary = tool.doc().duplicate(true)
	var expected := "章".repeat(21)
	field.text = "  " + "章".repeat(22) + "  "
	field.text_submitted.emit(field.text)
	check("Enterで前後の空白を除き、日本語をUTF-8の64バイト以内に収める",
		field.text == expected and tool.doc().get("result_signal") == expected)
	editor.undo()
	check("台本の編集履歴で合図の追加を元に戻す", tool.doc() == before)
	editor.redo()
	check("やり直すと合図と入力欄を復元する", tool.doc().get("result_signal") == expected
		and editor.find_child("GimmickResultSignal", true, false).text == expected)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(editor.map_for_save()))
	editor._open_dict(snapshot)
	editor.set_mode("gimmick")
	check("地図の保存と読み直しで合図を保つ", tool.doc().get("result_signal") == expected)
	var text: Dictionary = JSON.parse_string(editor.gimmick_to_text(tool.doc()))
	check("台本だけを書き出すときも合図を保つ", text.get("result_signal") == expected)
	field = editor.find_child("GimmickResultSignal", true, false) as LineEdit
	var save_button := editor._top_bar.get_child(2) as Button
	field.grab_focus()
	field.text = "  橋が崩れた  "
	save_button.grab_focus()
	var save_snapshot: Dictionary = editor.map_for_save()
	var path: String = editor.gimmick_docs[tool.doc_i].path
	check("保存ボタンに移るとEnterを押さなくても保存される", save_button.text == "保存"
		and save_snapshot.gimmick_scripts[path].result_signal == "橋が崩れた")
	field.grab_focus()
	field.text_submitted.emit(field.text)
	save_button.grab_focus()
	editor.undo()
	check("Enterと入力欄からの移動を続けても履歴を重ねない", tool.doc().get("result_signal") == expected)
	editor.redo()
	field = editor.find_child("GimmickResultSignal", true, false) as LineEdit
	var capture := OS.get_environment("VAHREN_GIMMICK_RESULT_SIGNAL_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		check("章に返す合図の編集画面を撮る", root.get_texture().get_image().save_png(capture) == OK)
	var without_signal: Dictionary = tool.doc().duplicate(true)
	without_signal.erase("result_signal")
	field.text = "  "
	field.text_submitted.emit(field.text)
	check("空欄で確定すると台本の合図の項目がなくなる",
		field.text.is_empty() and tool.doc() == without_signal
			and not JSON.parse_string(editor.gimmick_to_text(tool.doc())).has("result_signal"))
	var embedded := {"long": {"result_signal": " " + "a".repeat(65) + " "},
		"blank": {"result_signal": " "}, "numeric": {"result_signal": 15}, "legacy": before}
	var loaded := Loader.load_gimmicks(["long", "blank", "numeric", "legacy"], embedded)
	check("読み込むときも合図を整え、従来の台本と読み込み元の辞書を保つ",
		loaded[0].result_signal == "a".repeat(64) and not loaded[1].has("result_signal")
			and not loaded[2].has("result_signal") and loaded[3] == before
			and embedded.blank.result_signal == " " and embedded.numeric.result_signal == 15)
	editor.queue_free()
	await process_frame
	print("章に返す合図の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
