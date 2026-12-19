# #1194: author proofing is read-only until one valid result explicitly opens its editor.
# Test design only until #2484's exact author input helper is in the main branch.
extends "res://tests/acceptance/author_find_scene_by_name_or_id.gd"

const OPEN_1194 := "StoryReviewEventTextOpen"
const DIALOG_1194 := ^"StoryReviewEventTextDialog"
const QUERY_1194 := "StoryReviewEventTextQuery"
const ROWS_1194 := "StoryReviewEventTextRows"
const BODY_1194 := "StoryReviewEventTextBody"
const HINT_1194 := "StoryReviewEventTextHint"
const SCOPE_1194 := "StoryReviewEventTextScope"
const REPEATED_1194 := "門で会う"
const MESSAGE_BODY_1194 := REPEATED_1194 + "\n二行目は橋のたもとで。"
const WAV_1194 := "res://assets/sounds/rain_loop.wav"
const CAPTION_AT_1194 := 2.25

var _map1194: Control


func _text1194(id: String, text: String, start: float, layer: int, speaker := "") -> Dictionary:
	var track := {"id": id, "kind": "text", "start": start, "end": start + 1.0,
		"layer": layer, "properties": {"text": text}, "keys": {}}
	if not speaker.is_empty():
		track.speaker = speaker
	return track


func _shot_review1194(id: String, title: String, tracks: Array, next := "done") -> Dictionary:
	return {"id": id, "kind": "shot", "title": title, "next": next,
		"shot": {"duration": 8.0, "layer_order": "free", "tracks": tracks}}


func _seed1194() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var editing := _shot_review1194("editing", "現在の作業", [
		_text1194("original_caption", "現在の本文", 0.0, 1),
		{"id": "ordinary_audio", "kind": "audio", "layer": 2, "source": WAV_1194, "start": 0.0, "end": 5.0}])
	var right := _shot_review1194("right_shot", "右の演出", [
		_text1194("same_caption", REPEATED_1194, CAPTION_AT_1194, 1),
		_text1194("same_message", MESSAGE_BODY_1194, 4.125, 2, "見張り"),
		{"id": "nested_ref", "kind": "composition", "start": 5.0, "end": 7.0, "layer": 3,
			"shot_ref": {"event": "another", "node": "other_shot"}},
		{"id": "embedded", "kind": "composition", "start": 5.0, "end": 7.0, "layer": 4,
			"shot": {"duration": 2.0, "layer_order": "free",
				"tracks": [_text1194("nested_caption", "入れ子非掲載", 0.0, 1)]}}])
	var legacy := _shot_review1194("legacy_shot", "古い演出", [_text1194("legacy_caption", "旧式の覚え書き", 1.5, 1)])
	legacy.shot.erase("layer_order")
	data.intro_events = {}
	data.events = [
		{"id": "review", "name": "作者の見直し", "start": "start", "nodes": [
			{"id": "start", "kind": "choice", "title": "門の分岐", "text": "どちらへ？",
				"options": [{"label": "左へ", "value": "left", "next": "left_dialogue"},
					{"label": "右へ", "value": "right", "next": "right_shot"}]},
			editing,
			{"id": "left_dialogue", "kind": "dialogue", "title": "左の会話", "next": "done",
				"lines": [{"speaker": "番人", "text": "別の台詞"}, {"speaker": "舟守", "text": REPEATED_1194}]},
			right, legacy,
			{"id": "legacy_dialogue", "kind": "dialogue", "title": "旧会話", "next": "done",
				"speaker": "古い番人", "text": "旧一行の本文"},
			{"id": "lua", "kind": "lua_effect", "title": "Lua", "next": "done", "lua": "-- 生成非掲載"},
			{"id": "done", "kind": "end", "text": ""}]},
		{"id": "another", "name": "別イベント", "start": "other_shot", "nodes": [
			_shot_review1194("other_shot", "参照先", [_text1194("other_caption", "参照非掲載", 0.0, 1)]),
			{"id": "done", "kind": "end", "text": ""}]}]
	return data


