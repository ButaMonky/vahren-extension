# #1176: author controls and real Canvas samples, deterministic clock input only.
extends "res://tests/editor_issue_1619_band_selection.gd"

const SOURCE := "res://data/strategy/marsh_guardian_loop.json"
const SOURCE_SHA := "36fb1ae276720cbf3fdc7143e398fe36ecca60287c8cbd16a6630ccef57c534e"
const RIG := "res://library/共通/motions/original_marsh_guardian/motion.json"
const RIG_SHA := "84640757daf2373a717c9868c70771164c337678c1ff60aebc3b8681eb6240e1"
const FRONT := "前を向く"
const REAR := "背を向ける"
const CAPTION := "紹介"
const STOP := 4.0
const START := 3.875
const STEP := 0.125
const WAIT := 0.50
var _seen: Dictionary = {}
var _edited := 0


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or FileAccess.get_sha256(SOURCE) != SOURCE_SHA \
			or FileAccess.get_sha256(RIG) != RIG_SHA:
		await _finish1176(3, "Dummy and exact alternate scene and idle rig required")
		return
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var project: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	var event: Dictionary = project.events[0]
	var source: Dictionary = event.nodes[0]
	if event.id != "reed_intro" or source.id != "watch" or source.next != "word" or event.nodes[1].kind != "dialogue":
		await _finish1176(3, "watch followed by normal dialogue")
		return
	var shot: Dictionary = source.shot.duplicate(true)
	var stops: Array = shot.markers.filter(func(row: Dictionary) -> bool: return float(row.time) == STOP)
	if stops.size() != 1 or shot.tracks[0].id != FRONT or shot.tracks[1].id != REAR \
			or shot.tracks[0].source != RIG or shot.tracks[1].source != RIG \
			or shot.tracks[0].properties.clip != "idle" or shot.tracks[1].properties.clip != "idle":
		await _finish1176(3, "stock stop location and two idle portraits")
		return
	stops[0].kind = "stop"
	stops[0].preview_wait = 0.20
	shot.tracks[0].run_during_wait = true
	if not Board.Cuts.validate(shot).is_empty():
		await _finish1176(3, "independent author fixture validation")
		return
	_board.edit_shot(shot)
	await process_frame
	await process_frame
	_board.edited.connect(func() -> void: _edited += 1)
	var before: Dictionary = _board.shot.duplicate(true)
	var history: Dictionary = _board.get_edit_history().duplicate(true)
	if not await _show_aux1176():
		await _finish1176(3, "Other menu must reveal the ordinary marker toolbar")
		return
	var popup := _board.find_child("StoryMarkerOptionsPopup", true, false) as PopupPanel
	var entry := _board.find_child("StoryMarkerOptions", true, false) as Button
	var skip := _board.find_child("TimelineSkipWaits", true, false) as CheckBox
	if entry == null or popup == null or skip == null or not entry.is_visible_in_tree() or entry.disabled:
		await _finish1176(3, "ordinary marker popup controls")
		return
	entry.pressed.emit()
	await process_frame
	if not popup.visible or not skip.is_visible_in_tree() or skip.button_pressed:
		await _finish1176(3, "real marker popup opening")
		return
	popup.hide()
	if not _start1176(_board._play) or not _board._preview_clock.waiting or not is_equal_approx(_board.time, STOP):
		await _finish1176(3, "default arrival")
		return
	_board._process(WAIT)
	if not _gate1176("default_timed", not _board._preview_clock.waiting and is_equal_approx(_board.time, STOP)):
		await _finish1176(3, "default timed wait must release")
		return
	skip.button_pressed = true
	if not _start1176(_board._play):
		await _finish1176(3, "skip start")
		return
	_board._process(0.25)
	if not _gate1176("skip_passed", _board._preview_stops.is_empty() and not _board._preview_clock.waiting and _board.time > STOP):
		await _finish1176(3, "existing skip must pass")
		return
	_board.pause()
	skip.button_pressed = false
	if _edited != 0 or _board.shot != before or _board.get_edit_history() != history:
		await _finish1176(3, "stock modes must not change work")
		return
	entry.pressed.emit()
	await process_frame
	var manual := popup.find_child("TimelineManualPreviewWait", true, false) as CheckBox
	if manual == null and popup.visible:
		await _finish1176(1, "only manual author wait control is missing")
		return
	if manual == null or not popup.visible or not manual.is_visible_in_tree() or manual.disabled or manual.button_pressed:
		await _finish1176(3, "manual is opt-in in the actual marker popup")
		return
	manual.button_pressed = true
	popup.hide()
	if not _start1176(_board._play) or not _board._preview_clock.waiting:
		await _finish1176(3, "manual arrival")
		return
	var arrival := _sample1176()
	_board._process(WAIT)
	var held := _sample1176()
	if not _gate1176("manual_motion", _board._preview_clock.waiting and is_equal_approx(_board.time, STOP) \
			and arrival.size() == 3 and held.size() == 3 and is_equal_approx(held[0] - arrival[0], WAIT) \
			and is_equal_approx(held[1], arrival[1]) and is_equal_approx(held[2], arrival[2])):
		await _finish1176(3, "only the marked idle portrait may advance while waiting")
		return
	_board._play.pressed.emit()
	_board._process(STEP)
	if not _gate1176("explicit_continue", not _board._preview_clock.waiting and is_equal_approx(_board.time, STOP + STEP)):
		await _finish1176(3, "explicit Continue must release exactly once")
		return
	_board.pause()
	entry.pressed.emit()
	await process_frame
	skip.button_pressed = true
	if not popup.visible or not manual.button_pressed or not manual.disabled:
		await _finish1176(3, "skip must disable the opt-in without modifying the project")
		return
	popup.hide()
	if not _start1176(_board._play):
		await _finish1176(3, "opt-in with skip start")
		return
	_board._process(0.25)
	if not _gate1176("skip_overrides_opt_in", _board._preview_stops.is_empty() and not _board._preview_clock.waiting and _board.time > STOP):
		await _finish1176(3, "existing skip must override opt-in")
		return
	_board.pause()
	skip.button_pressed = false
	_board._panel_layout._set_open("player", true)
	await process_frame
	await process_frame
	entry.pressed.emit()
	await process_frame
	if not popup.visible or not manual.disabled:
		await _finish1176(3, "visible separate display makes the main-only option unavailable")
		return
	popup.hide()
	if not _board._scene_player.is_visible_in_tree() or not manual.button_pressed \
			or not _start1176(_board._scene_player.play) or not _board._preview_clock.waiting:
		await _finish1176(3, "ordinary separate display must reach the same stop despite the author option")
		return
	_board._process(WAIT)
	if not _gate1176("other_display_timed", not _board._preview_clock.waiting and is_equal_approx(_board.time, STOP)) \
			or _edited != 0 or _board.shot != before or _board.get_edit_history() != history \
			or FileAccess.get_sha256(SOURCE) != SOURCE_SHA or FileAccess.get_sha256(RIG) != RIG_SHA:
		await _finish1176(3, "other display must retain timed mode and no work changes")
		return
	await _finish1176(0, "author-only click wait and same-scene protections")


