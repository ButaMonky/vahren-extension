# 作者の下見で案内と操作が一致し、選び直しても作品や履歴を変えないことを確認する。
extends "res://tests/editor_cutscene_object_guide.gd"

const CommonOpsGuide := preload("res://scripts/strategy/cutscene_common_ops.gd")
const OVERLAP_HINT := "重なった絵は、同じ場所をもう一度クリックすると、奥の絵を順に選べます。"


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or CommonOpsGuide.enabled(CommonOpsGuide.ALT):
		await _stop1200(3, {"why": "requires the isolated default input settings and Dummy audio"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var dir := ProjectSettings.globalize_path("user://dot1-overlap-guide-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		await _stop1200(3, {"why": "cannot prepare the reused private portrait fixture"})
		return
	_shot = _fixture(dir)
	if _failed != 0:
		await _stop1200(3, {"why": "the ordinary portrait fixture did not load"})
		return
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work._show_aux_bars(true)
	_work.select_track(_index(REAR))
	_work.seek(PLAYHEAD)
	for frame in range(6):
		await process_frame
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	var button := _work.find_child("StoryObjectGuideMode", true, false) as CheckButton
	if _guide == null or not _guide.is_visible_in_tree() or _guide.get_viewport() != root \
			or button == null or not button.is_visible_in_tree() or not button.button_pressed \
			or button.disabled or button.text != "直接操作":
		await _stop1200(3, {"why": "the ordinary toolbar or its preview is unavailable"})
		return
	var front := _item(FRONT)
	if front.is_empty() or _item(REAR).is_empty():
		await _stop1200(3, {"why": "the displayed preview has no real overlap fixture"})
		return
	# 一枚絵の立ち絵は絵の中央が中心座標の点（回転のアンカー）なので、選んだ後に同じ点を押すとアンカーをつかむ。
	# 共通の補助と同じく、中央から真下へ外した絵の上（二枚が重なる所）を押す。
	var point := _body(front)
	var hits: PackedStringArray = _guide.call("hit_test", point)
	var anchor: Dictionary = _guide.call("_anchor_at", point)
	if hits != PackedStringArray([FRONT, REAR]) or not anchor.is_empty():
		await _stop1200(3, {"why": "not the shared portrait body", "hits": Array(hits), "anchor": anchor})
		return
	var toolbar_hint := button.get_tooltip(button.size * 0.5)
	var preview_hint := _guide.get_tooltip(point)
	var before := _shot.duplicate(true)
	var history := _work.get_edit_history().duplicate(true)
	var selected_ids: Array[String] = []
	var inputs: Array[String] = []
	var probe := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			inputs.append(("press" if event.pressed else "release") + ("/alt" if event.alt_pressed else "/plain"))
	_guide.gui_input.connect(probe)
	for alt: bool in [false, true, false, false]:
		_click(_screen(point), false, alt)
		await process_frame
		var selected := _selected_id()
		var guide_ids: PackedStringArray = _guide.get("selected")
		if not _work._band_selection.has(selected) or guide_ids != PackedStringArray([selected]):
			await _stop1200(3, {"why": "preview and the normal timeline did not select the same band", "id": selected})
			return
		selected_ids.append(selected)
	_guide.gui_input.disconnect(probe)
	var expected_events := ["press/plain", "release/plain", "press/alt", "release/alt",
		"press/plain", "release/plain", "press/plain", "release/plain"]
	if inputs != expected_events or selected_ids != [FRONT, FRONT, REAR, FRONT] \
			or _shot != before or _work.get_edit_history() != history or _work.time != PLAYHEAD:
		await _stop1200(3, {"why": "click route, selection order or edit protection", "ids": selected_ids, "inputs": inputs,
			"same_shot": _shot == before, "same_history": _work.get_edit_history() == history, "at": _work.time})
		return
	if not toolbar_hint.contains("移動・拡大・回転") or not preview_hint.contains("Alt＋ドラッグで拡大") \
			or not preview_hint.contains("Shift＋ドラッグで吸着"):
		await _stop1200(3, {"why": "older transform and snapping help is no longer available"})
		return
	var hints := [toolbar_hint.contains(OVERLAP_HINT), preview_hint.contains(OVERLAP_HINT)]
	var data := {"toolbar": toolbar_hint, "preview": preview_hint, "help": hints, "ids": selected_ids, "inputs": inputs,
		"same_shot_history_and_time": true, "selection_matches_timeline": true, "physical": false, "saved_shot": false}
	var only_old_help_missing := hints == [false, false]
	await _stop1200(1 if only_old_help_missing else (0 if hints == [true, true] else 3), data)


func _stop1200(status: int, result: Dictionary) -> void:
	var board_id: int = _work.get_instance_id() if is_instance_valid(_work) else 0
	if is_instance_valid(_work):
		_work.free()
	await process_frame
	result.retired = board_id == 0 or not is_instance_id_valid(board_id)
	print(("OVERLAP1200_RESULT " if status in [0, 1] and result.retired else "OVERLAP1200_HOLD ")
		+ JSON.stringify(result))
	quit(status if result.retired else 3)
