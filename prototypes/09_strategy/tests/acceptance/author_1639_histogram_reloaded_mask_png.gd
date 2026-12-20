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

func scenario(size: Vector2i, new_mask_size: int) -> void:
	root.size = size
	var base := "user://test-1639-%s-" % new_mask_size
	var layer := ProjectSettings.globalize_path(base + "layer.png")
	var mask := ProjectSettings.globalize_path(base + "mask.png")
	var other := ProjectSettings.globalize_path(base + "other.png")
	if not check(png(layer,480,Color.RED,300) and png(mask,32,Color.WHITE) and png(other,56,Color.WHITE),"synthetic PNG fixtures " + str(size)):
		return
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":5.0,"layer_order":"free","tracks":[
		{"id":"red-probe","kind":"portrait","source":layer,"start":0.0,"end":5.0,"properties":{"x":960.0,"y":540.0,"opacity":1.0},"keys":{},"mask":{"kind":"png_alpha","enabled":true,"source":mask,"x":0.0,"y":0.0,"width":1920.0,"height":1080.0}}
	]})
	board._settings_open = true
	board.select_track(0)
	board.seek(1.25)
	var layout: Variant = board._panel_layout
	layout._set_open("histogram",true)
	var graph: Control = layout._panels.histogram
	await sample()
	await sample()
	var handle: Variant = graph._surface
	layout._set_open("player",true)
	board._scene_player.sync_frame()
	await sample()
	var initial_hist := graph._surface._textures.get(mask) as ImageTexture
	var initial_editor := board._canvas._textures.get(mask) as ImageTexture
	var second := board._scene_player.surface._textures.get(mask) as ImageTexture
	check(initial_hist != null and initial_editor != null and second != null and initial_hist != initial_editor and initial_hist != second,
		"author, independent player and histogram own separate mask textures")
	var original_fail := snapshot(board)
	var bad := FileAccess.open(mask, FileAccess.WRITE)
	if bad != null:
		bad.store_string("not a PNG")
		bad = null
	check(await choose(board, mask), "same-path broken PNG through normal dialog")
	await sample()
	check(snapshot(board) == original_fail and red(graph) > 0 and graph._surface._textures.get(mask) == initial_hist and not board._mask_file_problem.is_empty(),
		"broken same path keeps current preview sample, cache and edit history")
	var start := red(graph)
	if not check(graph.is_visible_in_tree() and valid(graph) and start > 0
			and texture_width(graph._surface, mask) == 32 and texture_width(board._canvas,mask) == 32,
			"positive render: old opaque pixels=%s width editor=%s hist=%s" % [start,texture_width(board._canvas,mask),texture_width(graph._surface,mask)]):
		board.queue_free()
		await settle()
		return
	check(png(mask,new_mask_size,Color.TRANSPARENT),"overwrite same isolated pathname %s to transparent" % new_mask_size)
	await sample()
	check(valid(graph) and red(graph) == start and texture_width(board._canvas, mask) == 32,
		"writing bytes alone leaves current image unchanged")
	var original := snapshot(board)
	if not check(await choose(board,mask) and board._current().mask.source == mask, "actual editor FileDialog selection signal"):
		board.queue_free()
		await settle()
		return
	check(snapshot(board) == original, "same pathname preserves work, selection, time & Undo")
	var loaded := texture_width(board._canvas, mask)
	var current_tex := board._canvas._textures.get(mask) as Texture2D
	var pixels := current_tex.get_image() if current_tex != null else null
	check(loaded == new_mask_size and pixels != null and is_zero_approx(pixels.get_pixel(0,0).a),
		"editor authoritative image was refreshed, alpha=0, width=%s" % loaded)
	for i in 3:
		await sample()
		check(valid(graph) and red(graph) == 0 and texture_width(graph._surface,mask) == new_mask_size,
			"TARGET %s window=%s render=%s red=%s hist_width=%s" % [new_mask_size,size.x,i+1,red(graph),texture_width(graph._surface,mask)])
	check(graph._surface == handle and graph._surface._textures.get(mask) == initial_hist,
		"reuse private histogram canvas and mask instance")
	check(board._scene_player.surface._textures.get(mask) == second and second.get_width() == 32 and second.get_image().get_pixel(0,0).a > 0.99,
		"independent scene player texture is not modified by the histogram reload")
	var cached := graph._surface._textures.get(mask) as Texture2D
	board.seek(2.0)
	await sample()
	await sample()
	check(valid(graph) and (graph._surface._textures.get(mask) as Texture2D) == cached and graph._surface == handle and is_equal_approx(board.time,2.0),
		"unchanged seek does not recreate private cached texture")
	layout._set_open("histogram",false)
	await settle()
	layout._set_open("histogram",true)
	await sample()
	check(valid(graph) and red(graph) == 0 and texture_width(graph._surface,mask) == new_mask_size, "close/reopen keeps the current transparent mask")
	check(await choose(board,other),"separate path selected via exact same FileDialog")
	await sample()
	check(valid(graph) and red(graph) == start and texture_width(graph._surface,other) == 56,
		"separate path updates without closing histogram")
	var clear_button := board.find_child("StoryMaskClear", true, false) as Button
	check(clear_button != null and clear_button.is_visible_in_tree() and not clear_button.disabled, "normal mask clear control")
	if clear_button != null:
		clear_button.pressed.emit()
		await sample()
		check(not board._current().has("mask") and valid(graph) and red(graph) == start and graph._surface != null,
			"authored mask removal still renders the whole original image")
	board.queue_free()
	await settle()
	for p: String in [layer,mask,other]:
		DirAccess.remove_absolute(p)

