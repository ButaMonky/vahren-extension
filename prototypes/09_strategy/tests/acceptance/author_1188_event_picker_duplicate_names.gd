extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

func _initialize() -> void:
	_run.call_deferred()

func _send_key(window: Window, code: Key, unicode := 0, ctrl := false, shift := false) -> void:
	for pressed in [true,false]:
		var e := InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=pressed
		e.unicode=unicode if pressed else 0
		e.ctrl_pressed=ctrl
		e.shift_pressed=shift
		e.window_id=window.get_window_id()
		window.push_input(e,true)

func _badge_pixels(img: Image) -> int:
	if img == null or img.is_empty():
		return 0
	var count := 0
	var color := Color("#1a5865")
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x,y)
			if absf(p.r-color.r)+absf(p.g-color.g)+absf(p.b-color.b) < 0.02:
				count += 1
	return count

func _run() -> void:
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var events: Array[Dictionary] = []
	for i in 3:
		var e := {"id":["event_common_prefix_long_long_middle_east_common_suffix","event_common_prefix_long_long_middle_west_common_suffix","event_different"][i],"start":"opening_%d"%i,"nodes":[{"id":"opening_%d"%i,"kind":"end","text":["東の本文","西の本文","対照本文"][i]}]}
		e.name = "Gate 非常に長い同名の港の入口と出口を使う夜間イベント" if i < 2 else "対照"
		events.append(e)
	data.events = events
	var map := MapEditor.new()
	map.initial_data = data
	root.add_child(map)
	for i in 5:
		await process_frame
	var menu := map.find_child("StrategyEventMenu",true,false) as MenuButton
	var menu_popup := menu.get_popup()
	for idx in menu_popup.item_count:
		if menu_popup.get_item_text(idx) == "イベントを作る":
			menu_popup.id_pressed.emit(menu_popup.get_item_id(idx))
			break
	for i in 5:
		await process_frame
	var editor: Variant
	for item: Node in map.get_children():
		if item.get_script() == Editor:
			editor = item
	if editor == null:
		print("EVENT1188_HOLD no editor")
		quit(3)
		return
	var picker: OptionButton = editor._events
	var popup := picker.get_popup()
	picker.grab_focus()
	_send_key(picker.get_window(), KEY_SPACE)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var rows: Array[Dictionary] = []
	for i in popup.item_count:
		rows.append({"text":popup.get_item_text(i), "tooltip":popup.get_item_tooltip(i)})
	var popup_visible := popup.visible and picker.is_visible_in_tree()
	var badge_pixels := _badge_pixels(popup.get_texture().get_image())
	var badge0: Texture2D = popup.get_item_icon(0)
	var badge1: Texture2D = popup.get_item_icon(1)
	var unique_badge: Texture2D = popup.get_item_icon(2)
	popup.set_focused_item(2)
	var initial_index: int = editor.event_index
	var search_ok := true
	var focus_trace := PackedInt32Array()
	for ch in ["g", "a"]:
		_send_key(picker.get_window(), KEY_G if ch == "g" else KEY_A, ch.unicode_at(0))
		await process_frame
		focus_trace.append(popup.get_focused_item())
		search_ok = search_ok and popup.get_focused_item() in [0,1] and editor.event_index == initial_index
	_send_key(picker.get_window(), KEY_DOWN)
	await process_frame
	var chosen := popup.get_focused_item()
	_send_key(picker.get_window(), KEY_ENTER)
	await process_frame
	var confirms: bool = not popup.visible and editor.event_index == chosen
	search_ok = search_ok and confirms
	await create_timer(2.2).timeout
	picker.grab_focus()
	_send_key(picker.get_window(), KEY_SPACE)
	await process_frame
	var before_jp: int = editor.event_index
	_send_key(picker.get_window(), KEY_NONE, "対".unicode_at(0))
	await process_frame
	var japanese_ok: bool = popup.get_focused_item() == 2 and editor.event_index == before_jp
	_send_key(picker.get_window(), KEY_ENTER)
	await process_frame
	japanese_ok = japanese_ok and editor.event_index == 2 and not popup.visible
	search_ok = search_ok and japanese_ok
	var model_before: Dictionary = editor.scenario.duplicate(true)
	var names := PackedStringArray()
	var ids := PackedStringArray()
	var selected_tooltips := PackedStringArray()
	var scene_ids := PackedStringArray()
	for idx in [0, 1, 2, 0]:
		picker.select(idx)
		picker.item_selected.emit(idx)
		await process_frame
		names.append(picker.get_item_text(idx))
		ids.append(String(editor._event().id))
		selected_tooltips.append(picker.tooltip_text)
		scene_ids.append(String(editor._event().nodes[editor.node_index].id))
	var ok: bool = popup_visible and rows.size() == 3 and ids == PackedStringArray(["event_common_prefix_long_long_middle_east_common_suffix","event_common_prefix_long_long_middle_west_common_suffix","event_different","event_common_prefix_long_long_middle_east_common_suffix"])
	var duplicate := rows[0] == rows[1]
	var model_same: bool = model_before == editor.scenario
	print("EVENT1188 ", JSON.stringify({"popup_visible":popup_visible,"rows":rows,"selected_ids":ids,"scene_ids":scene_ids,"selected_duplicate":names[0]==names[1],"same_row":duplicate,"unique_contrast":rows[0]!=rows[2],"editor_ok":ok,"model_same":model_same,"picker":str(picker.size),"popup":str(popup.size)}))
	var badges_ok: bool = badge0 != null and badge1 != null and unique_badge == null and badge0.get_image().get_data() != badge1.get_image().get_data()
	var identifiable: bool = badges_ok and rows[0].text == rows[1].text and names[0] == names[1] and search_ok and String(rows[0].tooltip).contains(ids[0]) and String(rows[1].tooltip).contains(ids[1]) and selected_tooltips[0].contains(ids[0]) and selected_tooltips[1].contains(ids[1]) and selected_tooltips[2].is_empty() and names[2]=="対照"
	if not editor._settings_panel.is_visible_in_tree():
		editor._settings_toggle.pressed.emit()
		await process_frame
	var line: LineEdit
	for control: Node in editor._fields.get_children():
		if control is LineEdit:
			line = control
			break
	var rename_ok := false
	var undo_ok := false
	var redo_ok := false
	var peer_kept := false
	popup.set_item_metadata(2, &"untouched")
	if line != null and line.is_visible_in_tree():
		line.grab_focus()
		line.select_all()
		_send_key(line.get_window(), KEY_A, "新".unicode_at(0))
		await process_frame
		rename_ok = editor._event().name == "新" and picker.get_item_icon(0) == null and picker.get_item_icon(1) == null and picker.tooltip_text.is_empty()
		_send_key(line.get_window(), KEY_Z, 0, true)
		await process_frame
		undo_ok = editor._event().name == names[0] and picker.get_item_icon(0) != null and picker.get_item_icon(1) != null and picker.tooltip_text.contains(ids[0]) and editor.scenario == model_before
	if undo_ok:
		_send_key(line.get_window(), KEY_Z, 0, true, true)
		await process_frame
		redo_ok = editor._event().name == "新" and picker.get_item_icon(0) == null and picker.get_item_icon(1) == null
		_send_key(line.get_window(), KEY_Z, 0, true)
		await process_frame
		redo_ok = redo_ok and editor.scenario == model_before and picker.get_item_icon(1) != null
	peer_kept = popup.get_item_metadata(2) == &"untouched" and picker.selected == 0
	print("EVENT1188_RENAME ",JSON.stringify({"rename":rename_ok,"undo":undo_ok,"redo":redo_ok,"peer_kept":peer_kept,"has_field":line!=null}))
	print("EVENT1188_ASSERT ", JSON.stringify({"identifiable":identifiable,"badges_ok":badges_ok,"badge_pixels":badge_pixels,"search_ok":search_ok,"focus_trace":focus_trace,"confirms":confirms,"japanese_ok":japanese_ok,"tooltips":selected_tooltips,"ids_correct":ok,"model_same":model_same}))
	await process_frame
	map.queue_free()
	await process_frame
	quit(int(not ok or not model_same or not identifiable or not rename_ok or not undo_ok or not redo_ok or not peer_kept))
