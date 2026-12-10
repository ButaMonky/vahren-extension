# #850：戦略地図に拠点を足すと、名前の初期値が「拠点1」「拠点2」…と重ならず、
# 足した直後に名前の欄が選ばれた状態になる。Enter で確定するとそのまま次を足せる。
extends SceneTree

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから戦略地図を作る"):
		_finish()
		return
	var editor: Control = game.get_child(game.get_child_count() - 1)
	editor.mark_dirty()
	_press(editor, "新規")
	var warning := _latest(editor, "ConfirmationDialog") as ConfirmationDialog
	if warning != null:
		warning.confirmed.emit()
	await process_frame

	_press(editor, "拠点を足す")
	var names: Array[String] = []
	for x in [400, 700, 1000]:
		editor.map_pressed("", Vector2(x, 420))
		await process_frame
		await process_frame
		var field := editor.find_child("StrategyBaseName", true, false) as LineEdit
		if not _check(field != null, "足した拠点の名前の欄がある（%d）" % x):
			continue
		names.append(field.text)
		_check(field.has_focus(), "足した直後に名前の欄が選ばれている（%s）" % field.text)
		_check(field.get_selected_text() == field.text, "名前がまるごと選ばれていて、打てばすぐ置き換わる（%s）" % field.text)
		field.text_submitted.emit(field.text)
		await process_frame
		_check(not field.has_focus(), "Enter で名前を確定すると欄から抜ける（%s）" % field.text)
		_check(editor.action == "add", "確定のあとも拠点を足す道具のまま（%s）" % field.text)
	_check(names == ["拠点1", "拠点2", "拠点3"], "名前の初期値が重ならない：" + str(names))

	# 名前を付け替えたあとは空いた番号を使う。打った名前と同じ物は避ける。
	var first: Dictionary = editor.doc.data.bases.filter(func(b: Dictionary) -> bool: return b.name == "拠点1")[0]
	first.name = "港町"
	_check(editor.next_base_name() == "拠点1", "空いた「拠点1」を次に使う")
	first.name = "拠点4"
	_check(editor.next_base_name() == "拠点1", "一番小さい空き番号を使う（拠点2・3・4 があれば拠点1）")
	editor.map_pressed("", Vector2(1300, 420))
	var latest := editor.find_child("StrategyBaseName", true, false) as LineEdit
	_check(latest != null and latest.has_focus() and latest.get_selected_text() == "拠点1",
			"同じフレームでも追加した名前欄が入力を受け取れる")
	_check(editor.next_base_name() == "拠点5", "拠点1〜4 が埋まれば拠点5（手で付けた名前とも重ならない）")

	# 選ぶ道具で既にある拠点を選んだときは、名前の欄に勝手に移らない。
	_press(editor, "選ぶ・動かす")
	editor.map_pressed(String(editor.doc.data.bases[-1].id), Vector2(1000, 420))
	await process_frame
	await process_frame
	var picked := editor.find_child("StrategyBaseName", true, false) as LineEdit
	_check(picked != null and not picked.has_focus(), "既にある拠点を選んだだけでは名前の欄を選ばない")
	_finish()


func _finish() -> void:
	root.get_node("Bridge").core = null
	print("拠点の名前の初期値　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _press(node: Node, label: String) -> bool:
	for child in node.find_children("*", "BaseButton", true, false):
		var button := child as BaseButton
		if button.get("text") == label and button.is_visible_in_tree() and not button.disabled:
			if button.toggle_mode:
				button.button_pressed = true
			button.pressed.emit()
			return true
	return false


func _latest(node: Node, kind: String) -> Node:
	var found := node.find_children("*", kind, true, false)
	return found[-1] if not found.is_empty() else null


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