func _dirty_review1194(author: Control) -> Dictionary:
	var shared: Object = author.get("edit_state")
	var shots: Dictionary = shared.get("dirty_shots")
	return {"shots": shots.duplicate(true), "other": bool(shared.get("other_dirty"))}


func _snap_review1194(author: Control, board: Control) -> Dictionary:
	var snap: Dictionary = _snapshot1188(author, board)
	var canvas := board.get("_canvas") as Control
	var cached: Dictionary = canvas.get("_sounds")
	var voice := author.get("_voice_preview") as AudioStreamPlayer
	snap["sounds"] = cached.duplicate()
	snap["shared_dirty"] = _dirty_review1194(author)
	snap["preview_playing"] = bool(board.get("_playing"))
	snap["voice_player"] = voice
	snap["voice_stream"] = voice.stream if voice != null else null
	snap["voice_playing"] = voice != null and voice.playing
	return snap


func _open_review1194(author: Control, launch: Button) -> ConfirmationDialog:
	if not await _press1188(launch):
		return null
	var dialog := author.get_node_or_null(DIALOG_1194) as ConfirmationDialog
	if dialog == null or not dialog.visible or not dialog.is_embedded() or Window.get_focused_window() != dialog:
		return null
	return dialog


func _results1194(dialog: ConfirmationDialog) -> ItemList:
	return dialog.find_child(ROWS_1194, true, false) as ItemList


func _query_review1194(dialog: ConfirmationDialog, words: String) -> bool:
	var field := dialog.find_child(QUERY_1194, true, false) as LineEdit
	return field != null and await _query1188(field, words)


func _data_rows1194(list: ItemList) -> Array[int]:
	var indices: Array[int] = []
	if list == null:
		return indices
	for i in list.item_count:
		var meta: Variant = list.get_item_metadata(i)
		if meta is Dictionary and meta.get("kind") in ["dialogue", "caption", "message"]:
			indices.append(i)
	return indices


func _match1194(list: ItemList, scene: String, kind: String, locator: Variant) -> int:
	var at := -1
	for i in _data_rows1194(list):
		var meta: Dictionary = list.get_item_metadata(i)
		if meta.get("scene") != scene or meta.get("kind") != kind:
			continue
		if not (meta.get("line") == locator if kind == "dialogue" else meta.get("track") == locator):
			continue
		if at >= 0:
			return -1
		at = i
	return at


func _group_is_immediately_before1194(list: ItemList, first_row: int, scene: String, visible_label: String) -> bool:
	if first_row <= 0:
		return false
	var prev: Variant = list.get_item_metadata(first_row - 1)
	return prev is Dictionary and prev.get("kind") == "group" and prev.get("scene") == scene \
		and list.get_item_text(first_row - 1).contains(visible_label)


func _same_words1194(list: ItemList) -> bool:
	var left := _match1194(list, "left_dialogue", "dialogue", 1)
	var right := _match1194(list, "right_shot", "caption", "same_caption")
	var message := _match1194(list, "right_shot", "message", "same_message")
	if _data_rows1194(list).size() != 3 or left < 0 or right < 0 or message != right + 1:
		return false
	if not _group_is_immediately_before1194(list, left, "left_dialogue", "左の会話") \
			or not _group_is_immediately_before1194(list, right, "right_shot", "右の演出"):
		return false
	for i in [left, right, message]:
		if not list.get_item_text(i).contains(REPEATED_1194):
			return false
	return list.get_item_text(left).contains("舟守") and list.get_item_text(left).contains("2") \
		and list.get_item_text(right).contains("same_caption") and list.get_item_text(right).contains("2.25") \
		and list.get_item_text(message).contains("same_message") and list.get_item_text(message).contains("見張り") \
		and list.get_item_text(message).contains("4.125")


func _select1194(list: ItemList, scene: String, kind: String, locator: Variant) -> bool:
	var row := _match1194(list, scene, kind, locator)
	return row >= 0 and await _row1188(list, row)


func _chosen_dialogue1194(author: Control) -> bool:
	var node: Dictionary = author.call("_node")
	var fields := author.get("_fields") as Control
	var editor := fields.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	return node.get("id") == "left_dialogue" and int(author.get("_dialogue_index")) == 1 \
		and editor != null and editor.is_visible_in_tree() and editor.text == REPEATED_1194


