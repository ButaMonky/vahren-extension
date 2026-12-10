extends RefCounted

const ATTACK := Rect2i(4, 7, 7, 7)
const DEFEND := Rect2i(20, 11, 7, 7)


# 白紙の地図に実際の道具を使い、どちらの勢力でも使える攻守の配置区域を描く。
static func place(editor: Node, runner: SceneTree) -> bool:
	if not editor.map.deploy.is_empty():
		return false
	var tabs := editor.find_child("ModeTabs", true, false) as TabBar
	if tabs == null:
		return false
	for i in tabs.tab_count:
		if tabs.get_tab_title(i) == "区域・配置":
			await _tap(runner, tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(i).get_center())
			break
	var strip := editor.find_child("ToolStrip", true, false)
	var tool := _button(strip, "配置区域")
	if tool == null:
		return false
	await _tap(runner, tool.get_global_rect().get_center())
	var any_direction := _button(editor, "どこでも")
	if any_direction == null:
		return false
	var parent := any_direction.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(any_direction)
		parent = parent.get_parent()
	await runner.process_frame
	await _tap(runner, any_direction.get_global_rect().get_center())
	if not any_direction.button_pressed:
		return false
	if not await _drag_zone(editor, runner, ATTACK):
		return false
	if not _zone_matches(editor.map.deploy[0], ATTACK, "attack") or editor.map.deploy[0].dir != "any":
		return false
	var close := _button(editor._map_space, "×")
	if close != null and close.tooltip_text == "配置区域の簡易設定を閉じる":
		await _tap(runner, close.get_global_rect().get_center())
	if not await _drag_zone(editor, runner, DEFEND):
		return false
	return _zone_matches(editor.map.deploy[1], DEFEND, "defend")


static func _zone_matches(zone: Dictionary, rect: Rect2i, role: String) -> bool:
	return zone.rect == rect and zone.role == role and zone.team == -1


static func _button(parent: Node, title: String) -> Button:
	if parent != null:
		for button: Button in parent.find_children("*", "Button", true, false):
			if button.text == title and button.is_visible_in_tree() and not button.disabled:
				return button
	return null


static func _drag_zone(editor: Node, runner: SceneTree, rect: Rect2i) -> bool:
	var count: int = editor.map.deploy.size()
	var first := _pixel(editor, rect.position)
	var last := _pixel(editor, rect.end - Vector2i.ONE)
	var area: Rect2 = editor._map_space.get_global_rect()
	if not area.has_point(first) or not area.has_point(last):
		return false
	await _hover(runner, first)
	_mouse(runner.root, first, true)
	var move := InputEventMouseMotion.new()
	move.position = last
	move.global_position = last
	move.relative = last - first
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	runner.root.push_input(move, true)
	_mouse(runner.root, last, false)
	await runner.process_frame
	await runner.process_frame
	return editor.map.deploy.size() == count + 1


static func _pixel(editor: Node, cell: Vector2i) -> Vector2:
	return editor.get_canvas_transform() * editor.to_screen(cell.x + 0.5, cell.y + 0.5, editor.map.h_at(cell))


static func _tap(runner: SceneTree, at: Vector2) -> void:
	await _hover(runner, at)
	_mouse(runner.root, at, true)
	_mouse(runner.root, at, false)
	await runner.process_frame
	await runner.process_frame


static func _hover(runner: SceneTree, at: Vector2) -> void:
	runner.root.warp_mouse(at)
	await runner.process_frame
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	runner.root.push_input(move, true)
	await runner.process_frame


static func _mouse(window: Window, at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = at
	ev.global_position = at
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.pressed = down
	window.push_input(ev, true)
