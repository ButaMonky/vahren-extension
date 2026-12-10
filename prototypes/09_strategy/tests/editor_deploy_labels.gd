# 配置区域の札を単独・分割それぞれの実画面で確認する。
# 描いた札の範囲と画素を調べ、密集時の優先順位をマウスで切り替える。
extends "res://tests/editor_region_workflow.gd"

func _initialize() -> void:
	await launch()
	ed.replace_map(ed.BattleMap.blank_dict(128, 128), false)
	ed.set_mode("region", 7)
	var names := ["到着口の前", "城門の前", "西の攻め側の高台"]
	for i in 12:
		ed.map.deploy.append({"name": names[i % 3] + str(i + 1), "role": "attack",
			"dir": "west", "team": -1, "rect": Rect2i(40 + i * 2, 64, 2, 2)})
	for split: bool in [false, true]:
		ed.split_view.set_enabled(split)
		for side: String in ["top", "iso"]:
			ed.set_view_mode(side)
			ed.look_at_cell(Vector2(52, 64))
			await settle()
			var entry := side if split else "single"
			var surface = ed.split_view.pane(side) if split else ed
			ed.height_command("fit")
			await pick_region(Vector2i(52, 61), entry)
			await RenderingServer.frame_post_draw
			var labels = surface.deploy_labels
			var caption := entry + "/" + side
			var limits: Rect2 = ed.split_view.area(side)
			check(caption + "：近い区域をまとめて表示し、札は画面内で互いに重ならない",
				labels.boxes.size() > 0 and labels.boxes.size() < 12 and valid_boxes(labels.boxes, limits))
			var hidden := -1
			for i in 12:
				if not labels.boxes.has(i):
					hidden = i
					break
			if hidden < 0: continue
			var cell: Vector2i = ed.map.deploy[hidden].rect.position + Vector2i.ONE
			var p := pixel(cell, entry)
			await motion(p,root.get_mouse_position())
			await settle()
			await RenderingServer.frame_post_draw
			check(caption + "：隠れていた区域にマウスを置くと枠と札を示す",
				labels.hovered == hidden and labels.boxes.has(hidden) and ed.tools[7].selected < 0)
			await pick_region(cell,entry)
			await motion(pixel(Vector2i(52,60),entry),p)
			await settle()
			await RenderingServer.frame_post_draw
			check(caption + "：右クリックした区域の名前と方角を表示",
				ed.tools[7].selected == hidden and labels.boxes.has(hidden)
				and ed.deploy_caption(ed.map.deploy[hidden]).contains("西から"))
			if labels.boxes.has(hidden):
				var image := root.get_texture().get_image()
				var box: Rect2i = Rect2i(labels.boxes[hidden])
				var light := 0
				for x in range(box.position.x + 3, box.end.x - 3):
					for y in range(box.position.y + 3, box.end.y - 3):
						var ink := image.get_pixel(x,y)
						if ink.r > .8 and ink.g > .8 and ink.b > .8: light += 1
				check(caption + "：選択した札に文字の画素がある", light >= 8)
			var peer := (hidden + 1) % ed.map.deploy.size()
			var peer_cell: Vector2i = ed.map.deploy[peer].rect.position + Vector2i.ONE
			await motion(pixel(peer_cell, entry), root.get_mouse_position())
			await RenderingServer.frame_post_draw
			check(caption + "：選択した区域を残し、他の区域の枠と札も示す",
				labels.hovered == peer and labels.boxes.has(peer) and labels.boxes.has(hidden) and valid_boxes(labels.boxes, limits))
			if split and side == "iso":
				var capture := OS.get_environment("VAHREN_DEPLOY_LABEL_CAPTURE")
				if not capture.is_empty():
					root.get_texture().get_image().save_png(capture)
			var zoom: float = ed.split_view.zoom_for(side) if split else ed.camera.zoom.x
			await motion(pixel(cell, entry), root.get_mouse_position())
			mouse(pixel(cell, entry), true, false, false, false, MOUSE_BUTTON_WHEEL_UP)
			await settle()
			check(caption + "：ホイールで倍率が上がる", (ed.split_view.zoom_for(side) if split else ed.camera.zoom.x) > zoom)
			var start := pixel(cell, entry)
			mouse(start, true, false, false, false, MOUSE_BUTTON_MIDDLE)
			var drag := InputEventMouseMotion.new()
			drag.position = start + Vector2(30, 16)
			drag.global_position = drag.position
			drag.relative = drag.position - start
			drag.button_mask = MOUSE_BUTTON_MASK_MIDDLE
			root.push_input(drag, true)
			mouse(drag.position, false, false, false, false, MOUSE_BUTTON_MIDDLE)
			await settle()
			check(caption + "：中ボタンドラッグで地図が移動", pixel(cell, entry).distance_to(start) >= 5)
			await RenderingServer.frame_post_draw
			check(caption + "：拡大・移動後も選択中の札は画面内", labels.boxes.has(hidden) and valid_boxes(labels.boxes, limits))
			await pick_region(Vector2i(52,61),entry)
			check(caption + "：空き地の右クリックで選択を解除", ed.tools[7].selected < 0)
	# 長い作者名も左右の画面からはみ出さず、実際の札の高さが折り返した分だけ増す。
	ed.map.deploy[0].name = "水門の内側で援軍を待つ守備区域".repeat(8)
	ed.look_at_cell(Vector2(45,64))
	await settle()
	await pick_region(ed.map.deploy[0].rect.position, "iso")
	await RenderingServer.frame_post_draw
	for side: String in ["top", "iso"]:
		var boxes: Dictionary = ed.split_view.pane(side).deploy_labels.boxes
		check(side + "：長い選択名を画面内に折り返す", boxes.has(0)
			and boxes[0].size.y > ed._font.get_height(14) * 2 and ed.split_view.area(side).encloses(boxes[0]))
	await drag_region(Vector2i(47,57), Vector2i(48,58), "iso")
	var picker := ed.find_child("DeployQuickRole", true, false) as OptionButton
	check("区域作成後の簡易設定を操作できる", picker != null and picker.is_visible_in_tree())
	await finish("配置区域の札の重なり")

# 表示した枠すべてを独立に比較する。
func valid_boxes(boxes: Dictionary, pane: Rect2) -> bool:
	var prior: Array[Rect2] = []
	for b: Rect2 in boxes.values():
		if not pane.encloses(b): return false
		for other: Rect2 in prior:
			if b.intersects(other): return false
		prior.append(b)
	return true
