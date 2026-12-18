# Private headless editor UI/logic fixture. It neither saves a work nor renders pixels.
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const PNG := "res://data/strategy/assets/harbor_lantern_keeper.png"
const MOTION := "res://library/共通/motions/workshop_spearman/motion.json"
const PNG_SHA := "5a7316506728cb89d4e5d8b65c0c5836b48377d8cb25c7a8e557feb3f9f8bc36"
const MOTION_SHA := "59162e6cff7fe83daa148d96934642884fda7d3a48c19344332eed8f1dc64b21"
const STILL_EXPRESSION := "警戒"
const ROOT_TEXT := "灯りを見て。<p>"
const RIG_LINE := "灯りが点いた。<p>"
const PNG_LINE := "まだ見える。"
var board: Control
var guards: Dictionary = {}
var presentation: Dictionary = {}
var profile := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	profile = ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var pinned := OS.get_environment("DOT4_STILL_EXPRESSION_PROFILE").simplify_path().trim_suffix("/")
	if OS.get_cmdline_user_args() != PackedStringArray(["--still-png-expression-help"]) \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or pinned.is_empty() or not pinned.is_absolute_path() or profile != pinned:
		print("STILL_EXPRESSION_HOLD isolated headless profile not admitted")
		quit(2)
		return
	root.gui_embed_subwindows = true
	guards.assets_before = _assets_intact()
	if not guards.assets_before:
		await _done()
		return
	board = Board.new()
	root.add_child(board)
	await process_frame

	var work := _work(false)
	guards.valid_open = Cuts.validate(work).is_empty()
	await _open(work, "line")
	guards.aux_menu_delivered = _show_aux_controls()
	await process_frame
	var bar := _find("StoryTransportBar") as Control
	guards.aux_menu_delivered = guards.aux_menu_delivered and bar != null and bar.is_visible_in_tree()
	var before: Dictionary = _model().duplicate(true)
	var still := _find("TextExpression_still") as LineEdit
	var motion := _find("TextExpression_rig") as LineEdit
	guards.unmodified_fields = still != null and still.text == STILL_EXPRESSION and still.editable and still.is_visible_in_tree() \
			and motion != null and motion.text.is_empty() and motion.editable and motion.is_visible_in_tree()
	var hint := _find("TextStillPngExpressionHint") as Label
	presentation.inspector = hint != null and hint.is_visible_in_tree() and "静止PNG" in hint.text and "分割" in hint.text \
			and _shows_asset_step_order(hint.text) and _named_count("TextStillPngExpressionHint") == 1
	guards.no_edit_from_inspection = _model() == before
	guards.expression_line_edit = false
	guards.expression_line_undo = false
	if still != null:
		var expected := before.duplicate(true)
		var caption := _by_id(expected, "line")
		caption.expressions.still = "編集値"
		still.text = "編集値"
		still.text_changed.emit(still.text)
		await process_frame
		guards.expression_line_edit = _model() == expected
		guards.expression_line_undo = bool(board.call("undo_edit")) and _model() == before

	var dialog: AcceptDialog = await _open_paste()
	guards.paste_window = dialog != null
	if dialog != null:
		var help := _help_text(dialog)
		presentation.paste = "動き素材にある表情" in help and "表情は指定できません" in help and "静止PNG" in help \
				and _shows_asset_step_order(help) and "#voice=" in help and "#nowait" in help
		if _fill_paste(dialog, "@動き手:警戒\n灯りが点いた。\n@静止役:警戒\nまだ見える。 #nowait"):
			dialog.confirmed.emit()
			await process_frame
			var current: Dictionary = _model()
			var past_rig := _by_body(current, RIG_LINE)
			var past_png := _by_body(current, PNG_LINE)
			guards.paste_original_behavior = not past_rig.is_empty() and not past_png.is_empty() \
					and past_rig.get("speaker") == "動き手" and past_rig.get("expressions") == {"rig": STILL_EXPRESSION} \
					and past_png.get("speaker") == "静止役" and past_png.get("expressions") == {"still": STILL_EXPRESSION} \
					and current.tracks.size() == before.tracks.size() + 2 and _by_id(current, "line") == _by_id(before, "line")
			guards.paste_undo = bool(board.call("undo_edit")) and _model() == before
		else:
			dialog.canceled.emit()
			await process_frame

	# Switch the same actor through the production file chooser callback; nothing is saved.
	await _open(_work(false), "still")
	var old_still := _by_id(_model(), "still").duplicate(true)
	var old_text := _by_id(_model(), "line").duplicate(true)
	var asset_button := _button_text("素材を選ぶ…")
	if asset_button == null:
		var material := _button_text("▸ 素材と時間")
		if material != null:
			material.pressed.emit()
			await process_frame
			asset_button = _button_text("素材を選ぶ…")
	guards.material_panel_ready = asset_button != null and asset_button.is_visible_in_tree() \
			and _button_text("▾ 素材と時間") != null
	guards.motion_dialog = false
	if guards.material_panel_ready:
		var existing: Array[Node] = board.get_children()
		asset_button.pressed.emit()
		await process_frame
		var chooser := _new_asset_dialog(existing)
		guards.motion_dialog = chooser != null
		if chooser == null:
			await _done() # Do not open another exclusive window after ambiguous lookup.
			return
		if chooser != null:
			chooser.file_selected.emit(ProjectSettings.globalize_path(MOTION))
			await process_frame
			await process_frame
			if is_instance_valid(chooser):
				guards.motion_dialog = false
				await _done() # Failed disposal is HOLD, never reuse or hide it.
				return
			var expected_still := old_still.duplicate(true)
			expected_still.source = MOTION
			var current := _model()
			var pose: Dictionary = Cuts.sample(current, 0.5)
			var replaced: Dictionary = {}
			for item: Dictionary in pose.portraits:
				if item.id == "still":
					replaced = item
			guards.keeps_expression_on_motion_replacement = _by_id(current, "still") == expected_still \
					and _by_id(current, "line") == old_text and replaced.get("source") == MOTION \
					and replaced.get("pose", {}).get("expression") == STILL_EXPRESSION
			board.call("select_track", _index_id(current, "line"))
			await process_frame
			var field := _find("TextExpression_still") as LineEdit
			guards.rig_only_keeps_value_no_png_hint = field != null and field.text == STILL_EXPRESSION \
					and _find("TextStillPngExpressionHint") == null
			guards.motion_undo = bool(board.call("undo_edit")) and _by_id(_model(), "still") == old_still \
					and _by_id(_model(), "line") == old_text

	# Equal display names must keep the stock refusal, not silently pick one.
	await _open(_work(true), "line")
	var ambiguous: Dictionary = _model().duplicate(true)
	var ambiguous_dialog: AcceptDialog = await _open_paste()
	guards.ambiguous_no_mutation = false
	guards.ambiguous_speaker_only_still_works = false
	if ambiguous_dialog != null and _fill_paste(ambiguous_dialog, "@静止役:警戒\n曖昧。"):
		ambiguous_dialog.confirmed.emit()
		await process_frame
		if is_instance_valid(ambiguous_dialog):
			var error := ambiguous_dialog.find_child("TextPasteError", true, false) as Label
			guards.ambiguous_no_mutation = error != null and "立ち絵を一つだけ" in error.text \
					and _model() == ambiguous
			if guards.ambiguous_no_mutation and _fill_paste(ambiguous_dialog, "@静止役\n話し手だけ。 #nowait"):
				ambiguous_dialog.confirmed.emit()
				await process_frame
				var current := _model()
				var speaker_only := _by_body(current, "話し手だけ。")
				guards.ambiguous_speaker_only_still_works = speaker_only.get("speaker") == "静止役" \
						and not speaker_only.has("expressions") and current.tracks.size() == ambiguous.tracks.size() + 1 \
						and _by_id(current, "line") == _by_id(ambiguous, "line")
			if is_instance_valid(ambiguous_dialog):
				ambiguous_dialog.canceled.emit()
				await process_frame
	guards.assets_after = _assets_intact()
	await _done()


