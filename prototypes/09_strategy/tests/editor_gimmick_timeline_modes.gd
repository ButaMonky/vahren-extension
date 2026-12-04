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
	tool.select(1)
	tool.tracks()[1].fps = 30
	tool._set_timeline_view(2)
	sheet.choose_frame(0)
	var hazard_button := sheet.find_child("GimmickAddFrameHazard", true, false) as Button
	hazard_button.pressed.emit()
	var hazard: Dictionary = tool.tracks()[2]
	check("再生中のコマから地図上の1マス・戦闘の1刻みの判定を作れる",
		hazard.rect == [[3, 3], [3, 3]] and is_equal_approx(hazard.t0 * 30.0, 15.0)
		and is_equal_approx(hazard.t1 * 30.0, 16.0))
	timeline.scroll = 0
	timeline.scroll_row = 0
	timeline.px_per_sec = 120
	var y: float = timeline.RULER_H + 2 * timeline.ROW_H + 5.0
	var left := Vector2(timeline.t_to_x(hazard.t0) + 0.8, y)
	var right := Vector2(timeline.t_to_x(hazard.t1), y)
	check("幅4pxの判定でも左側で移動、右端で伸縮を選べる",
		timeline.hit_kind(left) == "move" and timeline.hit_kind(right) == "end")
	timeline._press(left)
	timeline._motion(left + Vector2(4.0, 0.0))
	timeline._release()
	check("判定を1刻みずらしても幅を保つ", is_equal_approx(hazard.t0 * 30.0, 16.0)
		and is_equal_approx(hazard.t1 * 30.0, 17.0))
	right.x = timeline.t_to_x(hazard.t1)
	timeline._press(right)
	timeline._motion(right + Vector2(4.0, 0.0))
	timeline._release()
	check("判定の右端だけを1刻み延ばす", is_equal_approx(hazard.t0 * 30.0, 16.0)
		and is_equal_approx(hazard.t1 * 30.0, 18.0))
	tool.select(1)
	tool.tracks()[1].fps = 60
	tool.tracks()[1].paths.append([[0.7, 7, 6], [1.5, 8, 7]])
	tool._set_timeline_view(2)
	var paths := sheet.find_child("GimmickFramePath", true, false) as OptionButton
	paths.select(1)
	paths.item_selected.emit(1)
	sheet.choose_frame(1)
	hazard_button.pressed.emit()
	check("戦闘の刻みがないコマでは空の判定を作らない", tool.tracks().size() == 3)
	sheet.choose_frame(0)
	hazard_button.pressed.emit()
	var second: Dictionary = tool.tracks()[3]
	check("複数の道筋では選んだ道筋の開始と位置を使う", second.rect == [[7, 6], [7, 6]]
		and is_equal_approx(second.t0 * 30.0, 21.0))
	var path := "user://gimmick-two-frame-%d.png" % Time.get_ticks_usec()
	var image := Image.create_empty(8, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.LIGHT_BLUE)
	check("同梱する2コマのシートを用意", image.save_png(path) == OK)
	var sprite: Dictionary = tool.tracks()[1]
	sprite.fps = 10
	sprite.erase("frames")
	sprite.sprite_asset = {"id": sprite.anim, "sheet": "./" + path.get_file(), "frames": 2, "foot": [2, 3]}
	sprite._sprite_origin = "user://gimmick-test.json"
	tool.select(1)
	tool._set_timeline_view(2)
	check("同梱素材が2コマなら登録素材の代替枚数を使わない", sheet.current_order() == [0, 1])
	sheet.choose_frame(1)
	hazard_button.pressed.emit()
	var held: Dictionary = tool.tracks()[4]
	check("選んだ道筋を保ち、最終コマは絵が消えるまでを判定にできる",
		is_equal_approx(held.t0, 0.8) and is_equal_approx(held.t1, 1.9))
	DirAccess.remove_absolute(path)
	tool.stop()
