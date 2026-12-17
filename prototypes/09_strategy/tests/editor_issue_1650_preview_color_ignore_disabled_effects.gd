# #1650: 通常図形の色調補正。無効な別帯効果の存在と、有効２件の従来除外を分けて検査する。
# 既存メニュー・数値欄・有効ボタン・Undoから、停止中の描画色と元のRGBAを確認する。画素・OS入力は扱わない。
extends "res://tests/editor_issue_1650_preview_solid_saturation.gd"

const FxSelection := preload("res://scripts/strategy/cutscene_effect_selection.gd")

func _named_row(menu: PopupMenu, title: String) -> PopupMenu:
	for i: int in menu.item_count:
		var sub_name := menu.get_item_submenu(i)
		if not sub_name.is_empty():
			var child := menu.get_node_or_null(NodePath(sub_name)) as PopupMenu
			if child != null:
				var found := _named_row(child, title)
				if found != null:
					return found
		elif menu.get_item_text(i) == title:
			return menu
	return null

func _cleanish_color(target: Variant, expect_gray: bool, src: Color) -> bool:
	if expect_gray:
		return target is Color and target.is_equal_approx(_reference_rgb(src,100,100,0))
	return target == null

func _canvas_check(name: String, expect_gray: bool, expected_effects: int, expected_enabled: int, expected_alpha: int) -> void:
	var track: Dictionary = host.shot.tracks[2]
	var effects: Array = track.get("attached_effects", [])
	var ids: Array = host._canvas._pose.portraits
	var art: Dictionary = ids.filter(func(b: Dictionary) -> bool: return b.id=="test")[0]
	var src := Color.from_string(SOURCE[shape_name],Color.TRANSPARENT)
	var gray: bool = _cleanish_color(art.pose.get("_preview_tint"),expect_gray,src)
	var flags := effects.filter(func(b: Dictionary) -> bool: return b.enabled).size()
	_check(effects.size()==expected_effects and flags==expected_enabled,name+" attached list and active flags")
	_check(art.pose.color.is_equal_approx(src) and art.pose.color.a8==expected_alpha and art.pose.opacity==.5,
		name+" original material alpha and band opacity")
	_check(host.selected==2 and host.time==1.0 and host._canvas.seconds==1.0 and not host._playing,
		name+" timeline remains stopped with same selection")
	_check(gray,name+" existing color tint expectation")
	var author := host.shot.duplicate(true)
	other.present(author)
	other.seek(1.0)
	var original: Array = other._pose.portraits.filter(func(b: Dictionary) -> bool: return b.id=="test")
	_check(original.size()==1 and not original[0].pose.has("_preview_tint") and original[0].pose.color.is_equal_approx(src)
		and original[0].pose.opacity==.5 and other.shot==author and author==host.shot,
		name+" existing shared runtime tint or alpha untouched")
	var all: Array = host._canvas._pose.portraits
	_check(all[0].id=="dark" and all[1].id=="light" and not all[0].pose.has("_preview_tint")
		and not all[1].pose.has("_preview_tint"),name+" unrelated layers unchanged")
	print("ACTIVE_COLOR ",shape_name," ",name," tint=",art.pose.get("_preview_tint"),
		" alpha=",art.pose.color.a8," band=",art.pose.opacity," raw=",effects.size()," active=",flags)

func _append_by_menu(title: String) -> bool:
	var menu: PopupMenu = BandMenu.build(host,2)
	root.add_child(menu)
	var leaf := _named_row(menu,title)
	var ok := leaf!=null and not _disabled(leaf,title)
	_check(ok,"actual band-menu action enabled: "+title)
	if ok:
		_choose(leaf,title)
	menu.queue_free()
	return ok

func _toggle_at(i: int) -> bool:
	var hdr := host._fields.find_child("StoryEffectHeading_attached_"+str(i),true,false)
	var toggle := hdr.get_node_or_null("StoryHeadingVisible") as Button if hdr!=null else null
	_check(toggle!=null,"actual effect enable/disable action exists")
	if toggle!=null:
		toggle.pressed.emit()
		return true
	return false

func _short_case() -> void:
	host.edit_shot({"duration":4.0,"layer_order":"free","tracks":[
		_square("dark",1,480,960,"#102030ff",1),
		_square("light",2,1440,960,"#e8d0c0ff",1),
		_square("test",3,960,600,SOURCE[shape_name],.5)]})
	host.select_track(2)
	host.seek(1.0)
	await _settle()
	if not _append_by_menu("色調補正"):
		return
	await _settle()
	if not _edit_number(SAT,0.0):
		return
	await _settle()
	var alpha: int = Color.from_string(SOURCE[shape_name],Color.TRANSPARENT).a8
	_canvas_check("one enabled color positive",true,1,1,alpha)
	if not _append_by_menu("反転"):
		return
	await _settle()
	_canvas_check("two enabled fallback",false,2,2,alpha)
	# 色調補正がOFFで別種だけ有効なら、色調補正は掛けない。
	if not _toggle_at(0):
		return
	await _settle()
	_canvas_check("only another kind enabled",false,2,1,alpha)
	_check(host.undo_edit(),"Undo color off")
	await _settle()
	var pos: int = host.get_edit_history().position
	if not _toggle_at(1):
		return
	await _settle()
	_check(host.get_edit_history().position==pos+1,"toggle is one history step")
	_canvas_check("disabled sibling must not inhibit active color",true,2,1,alpha)
	_check(host.undo_edit(),"Undo disabled sibling at same time")
	await _settle()
	_check(host.get_edit_history().position==pos,"undo returns previous single step")
	_canvas_check("Undo two enabled fallback",false,2,2,alpha)
	_check(host.redo_edit(),"Redo disabled sibling")
	await _settle()
	_canvas_check("Redo disabled sibling must not inhibit active color",true,2,1,alpha)
	var victim: Dictionary = host.shot.tracks[2].attached_effects[1]
	# 既存の順序変更を使い、無効な欄の左右に依存しないことを確認する。
	FxSelection.Attached.place(host,victim,0)
	await _settle()
	_check(is_same(host.shot.tracks[2].attached_effects[0],victim),"disabled sibling physically reordered above active color")
	_canvas_check("leading disabled sibling must not inhibit active color",true,2,1,alpha)
	FxSelection.apply(host,victim,FxSelection.DELETE)
	await _settle()
	_canvas_check("remove sibling original color returns",true,1,1,alpha)
	if not _append_by_menu("色調補正"):
		return
	await _settle()
	_canvas_check("two enabled colors fallback",false,2,2,alpha)
	if not _toggle_at(0):
		return
	await _settle()
	if not _toggle_at(1):
		return
	await _settle()
	_canvas_check("all disabled remains unchanged",false,2,0,alpha)

func _run() -> void:
	logical_only=true
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	var fit := root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size=Vector2i(1920,1080)
	root.content_scale_size=root.size
	host=Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface=SubViewport.new()
	surface.size=Vector2i(480,270)
	surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(surface)
	other=Playback.new()
	other.size=Vector2(480,270)
	surface.add_child(other)
	for name: String in ["warm","cool","clear"]:
		shape_name=name
		await _short_case()
	host.free()
	surface.free()
	print("INDEPENDENT COLOR SIBLING 成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(int(failed>0))
