extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var pass_count := 0
var fail_count := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, name: String) -> bool:
	if ok:
		pass_count += 1
	else:
		fail_count += 1
	print(("PASS " if ok else "FAIL ") + name)
	return ok

func settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame

func sample() -> void:
	await create_timer(0.32).timeout
	await settle()

func png(path: String, side: int, fill: Color, tall := 0) -> bool:
	var pixel := Image.create_empty(side, tall if tall > 0 else side, false, Image.FORMAT_RGBA8)
	pixel.fill(fill)
	return pixel.save_png(path) == OK

func red(graph: Control) -> int:
	return graph.channels[1][255] if graph.channels.size() == 4 else -1

func valid(graph: Control) -> bool:
	if graph.channels.size() != 4:
		return false
	for bins: PackedInt32Array in graph.channels:
		var n := 0
		for frequency: int in bins:
			n += frequency
		if n != 14400:
			return false
	return true

func texture_width(canvas: Variant, path: String) -> int:
	if canvas == null:
		return -1
	var tex := canvas._textures.get(path) as Texture2D
	return tex.get_width() if is_instance_valid(tex) else -1

func choose(board: Board, path: String) -> bool:
	var button := board.find_child("StoryMaskChoose", true, false) as Button
	if button == null or not button.is_visible_in_tree():
		var section := board.find_child("StoryMaskSection", true, false) as Button
		if section == null or not section.is_visible_in_tree():
			return false
		section.pressed.emit()
		await settle()
		button = board.find_child("StoryMaskChoose", true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled:
		return false
	button.pressed.emit()
	await settle()
	var dlg := board.get_node_or_null("StoryMaskPngDialog") as FileDialog
	if dlg == null or not dlg.visible:
		return false
	dlg.file_selected.emit(path)
	await settle()
	return true

func snapshot(board: Board) -> Array:
	return [board.shot.duplicate(true), board.get_edit_history().duplicate(true), board.selected, board.time, board.is_edit_dirty()]

func green(graph: Control) -> int:
	return graph.channels[2][255] if graph.channels.size() == 4 else -1

func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366,768)
	var path := ProjectSettings.globalize_path("user://test-1639-reenable-%s.png" % OS.get_process_id())
	check(png(path,32,Color.RED), "PNG fixture")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":5.0,"layer_order":"free","tracks":[
		{"id":"shared-probe","kind":"portrait","source":path,"start":0.0,"end":5.0,"properties":{"x":960.0,"y":540.0,"opacity":1.0},"keys":{},"mask":{"kind":"png_alpha","enabled":false,"source":path,"x":0.0,"y":0.0,"width":1920.0,"height":1080.0}}
	]})
	board._settings_open = true
	board.select_track(0)
	board.seek(1.25)
	var layout: Variant = board._panel_layout
	layout._set_open("histogram",true)
	var graph: Control = layout._panels.histogram
	await sample()
	var reload := board.find_child("StoryReloadPortraitPng",true,false) as Button
	check(png(path,32,Color.GREEN), "rewrite portrait")
	reload.pressed.emit()
	await sample()
	var shared := board._canvas._textures.get(path) as ImageTexture
	check(shared != null and graph._surface._textures.get(path) == shared and green(graph) > 0, "shared premise, green=%s" % green(graph))
	check(png(path,48,Color(0.0,0.0,1.0,0.0)), "rewrite 48 transparent")
	check(await choose(board,path), "same-path mask re-chosen")
	await sample()
	check(graph._surface._textures.get(path) == shared and green(graph) > 0, "disabled mask: histogram keeps shared image, green=%s" % green(graph))
	var toggle := board.find_child("StoryMaskEnabled",true,false) as CheckButton
	if toggle == null:
		for node in board.find_children("*","CheckButton",true,false):
			if (node as CheckButton).text == "マスクを使う":
				toggle = node
	if check(toggle != null, "mask toggle"):
		toggle.button_pressed = true
		await sample()
		await sample()
		check(board._current().mask.enabled and texture_width(board._canvas,path) == 48, "author draws new 48 image with mask on")
		check(valid(graph) and texture_width(graph._surface,path) == 48 and green(graph) == 0,
			"TARGET histogram follows, width=%s green=%s" % [texture_width(graph._surface,path), green(graph)])
		check(shared.get_width() == 32 and graph._surface._textures.get(path) != board._canvas._textures.get(path),
			"old shared object intact, histogram owns private texture")
	board.queue_free()
	await settle()
	DirAccess.remove_absolute(path)
	print("MASK_REENABLE passed=%s failed=%s" % [pass_count,fail_count])
	quit(int(fail_count > 0))