func _done() -> void:
	var expected_guards := ["assets_before", "valid_open", "aux_menu_delivered", "unmodified_fields", "no_edit_from_inspection",
			"expression_line_edit", "expression_line_undo", "paste_window", "paste_original_behavior", "paste_undo",
			"material_panel_ready", "motion_dialog", "keeps_expression_on_motion_replacement",
			"rig_only_keeps_value_no_png_hint", "motion_undo", "ambiguous_no_mutation",
			"ambiguous_speaker_only_still_works", "assets_after"]
	var hold := []
	for item: String in expected_guards:
		if guards.get(item) != true:
			hold.append(item)
	if is_instance_valid(board):
		board.call("end_edit_session")
		board.queue_free()
		await process_frame
		await process_frame
		if is_instance_valid(board):
			hold.append("board_owner_alive")
	var red := []
	for item: String in ["inspector", "paste"]:
		if presentation.get(item) != true:
			red.append(item)
	print("STILL_EXPRESSION_RESULT " + JSON.stringify({"checks":guards,"hints":presentation,
			"hold":hold,"red":red,"physical_input":false,"pixels":false,"sound":false,"save":false}))
	quit(2 if not hold.is_empty() else (1 if not red.is_empty() else 0))


func _assets_intact() -> bool:
	return FileAccess.get_sha256(PNG) == PNG_SHA and FileAccess.get_sha256(MOTION) == MOTION_SHA


