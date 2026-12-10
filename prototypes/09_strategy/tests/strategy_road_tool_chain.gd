# #851：道を引く道具の決まり。押した拠点が始点、次に押した拠点とつなぎ、つないだ先が次の始点。
# 始点をもう一度押しても始点のまま。右クリック・Esc・何も無い所で始点を外す。仮の線と帯の案内。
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
	for x in [400, 700, 1000]:
		editor.map_pressed("", Vector2(x, 420))
	var ids: Array = editor.doc.data.bases.slice(-3).map(func(b: Dictionary) -> String: return String(b.id))
	var a: String = ids[0]
	var b: String = ids[1]
	var c: String = ids[2]
	var roads_before: int = editor.doc.data.roads.size()
	_press(editor, "道を引く")
	_check(editor.action == "road" and editor.selected == c and editor._status.text.contains("始点："), "道を引く道具に替えると、選んでいた拠点（最後に足した拠点）が始点")
	editor.clear_link_start()
	_check(editor.selected.is_empty() and editor._status.text.begins_with("始点の拠点を押して"), "始点を外すと、下の帯に「始点の拠点を押してください」")
	# 作者の点検と同じ A・B・B・C の順。
	editor.map_pressed(a, Vector2.ZERO)
	_check(editor.selected == a and editor._status.text.contains("始点："), "1回目：押した拠点が始点になり、帯に始点の名前")
	editor.map_pressed(b, Vector2.ZERO)
	_check(_has_road(editor, a, b) and editor.selected == b, "2回目：A–B の道ができ、B が次の始点")
	editor.map_pressed(b, Vector2.ZERO)
	_check(editor.selected == b and editor._status.text.contains("のままです"), "3回目：始点をもう一度押しても始点のまま")
	editor.map_pressed(c, Vector2.ZERO)
	_check(_has_road(editor, b, c), "4回目：B–C の道ができる")
	_check(not _has_road(editor, a, c), "A–C の道はできない")
	_check(editor.doc.data.roads.size() == roads_before + 2, "道はちょうど2本増える")
	# 右クリックと Esc で始点を外す。
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	editor.map_canvas._gui_input(right)
	_check(editor.selected.is_empty(), "右クリックで始点を外す")
	editor.map_pressed(a, Vector2.ZERO)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	editor.map_canvas._gui_input(esc)
	_check(editor.selected.is_empty(), "Esc で始点を外す")
	editor.map_pressed(a, Vector2.ZERO)
	editor.map_pressed("", Vector2(5, 5))
	_check(editor.selected.is_empty(), "何も無い所を押すと始点を外す")
	# 仮の線：始点があるときだけマウスの位置を覚える。
	editor.map_pressed(a, Vector2.ZERO)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(300, 300)
	editor.map_canvas._gui_input(motion)
	_check(editor.map_canvas.hover == Vector2(300, 300), "始点があるとマウスまで伸びる仮の線の先を覚える")
	# 同じ2つをもう一度つなぐと外れる。
	editor.map_pressed(b, Vector2.ZERO)
	_check(not _has_road(editor, a, b), "同じ道をもう一度つなぐと外れる")
	# 元に戻す（Ctrl+Z）で1本ずつ戻る。
	editor._change_map_history(false)
	_check(_has_road(editor, a, b), "元に戻すで外した道が戻る")
	_finish()


func _has_road(editor: Control, x: String, y: String) -> bool:
	return [x, y] in editor.doc.data.roads or [y, x] in editor.doc.data.roads


func _finish() -> void:
	root.get_node("Bridge").core = null
	print("道を引く道具　成功 %d、失敗 %d" % [_passed, _failed])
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
