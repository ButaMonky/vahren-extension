# 区域の名前と配置を、同じ地図で安全に編集できることを確かめる。
extends SceneTree

var success := 0
var failed := 0

func check(label: String, condition: bool) -> void:
	if condition:
		success += 1
	else:
		failed += 1
		print("NG ", label)

func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	ed.replace_map(ed.BattleMap.blank_dict(32, 32), false)
	ed.set_mode("region")
	ed._select_tool(5)
	var area = ed.tools[5]
	ed.map.areas["北門"] = Rect2i(1, 1, 3, 3)
	ed.map.areas["広場"] = Rect2i(8, 8, 6, 6)
	area.pick(Vector2i(2, 2))
	area._rename("広場")
	check("同じ名前への改名で別の区域を消さない", ed.map.areas.size() == 2 and ed.map.areas.get("広場") == Rect2i(8, 8, 6, 6))
	area.pick(Vector2i(9, 9))
	area._rename("あ広場")
	check("並べ替え後も改名した区域を選択する", area.selected >= 0 and area.items()[area.selected] == "あ広場")
	check("既存の区域に座標編集がある", area.has_method("set_selected_bounds"))
	if area.has_method("set_selected_bounds"):
		area.set_selected_bounds(Rect2i(12, 10, 8, 4))
		check("座標と幅・高さを更新", ed.map.areas.get("あ広場") == Rect2i(12, 10, 8, 4))
		ed.undo()
		check("座標変更を元に戻せる", ed.map.areas.get("あ広場") == Rect2i(8, 8, 6, 6))
	ed.undo()
	check("改名を取り消した直後に別の区域を選ばない", area.selected == -1 or area.items()[area.selected] == "広場")
	ed._select_tool(6)
	var zone = ed.tools[6]
	zone.circle = true
	ed.map.zones.append(zone.make_item(Rect2i(), Vector2(18.5, 18.5), 3.0))
	zone.pick(Vector2i(15, 15))
	check("円の外側を選ばない", zone.selected == -1)
	zone.pick(Vector2i(18, 18))
	check("円の中心から選べる", zone.selected == 0)
	ed.queue_free()
	for i in 4:
		await process_frame
	print("区域・配置の編集　成功 %d、失敗 %d" % [success, failed])
	quit(int(failed > 0))