func shared_scenario() -> void:
	root.size = Vector2i(1366,768)
	var path := ProjectSettings.globalize_path("user://test-1639-shared-%s-%s.png" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not check(png(path,32,Color.RED), "shared external PNG fixture"):
		return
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
	# 有効マスク付きの立ち絵は既存リロードが拒否する。無効マスクはパスを保持する。
	var button := board.find_child("StoryReloadPortraitPng",true,false) as Button
	if check(button != null and button.is_visible_in_tree() and not button.disabled,"ordinary portrait same-name reload button"):
		check(png(path,32,Color.GREEN), "write new same-size portrait RGBA before normal portrait reload")
		button.pressed.emit()
		await sample()
		var status := board.find_child("StoryReloadPortraitPngStatus",true,false) as Label
		check(status != null and status.text == "下見のPNGを読み直しました。", "ordinary portrait reload accepted")
		check(board._current().mask.source == path and not board._current().mask.enabled,
			"ordinary portrait reload retains the disabled mask pathname")
		var shared := board._canvas._textures.get(path) as ImageTexture
		if check(shared != null and graph._surface._textures.get(path) == shared,"SHARED guard premise: actual portrait reload shares author and histogram texture"):
			var old_pixels := shared.get_image()
			var before := snapshot(board)
			check(png(path,48,Color(0.0,0.0,1.0,0.0)), "shared file replaced with differently sized and colored pixels")
			check(await choose(board,path), "shared same-path mask uses the real dialog")
			await sample()
			var next := board._canvas._textures.get(path) as ImageTexture
			check(next != null and next != shared and next.get_size() == Vector2(48,48)
				and next.get_image().get_pixel(0,0).is_equal_approx(Color(0.0,0.0,1.0,0.0)), "SHARED author gets distinct new 48x48 RGBA")
			check(shared.get_size() == Vector2(32,32) and shared.get_image().get_data() == old_pixels.get_data()
				and old_pixels.get_pixel(0,0).is_equal_approx(Color.GREEN)
				and graph._surface._textures.get(path) == shared, "SHARED original aliased 32x32 RGBA remains intact")
			check(snapshot(board) == before, "SHARED work, time, selection and history unchanged")
	board.queue_free()
	await settle()
	DirAccess.remove_absolute(path)


func _run() -> void:
	root.gui_embed_subwindows = true
	check(not OS.has_feature("headless") and DisplayServer.get_name() != "headless"
		and AudioServer.get_driver_name() == "Dummy", "desktop render + live Dummy")
	await scenario(Vector2i(1920,1080),32)
	await scenario(Vector2i(1366,768),48)
	await shared_scenario()
	print("MASK_HIST_RED passed=%s failed=%s" % [pass_count,fail_count])
	quit(int(fail_count > 0))
