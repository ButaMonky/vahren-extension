# 制作画面の右欄と上段を実際に開き、開閉が編集履歴から独立することを確かめる。
extends SceneTree

const Maker := preload("res://scripts/editor/motion_maker.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const PART_SECTIONS := ["works", "part", "deform", "art", "order", "angle"]

var _ok := 0
var _ng := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, caption: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("NG ", caption)
	return condition

func _settle() -> void:
	for frame in range(4):
		await process_frame

# Godot のビューポートを通し、画面上の見出しをクリックする。
func _click(control: Control) -> void:
	var center := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	root.push_input(motion, true)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = center
		root.push_input(mouse, true)
		await process_frame
	await _settle()

func _node(maker: Maker, id: String) -> Node:
	return maker.find_child(id, true, false)

func _heading(maker: Maker, id: String) -> Button:
	return _node(maker, "MotionInspectorHeader_" + id) as Button

func _body(maker: Maker, id: String) -> VBoxContainer:
	return _node(maker, "MotionInspectorBody_" + id) as VBoxContainer

# 番号でなく保存に使う識別子で既存の選択欄の動作を確かめる。
func _pick(picker: OptionButton, id: String) -> bool:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return true
	return false

func _select_part(maker: Maker) -> void:
	maker.part_id = maker.draft.parts[0].id
	maker._rebuild()
	await _settle()

func _finish(editor: Node) -> void:
	editor.free()
	print("制作画面のまとまり　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	await _select_part(maker)
	var headings_complete := PART_SECTIONS.all(func(id: String):
		return _heading(maker, id) != null and _body(maker, id) != null)
	if not _check(headings_complete, "画像パーツを選ぶと右欄に六つの見出しがある"):
		_finish(editor)
		return
	var selectors := ["MotionEditPhase", "MotionFacingPicker", "MotionExpressionPicker", "MotionMouthPicker"]
	_check(selectors.all(func(id: String): return _node(maker, id) is OptionButton)
		and _node(maker, "MotionToolbarFileDivider") is VSeparator
		and _node(maker, "MotionToolbarToolDivider") is VSeparator,
		"ファイル・表示と編集・道具を区切り、選択欄を集める")
	var name_field := _node(maker, "MotionWorkName") as LineEdit
	_check(name_field != null and _body(maker, "works").is_ancestor_of(name_field)
		and _body(maker, "works").visible, "作品名が先頭の作品欄にある")
	_check(_body(maker, "part").visible and not _body(maker, "deform").visible
		and not _body(maker, "art").visible and not _body(maker, "angle").visible,
		"新しい環境では日常の設定を開き、細かい設定をたたむ")
	var original := maker.draft.duplicate(true)
	var undo_count := maker._undo.size()
	var original_time := maker.playhead
	await _click(_heading(maker, "deform"))
	_check(_body(maker, "deform").is_visible_in_tree() and _heading(maker, "deform").button_pressed,
		"変形をクリックすると同じ欄の設定が開く")
	await _click(_heading(maker, "deform"))
	_check(not _body(maker, "deform").is_visible_in_tree() and maker.draft == original
		and maker._undo.size() == undo_count and maker.playhead == original_time,
		"もう一度でたたみ、作品データ・取り消し・再生位置を変えない")
	await _click(_heading(maker, "art"))
	var picked := _pick(_node(maker, "MotionFacingPicker") as OptionButton, "far")
	await _settle()
	_check(picked and maker.facing == "far" and _body(maker, "art").visible,
		"奥向きへ変更しても絵の欄を開いたままにする")
	maker.part_id = ""
	maker._rebuild()
	await _settle()
	_check(_heading(maker, "bone") != null and _heading(maker, "art") == null,
		"骨を選ぶと骨の設定になり無関係な画像欄を隠す")
	await _select_part(maker)
	_check(_body(maker, "art").visible, "パーツに戻ると絵の開閉を復元する")
	var phase := _node(maker, "MotionEditPhase") as OptionButton
	_pick(phase, "motion")
	await _settle()
	_check(maker.moving and maker._timeline.is_visible_in_tree() and _body(maker, "works").visible,
		"動きでも作品名とタイムラインを操作できる")
	_pick(phase, "setup")
	await _settle()
	_check(not maker.moving and _body(maker, "art").visible, "組み立てへ戻ると絵を開いたままにする")
	name_field = _node(maker, "MotionWorkName") as LineEdit
	name_field.text = "折り畳みを確認した作品"
	name_field.text_submitted.emit(name_field.text)
	_check(maker.draft.name == "折り畳みを確認した作品" and maker._undo.size() == undo_count + 1,
		"作品の名前変更は一回分の編集として扱う")
	maker.undo()
	await _settle()
	_check(maker.draft.name == original.name and _body(maker, "art").visible,
		"名前の取り消しで表示設定を戻さない")
	maker.redo()
	await _settle()
	_check(maker.draft.name == "折り畳みを確認した作品" and _body(maker, "art").visible,
		"名前をやり直しても表示設定を保つ")
	var saved_path := "user://inspector-test-%d.json" % Time.get_ticks_usec()
	maker._save_to(saved_path)
	var saved := Rig.load_file(saved_path)
	_check(saved.get("name") == "折り畳みを確認した作品" and not saved.has("inspector"),
		"通常の作品保存に表示設定を書き込まない")
	maker._load_draft(saved_path)
	await _select_part(maker)
	_check(_body(maker, "art").visible, "作品を開き直しても折り畳みの状態が残る")
	var capture := OS.get_environment("VAHREN_MOTION_INSPECTOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "制作画面を撮影する")
	var second := Maker.new()
	root.add_child(second)
	second.setup(editor)
	await _select_part(second)
	_check(_body(second, "art").visible and not _body(second, "deform").visible,
		"新しい制作画面も保存した開閉を読み込む")
	second.free()
	_finish(editor)