func _chosen_caption1194(author: Control, board: Control) -> bool:
	var node: Dictionary = author.call("_node")
	var origin: Dictionary = board.get("_origin")
	var model: Dictionary = board.get("shot")
	var index := int(board.get("selected"))
	if node.get("id") != "right_shot" or origin != {"event": "review", "node": "right_shot"} \
			or not is_same(model, node.get("shot")) or index < 0 or index >= model.tracks.size() \
			or model.tracks[index].id != "same_caption" or not is_equal_approx(float(board.get("time")), CAPTION_AT_1194):
		return false
	var canvas := board.get("_canvas") as Control
	var pose: Dictionary = canvas.get("_pose")
	for frame: Dictionary in pose.get("texts", []):
		if frame.get("id") == "same_caption" and frame.get("pose", {}).get("text") == REPEATED_1194:
			return true
	return false


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		await _done1194(3, {"hold": "isolated author verification needs Dummy audio"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var map := Editor.new()
	_map1194 = map
	map.initial_data = _seed1194()
	root.add_child(map)
	var author: Control = map._open_events("review", "start")
	await _quiet1188()
	if author == null or not await _choose_existing1188(author):
		await _done1194(3, {"hold": "ordinary author scene list did not reach the editing comparison"})
		return
	var board := author.get("_shot") as Control
	if board == null or not board.is_visible_in_tree():
		await _done1194(3, {"hold": "existing cutscene editor not visible"})
		return
	board.call("seek", 1.25)
	await _quiet1188()
	var add := board.find_child("StoryShortTextAdd", true, false) as Button
	if not await _press1188(add):
		await _done1194(3, {"hold": "ordinary short-text operation did not establish an unsaved edit"})
		return
	var canvas := board.get("_canvas") as Control
	var audio := canvas.call("_audio_source_stream", WAV_1194) as AudioStream
	var before := _snap_review1194(author, board)
	var scenario: Dictionary = author.get("scenario")
	var legacy: Dictionary = scenario.events[0].nodes[4].shot
	if audio == null or not before.sounds.values().has(audio) or not bool(before.dirty) \
			or int(before.history.position) != 1 or not is_equal_approx(float(before.time), 1.25) \
			or not before.shared_dirty.shots.has(["review", "editing"]) \
			or legacy.has("layer_order") or before.preview_playing or before.voice_playing:
		await _done1194(3, {"hold": "comparison needs an unsaved edit, stopped author audio cache and untouched legacy shot"})
		return
	var launch := author.find_child(OPEN_1194, true, false) as Button
	if launch == null:
		await _done1194(1, {"only_proofreading_list_missing": true, "original_author_operation": true,
			"untouched_legacy": true})
		return
	var dialog := await _open_review1194(author, launch)
	if dialog == null:
		await _done1194(3, {"hold": "ordinary proofing button did not own the visible dialog"})
		return
	var list := _results1194(dialog)
	var scope := dialog.find_child(SCOPE_1194, true, false) as Label
	if list == null or scope == null or not scope.is_visible_in_tree() or not scope.text.contains("参照") \
			or not scope.text.contains("Lua") or not scope.text.contains("再生順") \
			or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "initial proofing must explain the read-only scope without opening any shot"})
		return
	if not await _query_review1194(dialog, REPEATED_1194) or not _same_words1194(list) \
			or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "same text must remain three distinct, grouped data rows"})
		return
	var body := dialog.find_child(BODY_1194, true, false) as TextEdit
	var message := _match1194(list, "right_shot", "message", "same_message")
	if body == null or not body.is_visible_in_tree() or body.editable or body.text != REPEATED_1194 \
			or list.is_selected(message) or not await _select1194(list, "right_shot", "message", "same_message") \
			or body.text != MESSAGE_BODY_1194 or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "actual message selection must show its whole multi-line body in the read-only field"})
		return
	for excluded: String in ["参照非掲載", "入れ子非掲載", "生成非掲載"]:
		if not await _query_review1194(dialog, excluded) or not _data_rows1194(list).is_empty() \
				or _snap_review1194(author, board) != before:
			await _done1194(3, {"hold": "search expanded an excluded source or changed author state"})
			return
	if not await _query_review1194(dialog, "旧一行の本文") \
			or _match1194(list, "legacy_dialogue", "dialogue", 0) < 0 \
			or scenario.events[0].nodes[5].has("lines") or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "old one-line dialogue should be read without migrating it"})
		return
	if not await _query_review1194(dialog, "旧式の覚え書き") \
			or not await _select1194(list, "legacy_shot", "caption", "legacy_caption"):
		await _done1194(3, {"hold": "legacy disconnected shot must be visible in the list"})
		return
	var old_index := _match1194(list, "legacy_shot", "caption", "legacy_caption")
	if not _group_is_immediately_before1194(list, old_index, "legacy_shot", "未接続"):
		await _done1194(3, {"hold": "legacy grouping must visibly identify the disconnected shot"})
		return
	var hint := dialog.find_child(HINT_1194, true, false) as Label
	_key1188(root, KEY_ENTER)
	await _quiet1188()
	if not is_instance_valid(dialog) or hint == null or not hint.text.contains("旧") \
			or not dialog.get_ok_button().disabled or legacy.has("layer_order") \
			or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "legacy result should explain why it cannot open and must stay unchanged"})
		return
	var cancellations: Array[int] = []
	dialog.canceled.connect(func() -> void: cancellations.append(1))
	if not await _press1188(dialog.get_cancel_button()) or cancellations != [1] \
			or is_instance_valid(dialog) or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "actual Cancel must retire its dialog without editing author state"})
		return
	dialog = await _open_review1194(author, launch)
	if dialog == null or not await _query_review1194(dialog, REPEATED_1194) \
			or not await _select1194(_results1194(dialog), "left_dialogue", "dialogue", 1) \
			or _snap_review1194(author, board) != before:
		await _done1194(3, {"hold": "selecting a result alone must not already jump or mutate"})
		return
	if not await _press1188(dialog.get_ok_button()) or is_instance_valid(dialog) \
			or not _chosen_dialogue1194(author) or scenario != before.scenario \
			or _dirty_review1194(author) != before.shared_dirty:
		await _done1194(3, {"hold": "explicit left confirmation must open the actual second dialogue row"})
		return
	dialog = await _open_review1194(author, launch)
	if dialog == null or not await _query_review1194(dialog, REPEATED_1194) \
			or not await _select1194(_results1194(dialog), "right_shot", "caption", "same_caption") \
			or not _chosen_dialogue1194(author):
		await _done1194(3, {"hold": "caption result remains distinct from the same dialogue text"})
		return
	if not await _press1188(dialog.get_ok_button()) or is_instance_valid(dialog) \
			or not _chosen_caption1194(author, board) or scenario != before.scenario or legacy.has("layer_order") \
			or _dirty_review1194(author) != before.shared_dirty:
		await _done1194(3, {"hold": "explicit right confirmation must open the actual caption band and its time"})
		return
	await _done1194(0, {"real_author_inputs": true, "same_text_distinct_groups": true, "read_only_filter_cancel": true,
		"legacy_unreachable_read_only": true, "legacy_dialogue_no_migration": true, "outside_sources_excluded": true,
		"same_audio_cache_on_reading": true, "ordinary_dialogue_row": true, "ordinary_caption_band_time_and_sample": true,
		"whole_multi_line_body_read_only": true,
		"scenario_saved": false, "actual_speaker_sound": false, "physical_pixels": false})


func _done1194(code: int, result: Dictionary) -> void:
	var instance := _map1194.get_instance_id() if is_instance_valid(_map1194) else 0
	if is_instance_valid(_map1194):
		_map1194.free()
	await process_frame
	result["retired"] = instance == 0 or not is_instance_id_valid(instance)
	var accepted: bool = bool(result.retired) and code in [0, 1]
	print(("REVIEW1194_RESULT " if accepted else "REVIEW1194_HOLD ") + JSON.stringify(result))
	quit(code if accepted else 3)
