extends SceneTree
const Board:=preload("res://scripts/strategy/cutscene_editor.gd")
func _initialize()->void:
	_run.call_deferred()
func _settle()->void:
	for i in 4:
		await process_frame
func _white_pixels(img: Image, rect: Rect2i) -> int:
	var count := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if img.get_pixel(x,y).v > 0.50:
				count += 1
	return count

func _run()->void:
	root.size=Vector2i(1366,768)
	root.content_scale_size=root.size
	var fit:=root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board:=Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":5.0,"markers":[{"id":"markpass","time":1.0,"name":"とても長い共通の名前が右端まで続く扉への到達地点"},{"id":"markstop","time":1.0,"name":"とても長い共通の名前が右端まで続く扉への到達地点","kind":"stop"}],
		"tracks":[{"id":"c","kind":"text","start":0.0,"end":5.0,"properties":{"text":"台詞"}}]})
	var stress := "--scroll-stress" in OS.get_cmdline_user_args()
	var expected_count := 40 if stress else 2
	for n in (38 if stress else 0):
		board.shot.markers.append({"id":"extra_%d" % n,"time":1.5 + float(n) / 20.0,"name":"あとに並ぶマーク","kind":"stop"})
	board.edit_shot(board.shot.duplicate(true))
	var menu: PopupMenu=(board.find_child("StoryPanelView",true,false) as MenuButton).get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i)=="マークリスト":
			menu.id_pressed.emit(menu.get_item_id(i))
			break
	await _settle()
	var marks: Control=board._mark_panel
	if not marks.is_visible_in_tree() or marks.rows.size()!=expected_count:
		print("MARK_KIND_HOLD rows=",marks.rows," visible=",marks.is_visible_in_tree())
		quit(3)
		return
	marks.size = Vector2(124.0, 180.0 if stress else 1027.0)
	board._marker_index=-1
	marks._hover=-1
	marks.queue_redraw()
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()

	var tip_plus: String = marks._get_tooltip(Vector2(marks.size.x - 35.0, 10.0))
	var tip_first: String = marks._get_tooltip(Vector2(25.0, marks.HEAD + 6.0))
	var tip_second: String = marks._get_tooltip(Vector2(25.0, marks.HEAD + marks.LIST_ROW + 6.0))
	var old_rows: Array = []
	var old_list: PopupMenu = board._marker_list.get_popup()
	for i in old_list.item_count:
		old_rows.append({"caption":old_list.get_item_text(i), "tooltip":old_list.get_item_tooltip(i), "idx":old_list.get_item_metadata(i)})
	var a11y_properties := {}
	for prop: Dictionary in marks.get_property_list():
		var n: String = String(prop.name)
		if n.begins_with("accessibility"):
			var v: Variant = marks.get(n)
			if v is String or v is bool or v is int:
				a11y_properties[n] = v
	var old_labels_ok: bool = old_rows.size() == expected_count and "［通過］" in String(old_rows[0].caption) and "［止まる・クリック待ち］" in String(old_rows[1].caption)
	var old_tooltips_ok: bool = old_rows.size() == expected_count and "通り過ぎます" in String(old_rows[0].tooltip) and "クリックを待ちます" in String(old_rows[1].tooltip)
	var tooltips_ok: bool = tip_plus == "現在のフレームをマーク" and tip_first.is_empty() and tip_second.is_empty() and old_tooltips_ok
	print("MARK_KIND_ACCESS ", JSON.stringify({"plus":tip_plus,"row_tips":[tip_first,tip_second],"old":old_rows.slice(0, 2),"focus_mode":marks.focus_mode,"focus":marks.has_focus(),"properties":a11y_properties,"pointer_filter":marks.mouse_filter,"tooltips_ok":tooltips_ok,"old_labels_ok":old_labels_ok}))
	var tr:=root.get_stretch_transform()*marks.get_global_transform_with_canvas()
	var ra:=Rect2i(Vector2i(tr*Vector2(3,marks.HEAD+2)),Vector2i(roundi(marks.size.x)-16,marks.LIST_ROW-4))
	var rb:=Rect2i(ra.position+Vector2i(0,marks.LIST_ROW),ra.size)
	if not Rect2i(Vector2i.ZERO,img.get_size()).encloses(ra) or not Rect2i(Vector2i.ZERO,img.get_size()).encloses(rb):
		print("MARK_KIND_HOLD rect ",ra," ",rb," ",img.get_size())
		quit(3)
		return
	var a:=img.get_region(ra).get_data()
	var before_snapshot: Dictionary=board.shot.duplicate(true)
	var target: Dictionary=board._markers()[marks.rows[0]]
	var originally_stop: bool=target.get("kind","")=="stop"
	if originally_stop:
		target.erase("kind")
	else:
		target.kind="stop"
	marks._hover=-1
	board._marker_index=-1
	marks.queue_redraw()
	await RenderingServer.frame_post_draw
	var switched_img := root.get_texture().get_image()
	var b := switched_img.get_region(ra).get_data()
	var saved_name := String(target.name)
	target.name = ""
	marks.queue_redraw()
	await RenderingServer.frame_post_draw
	var prefix_only := root.get_texture().get_image()
	target.name = saved_name
	var font := preload("res://scripts/strategy/cutscene_ui_font.gd").regular()
	var line_width: float = marks._width() - 10
	var start_pixels := Vector2i(tr * Vector2(6, marks.HEAD + 2))
	var row_bottom := roundi((tr * Vector2(6, marks.HEAD + marks.LIST_ROW - 2)).y)
	var all_fit: bool = marks._scroll.visible == stress and is_equal_approx(line_width, 106.0 if stress else 114.0)
	var suffix_does_not_overwrite_prefix := false
	var pixel_proof: Array = []
	for tag_number in 2:
		var tag: String = ["［通過］", "［クリック待ち］"][tag_number]
		var prefix := "00:01.00  " + tag
		var spacer := "  "
		if font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > line_width:
			spacer = ""
			prefix = "00:01.00" + tag
		var fs := 13
		while fs > 10 and font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > line_width:
			fs -= 1
		var full := font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var before := font.get_string_size("00:01.00" + spacer, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var penultimate := font.get_string_size(prefix.left(-1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var timestamp_roi := Rect2i(start_pixels,Vector2i(roundi(before * tr.x.x), row_bottom - start_pixels.y))
		var tag_roi := Rect2i(Vector2i(start_pixels.x + roundi(before * tr.x.x), start_pixels.y),Vector2i(roundi((full - before) * tr.x.x), row_bottom - start_pixels.y))
		var close_roi := Rect2i(Vector2i(start_pixels.x + roundi(penultimate * tr.x.x), start_pixels.y),Vector2i(maxi(1,roundi((full - penultimate) * tr.x.x)), row_bottom - start_pixels.y))
		var layer: Image = img if tag_number == int(originally_stop) else switched_img
		var ts := _white_pixels(layer, timestamp_roi)
		var ink := _white_pixels(layer, tag_roi)
		var closing := _white_pixels(layer, close_roi)
		if tag_number != int(originally_stop):
			var prefix_region := Rect2i(start_pixels,Vector2i(floori(full * tr.x.x),row_bottom-start_pixels.y))
			suffix_does_not_overwrite_prefix = layer.get_region(prefix_region).get_data() == prefix_only.get_region(prefix_region).get_data()
			var overlay := Control.new()
			marks.add_child(overlay)
			overlay.position = Vector2(0, marks.HEAD)
			overlay.size = Vector2(marks._width(), marks.LIST_ROW)
			var ref_font_size := fs
			var ref_text := prefix
			overlay.draw.connect(func() -> void:
				overlay.draw_rect(Rect2(Vector2.ZERO, overlay.size), Color("202020"))
				overlay.draw_string(font, Vector2(6,18), ref_text, HORIZONTAL_ALIGNMENT_LEFT, line_width, ref_font_size))
			overlay.queue_redraw()
			await RenderingServer.frame_post_draw
			var expected := root.get_texture().get_image().get_region(prefix_region).get_data()
			var rect_matches: bool = expected == prefix_only.get_region(prefix_region).get_data()
			overlay.free()
			print("MARK_KIND_SCROLL ",JSON.stringify({"render_matches_expected":rect_matches,"width":line_width,"scroll":marks._scroll.visible,"rows":marks.rows.size()}))
			all_fit = all_fit and rect_matches
		var fits: bool = full <= line_width and ts > 0 and ink > 0 and closing > 0
		pixel_proof.append({"prefix":prefix,"font":fs,"glyph_width":full,"available":line_width,"timestamp":ts,"tag":ink,"closing_bracket":closing,"fits":fits})
		all_fit = all_fit and fits
	print("MARK_KIND_PREFIX ",JSON.stringify(pixel_proof), " suffix_no_overwrite=", suffix_does_not_overwrite_prefix)

	if originally_stop:
		target.kind="stop"
	else:
		target.erase("kind")
	marks.queue_redraw()
	await RenderingServer.frame_post_draw
	if board.shot!=before_snapshot:
		print("MARK_KIND_HOLD test must restore original model")
		quit(3)
		return
	var pixels:=0
	for i in range(0,a.size(),4):
		pixels+=int(a[i]!=b[i] or a[i+1]!=b[i+1] or a[i+2]!=b[i+2])
	var ids:=PackedStringArray()
	var stopped:=PackedStringArray()
	var prior:=board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	for row in 2:
		var pos: Vector2=marks.get_global_transform_with_canvas()*Vector2(38,marks.HEAD+(row+0.5)*marks.LIST_ROW)
		for down in [true,false]:
			var ev:=InputEventMouseButton.new()
			ev.position=pos
			ev.global_position=pos
			ev.button_index=MOUSE_BUTTON_LEFT
			ev.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			ev.pressed=down
			root.push_input(ev,true)
		await _settle()
		if board._marker_index>=0:
			var mark: Dictionary=board._markers()[board._marker_index]
			ids.append(str(mark.id))
			stopped.append(str(mark.get("kind","pass")))
	print("MARK_KIND_RESULT ",JSON.stringify({"same_rows_pixels":pixels==0,"different_pixels":pixels,"ids":ids,"kinds":stopped,
		"cursor":board.time,"size":str(marks.size),"model_same":prior==board.shot,"history_same":history==board.get_edit_history().position}))
	var selections_ok := ids == PackedStringArray(["markpass", "markstop"]) and stopped == PackedStringArray(["pass", "stop"]) and is_equal_approx(board.time, 1.0)
	var unchanged: bool = prior == board.shot and history == board.get_edit_history().position
	board.seek(0.0)
	board._toggle()
	board.set_process(false)
	board._process(1.25)
	var waits: bool = is_equal_approx(board.time, 1.0) and board._preview_clock.waiting
	board._toggle()
	board._process(0.25)
	var resumes: bool = board.time > 1.0 and not board._preview_clock.waiting
	board.pause()
	var pass_only := prior.duplicate(true)
	pass_only.markers = [prior.markers[0]]
	board.edit_shot(pass_only)
	board.seek(0.0)
	board._toggle()
	board.set_process(false)
	board._process(1.25)
	var passes: bool = board.time > 1.0 and not board._preview_clock.waiting
	print("MARK_KIND_ASSERT ",JSON.stringify({"pixels":pixels,"select":selections_ok,"unchanged":unchanged,"waits":waits,"resumes":resumes,"passes":passes}))
	var width_ok: bool = is_equal_approx(marks.size.x, 124.0)
	board.free()
	quit(int(pixels <= 0 or not selections_ok or not unchanged or not waits or not resumes or not passes or not width_ok or not all_fit or not tooltips_ok or not old_labels_ok or not suffix_does_not_overwrite_prefix))
