# シーン名を変更する小窓。名前と任意のラベルをまとめて確定する。
# 設定窓と同じ候補・入力欄の色を使用する。
extends ConfirmationDialog

const SceneDialog := preload("cutscene_scene_dialog.gd")
const Ui := preload("cutscene_ui_font.gd")
var caption := LineEdit.new()
var tag: LineEdit
var _body := Control.new()
var _choices: MenuButton
var _duplicating := false
var _preset := false


func _prepare() -> void:
	if force_native:
		gui_embed_subwindows = false
	name = &"StorySceneDuplicate" if _duplicating else &"StorySceneRename"
	title = "シーンを複製" if _duplicating else "シーン名を変更"
	transient = true
	exclusive = true
	unresizable = true
	get_ok_button().hide()
	get_cancel_button().hide()
	add_theme_stylebox_override("panel",SceneDialog._face("efefef","efefef"))
	add_child(_body)
	_body.custom_minimum_size = Vector2(345,28) if _duplicating else Vector2(350,56)
	canceled.connect(queue_free)
	caption.name = &"StorySceneName"


# 複製は空の名前欄だけを出し、ラベルは元の面から引き継ぐ。
func open_duplicate() -> void:
	_duplicating = true
	_prepare()
	_field(caption,46,12)
	wrap_controls = false
	min_size = Vector2i(358,45)
	popup_centered(Vector2i(358,45))
	caption.grab_focus()


func open(initial: String, target: Dictionary, root_model: Dictionary, preset := false) -> void:
	_preset = preset
	_prepare()
	if preset:
		title = "プリセットを作成 - シーン"
		name = &"StoryScenePreset"
	tag = LineEdit.new()
	_choices = MenuButton.new()
	tag.name = &"StorySceneLabel"
	caption.text = initial
	tag.text = SceneDialog._settings(target).get("label","")
	var x := 94 if preset else 51
	_field(caption,x,12)
	_field(tag,x,39)
	_choices.flat = false
	_choices.focus_mode = Control.FOCUS_NONE
	for state in ["normal","focus","hover","pressed"]:
		var face := SceneDialog._face("ffffff" if state in ["normal","focus"] else "e5f3ff","888888")
		face.border_width_left = 0
		_choices.add_theme_stylebox_override(state,face)
	_choices.draw.connect(_arrow)
	_place(_choices,x+278,39,22,25)
	var menu := _choices.get_popup()
	menu.force_native = force_native
	for item: String in SceneDialog.scene_labels(root_model):
		menu.add_item(item)
	menu.min_size.x = 300
	menu.about_to_popup.connect(_align)
	menu.index_pressed.connect(_choose)
	popup_centered(Vector2i(x+312,72))
	caption.grab_focus()
	caption.select_all()


func _field(field: LineEdit, x: int, y: int) -> void:
	var label := Label.new()
	label.text = ("プリセット名" if _preset else "名前") if field == caption else "ラベル"
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(label,12,y,x-12,21)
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
	_place(field,x,y,300 if field == caption else 278,21 if field == caption else 25)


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
	if (_duplicating or _preset) and caption.text.strip_edges().is_empty():
		caption.grab_focus()
		return
	hide()
	confirmed.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		hide()
		queue_free()
