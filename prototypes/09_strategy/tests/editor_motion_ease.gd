# イージングのパネルで区間と取っ手を編集し、再生位置と履歴の合図を確かめる。
extends SceneTree

const PANEL = "res://scripts/editor/motion_ease_editor.gd"
var passed := 0
var failed := 0
var changes: Array = []
var edits: Array[String] = []


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	if not ResourceLoader.exists(PANEL):
		check("イージングの編集パネルがある", false)
		_finish()
		return
	var editor = load(PANEL).new()
	root.add_child(editor)
	editor.changed.connect(func(kind: String, handles: Array) -> void:
		changes.append([kind, handles]))
	editor.edit_started.connect(func() -> void: edits.append("start"))
	editor.edit_finished.connect(func() -> void: edits.append("end"))
	editor.set_segment("step")
	await process_frame
	var preset: OptionButton = editor.get_node("MotionEasePreset")
	check("瞬時切り替えの種類を復元", preset.get_selected_metadata() == "step")
	check("区間を表示するだけで履歴を書かない", edits.is_empty() and changes.is_empty())
	preset.select(5)
	preset.item_selected.emit(5)
	check("ベジェを選ぶと取っ手が用意される", changes.size() == 1 and changes[0][0] == "curve" and changes[0][1].size() == 4)
	check("プリセット1回で1つの履歴", edits == ["start", "end"])
	var field := editor.find_child("MotionEaseHandle0", true, false) as SpinBox
	field.value = 0.75
	check("数値も曲線に反映する", changes.size() == 2 and is_equal_approx(changes[1][1][0], 0.75))
	check("後の編集で前の値を書き換えない", changes[0][1][0] != changes[1][1][0])
	editor.set_progress(0.4)
	var playhead: Label = editor.get_node("MotionEaseProgress")
	check("再生位置を移しても曲線の設定を書き換えない", changes.size() == 2 and playhead.text.contains("40"))
	editor.set_segment("curve", [0.25, 0.30, 0.70, 0.8])
	var graph = editor.get_node("MotionEaseGraph")
	await process_frame
	var position: Vector2 = graph.plot_position(Vector2(0.25, 0.30))
	_send_pointer(graph, position, true)
	_move_pointer(graph, graph.plot_position(Vector2(0.2, 0.6)))
	_move_pointer(graph, graph.plot_position(Vector2(0.3, 0.9)))
	_send_pointer(graph, graph.plot_position(Vector2(0.3, 0.9)), false)
	check("曲線の取っ手をドラッグすると連続で反映", changes.size() == 4 and absf(changes.back()[1][1] - 0.9) < 0.001)
	check("取っ手のドラッグを1つの履歴にまとめる", edits == ["start", "end", "start", "end", "start", "end"])
	editor.free()
	_finish()


func _send_pointer(node: Control, position: Vector2, pressed: bool) -> void:
	var input := InputEventMouseButton.new()
	input.button_index = MOUSE_BUTTON_LEFT
	input.pressed = pressed
	input.position = position
	node._gui_input(input)


func _move_pointer(node: Control, position: Vector2) -> void:
	var input := InputEventMouseMotion.new()
	input.button_mask = MOUSE_BUTTON_MASK_LEFT
	input.position = position
	node._gui_input(input)


func _finish() -> void:
	print("イージングの編集：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