# MenuButton.show_popup and its real PopupMenu index route; no hidden toolbar shortcut.
func _show_aux1176() -> bool:
	var menu_row := _board.find_child("StoryMainMenu", true, false) as Control
	if menu_row == null or _board._timeline_actions.is_visible_in_tree():
		return false
	for child: Node in menu_row.get_children():
		var button := child as MenuButton
		if button == null or button.text != "その他":
			continue
		if not button.is_visible_in_tree() or button.disabled:
			return false
		button.show_popup()
		await process_frame
		var menu := button.get_popup()
		if not menu.visible:
			return false
		for i in menu.item_count:
			if menu.get_item_text(i) != "補助操作バーを表示":
				continue
			if menu.is_item_disabled(i) or menu.is_item_checked(i):
				return false
			menu.index_pressed.emit(i)
			menu.hide()
			await process_frame
			return _board._timeline_actions.is_visible_in_tree()
		menu.hide()
		return false
	return false


func _start1176(play: Button) -> bool:
	_board.pause()
	_board.seek(START)
	play.pressed.emit()
	_board.set_process(false)
	if not _board._playing:
		return false
	_board._process(STEP)
	return true


func _sample1176() -> PackedFloat64Array:
	var pose: Dictionary = _board._canvas._pose
	var times := {}
	for frame: Dictionary in pose.get("portraits", []) + pose.get("texts", []):
		times[frame.id] = float(frame.offset)
	if not times.has_all([FRONT, REAR, CAPTION]):
		return PackedFloat64Array()
	return PackedFloat64Array([times[FRONT], times[REAR], times[CAPTION]])


func _gate1176(label: String, passed: bool) -> bool:
	_seen[label] = {"passed": passed, "at": _board.time, "waiting": _board._preview_clock.waiting,
		"elapsed": _board._preview_clock.e, "source_offsets": Array(_sample1176())}
	return passed


func _finish1176(status: int, reason: String) -> void:
	var id := 0
	if is_instance_valid(_board):
		id = _board.get_instance_id()
		_board.end_edit_session()
		_board.queue_free()
		await process_frame
		await process_frame
	var retired := id == 0 or not is_instance_id_valid(id)
	var result := status if retired else 3
	print("AUTHOR_1176_MANUAL_WAIT ", JSON.stringify({"status": result, "reason": reason, "cases": _seen,
		"board_retired": retired, "synthetic_controls": true, "rendered_pixels": false, "saved": false}))
	quit(result)
