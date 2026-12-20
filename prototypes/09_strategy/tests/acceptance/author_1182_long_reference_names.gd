
extends "res://tests/editor_issue_1182_same_name_refs.gd"

func run() -> void:
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	await _long_names(Vector2i(1366,768),1.0)
	await _long_names(Vector2i(1024,768),1.25)
	print("COMP1182_DONE ",passed,"/",passed+failed," dpi=",DisplayServer.screen_get_dpi())
	quit(int(failed!=0))

func _long_names(extent: Vector2i, view_scale: float) -> void:
	root.size = extent
	root.content_scale_size = Vector2i(Vector2(extent)/view_scale)
	await process_frame
	var parent := {"duration":6.0,"tracks":[{"id":"use","kind":"composition","start":1.0,"end":5.0,"shot_ref":{"event":"north","node":"shot"}}]}
	var event_title := "門の前の案内と旅の注意書き".repeat(7)
	var node_title := "同じタイトルの見張りを編集する".repeat(5)
	var project := {"events":[
		{"id":"main","name":"本編","nodes":[_node("parent","親",parent)]},
		{"id":"north","name":event_title,"nodes":[_node("shot",node_title,_figure_child("#ff0000ff"))]},
		{"id":"south","name":event_title,"nodes":[_node("shot",node_title,_figure_child("#0000ffff"))]}]}
	for event: Dictionary in project.events:
		event.start=event.nodes[0].id
		event.nodes[0].next="done"
		event.nodes.append({"id":"done","kind":"end","text":"終わり"})
	var board := await _open(parent,project)
	board.select_track(0)
	board._settings_open=true
	board.select_track(0)
	await process_frame
	var entry := board.find_child("StoryCompositionChange",true,false) as Button
	if not check(entry!=null and entry.is_visible_in_tree(),"選択中の参照帯の設定ボタンが見える"):
		return
	board.seek(1.8)
	await RenderingServer.frame_post_draw
	var before_pixels := _center_color(board, view_scale)
	entry.pressed.emit()
	await process_frame
	var picker := board.find_child("StoryCompositionChoice",true,false) as OptionButton
	if not check(picker!=null and picker.item_count==2 and picker.get_selected_metadata().event=="north","候補2・北参照"):
		return
	picker.show_popup()
	await process_frame
	await RenderingServer.frame_post_draw
	var popup := picker.get_popup()
	var full := picker.get_item_text(0)
	var token := "（north ／ shot）"
	var font := popup.get_theme_font("font")
	var font_size := popup.get_theme_font_size("font_size")
	var prefix_w := font.get_string_size(full.get_slice(token,0),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var button_width := picker.size.x
	var popup_width := popup.size.x
	var visible_width := minf(float(popup_width), float(root.size.x-popup.position.x))
	var lexical_ids := picker.get_item_text(0).contains("north") and picker.get_item_text(1).contains("south")
	var state := {"menu_width":popup_width,"menu_x":popup.position.x,"root_width":root.size.x,"visible_width":visible_width,"view_scale":view_scale,"prefix_width":prefix_w,"selected_width":button_width,"ids_in_model":lexical_ids}
	var id_w := font.get_string_size(token,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var shown: bool = lexical_ids and prefix_w+id_w<minf(visible_width,button_width) and full.begins_with(token)
	check(picker.get_item_tooltip(0).contains(event_title) and picker.get_item_tooltip(1).contains("south"),"完全な名前とIDを説明に維持")
	check(shown,"候補の識別子まで画面に入る")
	popup.hide()
	var dialog := picker.get_parent().get_parent() as ConfirmationDialog
	picker.select(1)
	dialog.get_ok_button().pressed.emit()
	await process_frame
	check(parent.tracks[0].shot_ref=={"event":"south","node":"shot"},"南の参照IDだけが確定")
	board.seek(1.8)
	await process_frame
	await RenderingServer.frame_post_draw
	var after_pixels := _center_color(board, view_scale)
	state["red_pixels"] = before_pixels.x
	state["blue_pixels"] = after_pixels.y
	check(before_pixels.x>50 and after_pixels.y>50 and before_pixels.y<after_pixels.y,"参照変更前の赤と変更後の青を下見の実画素で確認")
	print("COMP1182_LONG ",passed,"/",passed+failed," ",JSON.stringify(state))
	board.queue_free()
	await process_frame


func _figure_child(color: String) -> Dictionary:
	return {"duration":4.0,"tracks":[{"id":"picture","kind":Board.Cuts.FRAME_CLIP,"layer":1,"start":0.0,"end":4.0,
		"figure":{"type":"四角形","rounded":false},"properties":{"x":960.0,"y":540.0,"figure_size":450.0,"color":color}}]}

func _center_color(board: Board, view_scale: float) -> Vector2i:
	var picture := root.get_texture().get_image()
	var canvas := board._canvas.get_global_rect()
	var center := Vector2i(canvas.get_center() * view_scale)
	var red := 0
	var blue := 0
	for y in range(maxi(0,center.y-25),mini(picture.get_height(),center.y+25)):
		for x in range(maxi(0,center.x-25),mini(picture.get_width(),center.x+25)):
			var p := picture.get_pixel(x,y)
			red += int(p.r>0.8 and p.b<0.15 and p.g<0.15)
			blue += int(p.b>0.8 and p.r<0.15 and p.g<0.15)
	return Vector2i(red,blue)
