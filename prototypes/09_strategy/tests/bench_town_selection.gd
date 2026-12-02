# 128×108、配置物3000個、二画面での枠選択を計測する。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const N := 3000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await process_frame
	var raw := Map.blank_dict(128, 108)
	raw["objects"] = []
	for y in range(2, 106, 2):
		for x in range(2, 126, 2):
			if raw.objects.size() >= N:
				break
			var id := "tree_round" if (x + y) % 6 else "street_lamp"
			raw.objects.append({"id": id, "x": x, "y": y})
	editor.replace_map(raw, false)
	editor.set_mode("object")
	editor.split_view.set_enabled(true)
	await process_frame
	var selection = editor.tools[editor._tool_numbers.tool_object].object_selection
	for view: String in ["top", "iso"]:
		var pane = editor.split_view.pane(view)
		var offset: Vector2 = pane.global_position
		selection.start = offset - Vector2(25000, 25000)
		selection.endpoint = offset + Vector2(25000, 25000)
		var t := Time.get_ticks_usec()
		selection._range(editor, pane)
		var cold := float(Time.get_ticks_usec() - t) / 1000.0
		var counts: Array[float] = []
		for i in 9:
			t = Time.get_ticks_usec()
			selection._range(editor, pane)
			counts.append(float(Time.get_ticks_usec() - t) / 1000.0)
		counts.sort()
		print(view, " objects=", editor.map.objects.size(), " selected=", selection.selected.size(),
			" cold_ms=", snappedf(cold, 0.01), " median_ms=", snappedf(counts[4], 0.01))
		var camera_ms: Array[float] = []
		var correct := true
		for i in range(7):
			pane.set_camera(Vector2(55 + i, 47 - i), 0.8 if i % 2 == 0 else 1.2)
			pane.sync()
			t = Time.get_ticks_usec()
			selection._range(editor, pane)
			camera_ms.append(float(Time.get_ticks_usec() - t) / 1000.0)
			correct = correct and selection.selected.size() == N
			var first: Dictionary = editor.map.objects[0]
			var center := Vector2(first.x, first.y) + Vector2(0.5, 0.5)
			var point: Vector2 = pane.global_position + pane.project_ground(center)
			correct = correct and 0 in selection._hits(editor, pane, point)
		camera_ms.sort()
		print(view, " after_camera_median_ms=", snappedf(camera_ms[3], 0.01),
			" max_ms=", snappedf(camera_ms.back(), 0.01))
		var all_placed: bool = (correct and selection.selected.size() == N and selection.selected[0] == 0
			and selection.selected.back() == N - 1)
		selection.selected.clear()
		selection.selected.append(N - 1)
		selection._range(editor, pane, true)
		var additive: bool = selection.selected.size() == N and selection.selected[0] == N - 1
		if not all_placed or not additive:
			print("NG: selection count or order")
			editor.free()
			quit(1)
			return
	editor.free()
	await process_frame
	quit(0)
