extends "res://tests/editor_issue_1645_attached_effects.gd"

const IMG_KEY := "画像"
const FIELD := "StoryFilter_attached_0_画像"
var asset_a: String
var asset_b: String

func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := OS.get_environment("TEMP")
	if folder.is_empty():
		folder = ProjectSettings.globalize_path("user://")
	var token := str(OS.get_process_id())
	asset_a = folder.path_join("dot-image-lock-a-" + token + ".png")
	asset_b = folder.path_join("dot-image-lock-b-" + token + ".png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.LIME_GREEN)
	_check(image.save_png(asset_a) == OK, "first isolated PNG")
	image.fill(Color.CORNFLOWER_BLUE)
	_check(image.save_png(asset_b) == OK, "second isolated PNG")
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		await _one(true)
		await _one(false)
		await _standalone()
	host.free()
	DirAccess.remove_absolute(asset_a)
	DirAccess.remove_absolute(asset_b)
	print("FILE1645 ",passed," ",failed)
	quit(int(failed>0))

func _one(grouped: bool) -> void:
	var a := _filter_image_track("dot_color_a", Board.Cuts.FRAME_CLIP, 1)
	var b := _filter_image_track("dot_color_b", Board.Cuts.FRAME_CLIP, 2)
	a.band_group = "image_group"
	b.band_group = "image_group" if grouped else "other"
	var fx := {"kind":Board.Cuts.FilterObjects.EFFECT,"enabled":true}
	Board.Cuts.FilterObjects.initialize(fx,"画像合成")
	a.attached_effects = [fx]
	host.edit_shot({"duration":8.0,"layer_order":"free","tracks":[a,b]})
	host._panel_layout._set_open("objects",true)
	host.seek(1.0)
	var initial := await _open_image_picker()
	if not _color_lock_need(initial != null, "initial image selector"):
		return
	initial.file_selected.emit(asset_a)
	await _settle()
	_check(_image_values() == [asset_a, asset_a.get_file(),asset_a], "normal select uses asset A")
	if not _color_lock_need(await _color_lock_peer(true), "lock B normally"):
		return
	var old := host.shot.duplicate(true)
	var at := host.time
	var history := host.get_edit_history()
	var next := await _open_image_picker()
	if not _color_lock_need(next != null, "select proper field while B is locked"):
		return
	next.file_selected.emit(asset_b)
	await _settle()
	if grouped:
		_check(host.shot == old and host.get_edit_history() == history and host.time == at,"denied path leaves document/history/time")
		print("FILE1645_AFTER_REJECT ",_image_values().map(func(v):return String(v).get_file()))
		_check(_image_values() == [asset_a,asset_a.get_file(),asset_a], "denied path leaves label and tooltip")
		var clear := await _open_image_picker()
		if not _color_lock_need(clear != null, "reopen picker for clear"):
			return
		clear.custom_action.emit(&"clear")
		await _settle()
		_check(_image_values() == [asset_a,asset_a.get_file(),asset_a] and host.shot == old and host.get_edit_history() == history,"denied clear leaves all unchanged")
		_check(await _color_lock_peer(false), "unlock B normally")
		next = await _open_image_picker()
		if next == null:
			return
		next.file_selected.emit(asset_b)
		await _settle()
		_check(_image_values() == [asset_b,asset_b.get_file(),asset_b],"allowed path after unlocking")
		_check(host.undo_edit(),"undo allowed select")
		await _settle()
		_check(_image_values() == [asset_a,asset_a.get_file(),asset_a],"undo restores file and display")
	else:
		_check(_image_values() == [asset_b,asset_b.get_file(),asset_b] and host.get_edit_history().position == history.position+1, "other group allows normal select")
		var canceled := await _open_image_picker()
		if canceled != null:
			canceled.canceled.emit()
			await _settle()
			_check(_image_values() == [asset_b,asset_b.get_file(),asset_b],"cancel leaves file and display")
		var cleared := await _open_image_picker()
		if cleared != null:
			cleared.custom_action.emit(&"clear")
			await _settle()
			_check(_image_values() == ["","",""],"ordinary attached clear")
			_check(host.undo_edit(),"undo ordinary attached clear")
			await _settle()
			_check(_image_values() == [asset_b,asset_b.get_file(),asset_b],"undo clears nothing else")

func _standalone() -> void:
	var kind := Board.Cuts.FilterObjects.IMAGE
	var object := _filter_image_track("single",kind,1)
	object.erase("figure")
	Board.Cuts.FilterObjects.initialize(object,"画像合成")
	host.edit_shot({"duration":8.0,"layer_order":"free","tracks":[object]})
	var id := "StoryFilter_画像"
	var picker := await _filter_image_picker(0,id)
	if picker == null:
		return
	picker.file_selected.emit(asset_b)
	await _settle()
	var field := host._fields.find_child(id,true,false) as Button
	_check(field != null and field.text == asset_b.get_file() and field.tooltip_text == asset_b
		and host._current().filter_options[IMG_KEY] == asset_b,"standalone image normal select")
	picker = await _filter_image_picker(0,id)
	if picker == null:
		return
	picker.custom_action.emit(&"clear")
	await _settle()
	field = host._fields.find_child(id,true,false) as Button
	_check(field != null and field.text.is_empty() and field.tooltip_text.is_empty()
		and host._current().filter_options[IMG_KEY].is_empty(),"standalone image normal clear")

func _image_values() -> Array:
	var field := host._fields.find_child(FIELD,true,false) as Button
	if field == null:
		return []
	return [host._current().attached_effects[0].filter_options[IMG_KEY],field.text,field.tooltip_text]

func _open_image_picker() -> FileDialog:
	host.select_track(0)
	await _settle()
	var field := host._fields.find_child(FIELD,true,false) as Button
	if field == null or not field.is_visible_in_tree() or field.disabled:
		return null
	host._inspector.contents.ensure_control_visible(field)
	await _settle()
	await _color_lock_click(field.get_global_rect().get_center())
	await _settle()
	for child: Node in host.get_children():
		if child is FileDialog and child.visible:
			return child
	# 非表示の親窓で座標入力が届かなかった場合は、表示中の同じボタンの押下信号を使う。
	field.pressed.emit()
	await _settle()
	for child: Node in host.get_children():
		if child is FileDialog and child.visible:
			return child
	return null
