# 作成画面で橋の崩落を前後に動かし、二画面と保存用の地図を確かめる。
extends "res://tests/editor_split_overlays.gd"

const OldWater := preload("res://tests/support/legacy_water.gd")

const Schema := preload("res://scripts/editor/gimmick_schema.gd")


func _initialize() -> void:
	await launch()
	ed._open_path("res://data/maps/town_workshop.json")
	OldWater.block_on_map(ed.map)
	ed.set_mode("gimmick")
	ed.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.43,
		"centers": {"top": Vector2(23,14), "iso": Vector2(23,14)},
		"zooms": {"top": 0.95, "iso": 0.88}})
	ed.minimap.hide()
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	var list := ed.find_child("GimmickEventList", true, false) as ItemList
	check("街に雨と崩落が別々に表示される", list != null and list.item_count == 2)
	if list == null or list.item_count != 2:
		await finish("橋の下見")
		return
	list.item_selected.emit(1)
	var raw: Dictionary = ed.map_for_save()
	await scrub(tool, 0.6)
	await settle()
	var before := await view_bytes()
	check("崩落前の橋を渡れる", ed.map.can_step(Vector2i(21,14), Vector2i(22,14), "foot"))
	await scrub(tool, 1.15)
	await settle()
	var during := await view_bytes()
	check("指定時刻に足場が消える", not ed.map.can_step(Vector2i(21,14), Vector2i(22,14), "foot") and ed.map.object_by_event_name("水路の木橋").id == "bridge_debris")
	var hazards: Array = tool.tracks().filter(func(tr): return tr.type == "hazard" and Schema.hazard_active_at(tr, tool._ptick, 30))
	check("同じコマの判定だけが有効", hazards.size() == 1 and int(hazards[0].rect[0][0]) == 22 and int(hazards[0].rect[1][0]) == 24)
	check("真上と斜めで橋と判定の画面が変わる", before[0] != during[0] and before[1] != during[1])
	check("下見した物を誤って保存しない", ed.map_for_save() == raw)
	var screenshot := OS.get_environment("VAHREN_BRIDGE_CAPTURE")
	if not screenshot.is_empty():
		root.get_texture().get_image().save_png(screenshot)
	await scrub(tool, 0.6)
	await settle()
	check("巻き戻しで足場も戻る", ed.map.can_step(Vector2i(21,14), Vector2i(22,14), "foot") and ed.map.object_by_event_name("水路の木橋").id == "bridge_wood")
	check("選び直して雨へ移っても両方の台本を維持", list != null and ed.gimmick_docs.size() == 2)
	list.item_selected.emit(0)
	check("雨へ切り替えると個別下見が終了", not tool._preview and tool.doc().name == "天気：雨")
	await finish("橋の二画面と巻き戻し")


# マウスで目盛りを押して、再生位置をドラッグする。
func scrub(tool, at: float) -> void:
	var timeline = tool._timeline
	var origin: Vector2 = timeline.get_global_rect().position + Vector2(0, 10)
	var before := origin + Vector2(timeline.t_to_x(maxf(0.1, tool.time)), 0)
	var after := origin + Vector2(timeline.t_to_x(at), 0)
	await motion(before, root.get_mouse_position())
	mouse(before, true)
	drag_event(before, after)
	mouse(after, false)
	await settle()


func view_bytes() -> Array[PackedByteArray]:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var output: Array[PackedByteArray] = []
	for kind in ["top","iso"]:
		var box: Rect2 = ed.split_view.area(kind)
		var rect := Rect2i(Vector2i(box.position), Vector2i(box.size)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
		output.append(image.get_region(rect).get_data())
	return output
