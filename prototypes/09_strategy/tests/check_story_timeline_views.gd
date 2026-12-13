extends "res://tests/check_story_editor.gd"

const PORTRAIT_CHANNELS := [
	"x", "y", "scale", "opacity", "rotation", "clip", "expression", "mouth", "facing", "silhouette",
	"expression_motion", "expression_progress", "gaze_motion", "gaze_progress", "blink_motion", "blink_progress",
	"mouth_open_motion", "mouth_open_progress", "figure_outline_size", "figure_outline_color",
]


func _run() -> void:
	var workshop := MapEditor.new()
	workshop.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(workshop)
	await process_frame
	workshop._open_events()
	var editor: Control = workshop.get_child(workshop.get_child_count() - 1)
	var panel = editor._shot
	panel.select_track(1)
	var track: Dictionary = panel.shot.tracks[1]
	var originally: Array = track.keys.x[0].duplicate(true)
	_check(panel._timeline_scroll.visible and not panel._frame_table.visible, "開いたときは帯")
	var display: OptionButton = panel.find_child("StoryTimelineDisplay", true, false)
	display.select(1)
	display.item_selected.emit(1)
	await process_frame
	var channels: Array = panel._current_channels()
	_check(panel._timeline.visible and panel._track_picker.selected == 1
		and channels == PORTRAIT_CHANNELS, "立ち絵の全項目を独立した列で表示")
	var row: int = channels.find("x")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	var row_center: float = panel.Timeline.HEADER + (row + 0.5) * panel.Timeline.ROW
	mouse.position = Vector2(panel._timeline.pixel(0.0), row_center)
	panel._timeline._gui_input(mouse)
	mouse.pressed = false
	panel._timeline._gui_input(mouse)
	_check(panel.channel == "x" and panel.selected_key == 0, "項目のタイムラインでキーを選べる")
	_scrub(panel._timeline, 1.6, 0.45)
	_check(absf(panel.time - 0.45) < 0.002
		and is_equal_approx(panel._canvas._pose.portraits[0].pose.x,
			panel.Cuts.sample(panel.shot, 0.45).portraits[0].pose.x), "逆方向にドラッグすると下見も戻る")
	panel.seek(0.8)
	var expected: Dictionary = panel._canvas._pose.portraits[0].pose
	var added := false
	for node in panel._fields.get_children():
		if node is Button and node.text == "全項目にキーを足す":
			node.pressed.emit()
			added = true
			break
	var complete := added
	for prop: String in panel._current_channels():
		var found := false
		for key: Array in track.keys.get(prop, []):
			if is_equal_approx(float(key[0]), 0.8):
				if expected[prop] is Color:
					# 輪郭色はキーのHTML表記と下見のRGBAを照合する。
					var html := str(key[1])
					found = Color.html_is_valid(html) and Color.html(html).is_equal_approx(expected[prop])
				elif expected[prop] is String:
					found = key[1] == expected[prop] and key[2] == "step"
				else:
					found = is_equal_approx(float(key[1]), expected[prop])
		complete = complete and found
	_check(complete, "現在の項目の値をキーとして保存し、動作・表情は瞬時切替")
	_check(track.keys.x[0] == originally, "既存の区間のキーと設定は維持")
	var snapshot: Dictionary = track.keys.duplicate(true)
	panel._insert_keys(panel._current_channels())
	_check(snapshot == track.keys, "同じ時点に一括で追加してもキーを重複させない")
	display.select(2)
	display.item_selected.emit(2)
	await process_frame
	var table: Tree = panel._frame_table
	_check(table.visible and not panel._timeline_scroll.visible and table.columns == 4,
		"コマ表は時刻・項目・値・変わり方を表示")
	var item := table.get_root().get_first_child()
	var previous := -1.0
	var ordered := true
	var target: TreeItem
	while item != null:
		var entry: Array = item.get_metadata(0)
		ordered = ordered and float(entry[0]) >= previous
		previous = entry[0]
		if entry[1] == "facing" and is_equal_approx(previous, 0.8):
			target = item
		item = item.get_next()
	_check(ordered and target != null and target.get_text(3) == panel.Terms.text("motion.step"), "コマ表は時刻順で瞬時切替を区別する")
	if target != null:
		target.select(0)
		table.item_selected.emit()
	_check(panel.channel == "facing" and is_equal_approx(panel.time, 0.8), "コマ表の行から時刻と編集項目に移る")
	var file := "user://story-timeline-views-%d.json" % Time.get_ticks_usec()
	var doc := MapEditor.Document.new()
	_check(workshop.doc.save(file) == OK and doc.open(file) == OK
		and doc.data.events[0].nodes[0].shot.tracks[1].keys == track.keys, "一括で追加したキーを保存して開き直す")
	DirAccess.remove_absolute(file)
	workshop.free()
	await process_frame
	print("戦略演出のタイムライン　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