func _work(duplicate_name: bool) -> Dictionary:
	var tracks := [_actor("still", "静止役", PNG, 1), _actor("rig", "動き手", MOTION, 2),
			{"id":"line","kind":"text","layer":4,"start":0.2,"end":0.8,"source":"",
			"speaker":"静止役","properties":{"text":ROOT_TEXT},"expressions":{"still":STILL_EXPRESSION}}]
	if duplicate_name:
		tracks.append(_actor("still_other", "静止役", PNG, 3))
	return {"duration":3.0,"layer_order":"free","tracks":tracks}


func _actor(id: String, label: String, source: String, layer: int) -> Dictionary:
	return {"id":id,"kind":"portrait","name":label,"layer":layer,"source":source,
			"start":0.0,"end":3.0,"properties":{"x":520.0 + 200.0*(layer - 1),"y":740.0}}


func _open(scene: Dictionary, id: String) -> void:
	board.call("edit_shot", scene)
	board.call("select_track", _index_id(_model(), id))
	await process_frame
	await process_frame


func _model() -> Dictionary:
	return board.get("shot")


func _index_id(model: Dictionary, id: String) -> int:
	var tracks: Array = model.get("tracks", [])
	for i: int in range(tracks.size()):
		if tracks[i].id == id:
			return i
	return -1


func _by_id(model: Dictionary, id: String) -> Dictionary:
	var index := _index_id(model, id)
	return model.tracks[index] if index >= 0 else {}


func _by_body(model: Dictionary, body: String) -> Dictionary:
	for band: Dictionary in model.get("tracks", []):
		if band.kind == "text" and band.get("properties", {}).get("text") == body:
			return band
	return {}


func _find(label: String) -> Node:
	return board.find_child(label, true, false)


func _named_count(label: String) -> int:
	return board.find_children(label, "Label", true, false).size()


func _show_aux_controls() -> bool:
	for node: Node in board.find_children("*", "MenuButton", true, false):
		var button := node as MenuButton
		if button == null or button.text != "その他":
			continue
		var menu := button.get_popup()
		for i: int in range(menu.item_count):
			if menu.get_item_text(i) == "補助操作バーを表示":
				menu.index_pressed.emit(i)
				return true
	return false


func _button_text(label: String) -> BaseButton:
	for node: Node in board.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text == label:
			return button
	return null


func _open_paste() -> AcceptDialog:
	var button := _find("TextLinesPaste") as BaseButton
	if button == null:
		return null
	button.pressed.emit()
	await process_frame
	return _find("TextPasteDialog") as AcceptDialog


func _fill_paste(dialog: AcceptDialog, value: String) -> bool:
	var body := dialog.find_child("TextPasteText", true, false) as TextEdit
	var auto_window := dialog.find_child("TextPasteWindow", true, false) as CheckBox
	if body == null or auto_window == null:
		return false
	auto_window.button_pressed = false
	body.text = value
	return true


func _shows_asset_step_order(copy: String) -> bool:
	var open_section := copy.find("「素材と時間」を開")
	return open_section >= 0 and copy.find("「素材を選ぶ…」") > open_section


func _help_text(dialog: AcceptDialog) -> String:
	for node: Node in dialog.find_children("*", "Label", true, false):
		var label := node as Label
		if label != null and "@話し手" in label.text:
			return label.text
	return ""


func _new_asset_dialog(existing: Array[Node]) -> FileDialog:
	var matches: Array[FileDialog] = []
	for child: Node in board.get_children():
		var chooser := child as FileDialog
		if chooser != null and not existing.has(child) and chooser.visible \
				and chooser.file_mode == FileDialog.FILE_MODE_OPEN_FILE and chooser.access == FileDialog.ACCESS_FILESYSTEM \
				and Array(chooser.filters).any(func(filter: String) -> bool: return filter.begins_with("*.json")):
			matches.append(chooser)
	return matches[0] if matches.size() == 1 else null
