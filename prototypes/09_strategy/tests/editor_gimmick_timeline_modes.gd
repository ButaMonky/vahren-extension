# 一つの台本を帯、項目のキー、コマ表で編集し、再生時刻と履歴のつながりを見る。
extends SceneTree

const Keys := preload("res://scripts/keyframes.gd")
var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	await process_frame
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for frame in 4:
		await process_frame
	var tool_number: int = editor._tool_numbers.tool_gimmick
	editor._select_tool(tool_number)
	var tool = editor.tools[tool_number]
	var timeline = tool._timeline
	if not timeline.has_method("set_display_mode"):
		check("帯・項目のキー・コマ表を切り替えられる", false)
	else:
		await _check_views(editor, tool, timeline)
	editor.queue_free()
	await process_frame
	print("台本の表示切り替え：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check_views(editor, tool, timeline) -> void:
	var long_event: int = tool.doc_i
	tool.add_event()
	var short_event: int = tool.doc_i
	var light := {"type": "screen", "darken": [[0.0, 0.0, "inout"], [1.5, 1.0]],
		"tint": [[0.0, "#fefefe"], [1.5, "#446688"]]}
	tool.tracks().assign([light, {"type": "sprite", "anim": "boulder", "fps": 10, "playback": "once",
		"frames": [0, 2, 0], "paths": [[[0.5, 3, 3], [1.5, 5, 4]]]}])
	timeline.size.x = 1050
	tool.select_event(long_event)
	var old_scale: float = timeline.px_per_sec
	tool.select_event(short_event)
	check("短いイベントを選ぶと時間軸が拡大する", timeline.px_per_sec > old_scale * 4.0 and timeline.t_to_x(1.5) > timeline.size.x * 0.65)
	timeline.px_per_sec = 149
	tool.select(0)
	check("同じイベントの編集で手動の拡大率を保つ", timeline.px_per_sec == 149)
	timeline.set_display_mode("keys")
	var dark: int = timeline._rows().find([0, "darken"])
	var tint: int = timeline._rows().find([0, "tint"])
	check("暗さと色合いが独立した行", dark >= 0 and tint >= 0 and dark != tint)
	var tint_before: Array = light.tint.duplicate(true)
	if dark >= 0:
		timeline._press(Vector2(timeline.t_to_x(0.0), timeline.RULER_H + dark * timeline.ROW_H + 5))
		timeline._motion(Vector2(timeline.t_to_x(4.0 / 30.0), 0))
		timeline._release()
	check("暗さのキーだけを1コマ単位で動かせる", is_equal_approx(light.darken[0][0], 4.0 / 30.0) and light.tint == tint_before)
	tool.seek(0.65)
	var old_dark: float = Keys.sample(light.darken, 20.0 / 30.0)
	var old_color: Color = Keys.sample(light.tint, 20.0 / 30.0)
	var witnesses := [0.3, 0.5, 0.9, 1.25]
	var before_curve := witnesses.map(func(t): return Keys.sample(light.darken, t))
	tool._add_all_property_keys()
	check("全項目のキーを押したコマに追加する",
		light.darken.size() == 3 and is_equal_approx(light.darken[1][0], 20.0 / 30.0)
		and is_equal_approx(light.darken[1][1], old_dark) and light.tint.size() == 3)
	check("色合いは同じコマの色に丸めて記録", light.tint[1][1] == "#" + old_color.to_html(false))
	var unchanged := true
	for i in witnesses.size():
		unchanged = unchanged and absf(float(Keys.sample(light.darken, witnesses[i])) - float(before_curve[i])) < 0.00001
	check("途中にキーを足しても前後の曲線を保つ", unchanged)
	tool._add_all_property_keys()
	check("同じコマに同じキーを何個も作らない", light.darken.size() == 3 and light.tint.size() == 3)
	editor.undo()
	light = tool.tracks()[0]
	check("全項目を一度で元に戻す", light.darken.size() == 2 and light.tint == tint_before)
	tool.select(1)
	tool._set_timeline_view(2)
	var sheet = tool._frame_sheet
	check("コマ表はトラックと同じ絵の順番を出す", sheet.current_order() == [0, 2, 0])
	sheet.choose_frame(1)
	check("コマを選ぶと地図の再生位置がそのコマになる", is_equal_approx(tool.time, 0.6))
	sheet.move_frame(-1)
	check("コマ表の並べ替えがトラックに反映する", tool.tracks()[1].frames == [2, 0, 0])
	tool._set_timeline_view(0)
	check("帯に戻ってもコマの編集が残る", timeline.visible and not sheet.visible and tool.tracks()[1].frames == [2, 0, 0])
	tool.stop()
