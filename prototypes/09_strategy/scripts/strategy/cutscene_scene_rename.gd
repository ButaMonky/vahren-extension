# シーン名を変更する小窓。名前と任意のラベルをまとめて確定する。
# 設定窓と同じ候補・入力欄の色を使用する。
extends ConfirmationDialog

const SceneDialog := preload("cutscene_scene_dialog.gd")
const Ui := preload("cutscene_ui_font.gd")
var caption := LineEdit.new()
var tag := LineEdit.new()
var _body := Control.new()
var _choices := MenuButton.new()


func open(initial: String, target: Dictionary, root_model: Dictionary) -> void:
	if force_native:
		gui_embed_subwindows = false
	name = &"StorySceneRename"
	title = "シーン名を変更"
	transient = true
	exclusive = true
	unresizable = true
	get_ok_button().hide()
	get_cancel_button().hide()
	add_theme_stylebox_override("panel",SceneDialog._face("efefef","efefef"))
	add_child(_body)
	_body.custom_minimum_size = Vector2(350,56)
	caption.name = &"StorySceneName"
	tag.name = &"StorySceneLabel"
	caption.text = initial
	tag.text = SceneDialog._settings(target).get("label","")
	for field: LineEdit in [caption,tag]:
		var y := 12 if field == caption else 39
		var label := Label.new()
		label.text = "名前" if field == caption else "ラベル"
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_place(label,12,y,39,21)
		field.caret_blink = true
		var normal := SceneDialog._face("ffffff","888888",3)
		if field == tag:
			normal.border_width_right = 0
		field.add_theme_stylebox_override("normal",normal)
		field.add_theme_stylebox_override("read_only",SceneDialog._face("ffffff","888888",3))
		field.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
		field.add_theme_color_override("selection_color",Color("0078d7"))
		field.add_theme_color_override("caret_color",Color.BLACK)
		field.text_submitted.connect(_submit)
		_place(field,51,y,300 if field == caption else 278,21 if field == caption else 25)
	_choices.flat = false
	_choices.focus_mode = Control.FOCUS_NONE
	for state in ["normal","focus","hover","pressed"]:
		var face := SceneDialog._face("ffffff" if state in ["normal","focus"] else "e5f3ff","888888")
		face.border_width_left = 0
		_choices.add_theme_stylebox_override(state,face)
	_choices.draw.connect(_arrow)
	_place(_choices,329,39,22,25)
	var menu := _choices.get_popup()
	menu.force_native = force_native
	for item: String in SceneDialog.scene_labels(root_model):
		menu.add_item(item)
	menu.min_size.x = 300
	menu.about_to_popup.connect(_align)
	menu.index_pressed.connect(_choose)
	canceled.connect(queue_free)
	popup_centered(Vector2i(363,72))
	caption.grab_focus()
	caption.select_all()


func _place(control: Control, x: int, y: int, w: int, h: int) -> void:
	control.position = Vector2(x,y-1)
	control.add_theme_font_override("font",Ui.regular())
	control.add_theme_font_size_override("font_size",13)
	control.add_theme_color_override("font_color",Color.BLACK)
	_body.add_child(control)
	control.size = Vector2(w,h)


func _arrow() -> void:
	_choices.draw_polyline(PackedVector2Array([Vector2(6,10),Vector2(11,15),Vector2(16,10)]),Color("444444"),1,true)


func _align() -> void:
	var menu := _choices.get_popup()
	var point := tag.get_global_rect().position if gui_embed_subwindows else tag.get_screen_position()
	menu.position = Vector2i(roundi(point.x),menu.position.y)
	_fit_menu.call_deferred()


func _fit_menu() -> void:
	var menu := _choices.get_popup()
	if menu.visible:
		menu.size = Vector2i(300,menu.size.y)


func _choose(index: int) -> void:
	tag.text = _choices.get_popup().get_item_text(index)
	tag.grab_focus()


func _submit(_value: String) -> void:
	hide()
	confirmed.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		hide()
		queue_free()
