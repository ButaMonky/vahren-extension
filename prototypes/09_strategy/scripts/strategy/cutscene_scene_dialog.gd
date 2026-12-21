# シーンリストの作成・設定窓。値は入力欄の文字のまま scene_settings に入れる。
# 解像度と背景色は下見とゲームの描画に効き、フレームレートはタイムラインの刻みとスクリプトの obj.frame などの基準になる
# （ゲームの描画の速さは縛らない。読み方は cutscene_scene_values.gd）。
extends Window

const Ui := preload("cutscene_ui_font.gd")
const Profile := preload("cutscene_scene_profile.gd")
const SIZES := ["3840×2160","2560×1440","1920×1080","1280×720","1024×768","640×480","320×240"]
const RATES := ["120","119.88","60","59.94","30","29.97","24","23.976","15","12","10"]
const AUDIO := ["96000","88200","48000","44100","32000","24000","16000","8000"]

var _board: Control
var _source: Dictionary
var _editing := false
var _track := {}
var _target := {}
var _initial := {}
var fields := {}
var _ok := Button.new()
var _profiles := {}
var _profile_name: LineEdit
var _notice := Label.new()
var _timeout := Timer.new()


# 一覧を分離した場合はその窓の上に開く。
static func open(board: Control, host: Window, editing := false, track: Dictionary = {}) -> void:
	if board.shot.is_empty() or board._media_import_thread != null:
		return
	board._finish_current_gesture()
	board.pause()
	var dialog := new()
	dialog._board = board
	dialog._source = board.shot
	dialog._editing = editing
	dialog._track = track
	dialog._target = track.get("shot",board.shot) if editing else board._navigation.document(board.shot)
	board.tree_exiting.connect(dialog._cancel, CONNECT_ONE_SHOT)
	dialog.name = &"StorySceneSettings" if editing else &"StorySceneCreate"
	dialog.title = "シーンの設定" if editing else "シーンを作成"
	dialog.hide()
	dialog.force_native = host != board.get_window()
	host.add_child(dialog)
	dialog._build()


# 実機のクライアント領域内の位置と寸法。
func _place(control: Control, x: int, y: int, w: int, h: int) -> void:
	control.position = Vector2(x,y)
	control.add_theme_font_override("font",Ui.regular())
	control.add_theme_font_size_override("font_size",13)
	for key in ["font_color","font_focus_color","font_hover_color","font_pressed_color","caret_color"]:
		control.add_theme_color_override(key,Color.BLACK)
	add_child(control)
	control.size = Vector2(w,h)


# Windowsの入力欄の枠線と背景。
static func _face(color: String, border: String, inset := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color)
	box.border_color = Color(border)
	box.set_border_width_all(1)
	box.content_margin_left = inset
	box.content_margin_right = inset
	return box


# ラベルと区切り線。
func _caption(text: String, y: int, w := 122) -> void:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(label,12,y,w,21)


# 数値の手入力と候補からの選択に同じ欄を使う。
func _field(key: String, text: String, y: int, choices: Array = [], x := 134, w := 300, combo := true) -> void:
	var field := LineEdit.new()
	if key == "profile":
		_profile_name = field
	else:
		fields[key] = field
	field.name = "Scene_" + key
	field.text = text
	field.caret_blink = true
	field.add_theme_constant_override("minimum_character_width",1)
	var normal := _face("ffffff","888888",3)
	if combo:
		normal.border_width_right = 0
	field.add_theme_stylebox_override("normal",normal)
	field.add_theme_stylebox_override("read_only",_face("ffffff","888888",3))
	# 設定を開いたときの名前欄だけ、実機の選択枠に合わせる。
	var focus_border := "646464" if key == "title" and _editing else "1874cb"
	var focus := _face("ffffff",focus_border,3)
	focus.draw_center = false
	field.add_theme_stylebox_override("focus",focus)
	field.add_theme_color_override("font_placeholder_color",Color("444444"))
	field.add_theme_color_override("selection_color",Color("0078d7"))
	if key == "profile":
		field.placeholder_text = "設定のプリセットから読込"
		field.text_submitted.connect(func(_text: String): _load_profile(field.text))
	else:
		field.text_submitted.connect(func(_text: String): _submit())
	_place(field,x,y,w - 22 if combo else w,25 if combo else 21)
	if not combo:
		return
	var arrow := MenuButton.new()
	arrow.name = "Choices_" + key
	arrow.flat = false
	arrow.focus_mode = Control.FOCUS_NONE
	for state in ["normal","disabled","focus"]:
		var edge := _face("ffffff","888888")
		edge.border_width_left = 0
		arrow.add_theme_stylebox_override(state,edge)
	for state in ["hover","pressed"]:
		arrow.add_theme_stylebox_override(state,_face("e5f3ff","2279bb"))
	arrow.draw.connect(func(): arrow.draw_polyline(PackedVector2Array([Vector2(6,10),Vector2(11,15),Vector2(16,10)]),Color("444444"),1,true))
	if key == "profile":
		var edge_profile := arrow.get_theme_stylebox("normal")
		focus.border_width_right = 0
		var selected := _face("ffffff","1874cb")
		selected.border_width_left = 0
		field.focus_entered.connect(func(): arrow.add_theme_stylebox_override("normal",selected))
		field.focus_exited.connect(func(): arrow.add_theme_stylebox_override("normal",edge_profile))
	_place(arrow,x+w-22,y,22,25)
	arrow.get_popup().force_native = force_native
	for item: String in choices:
		arrow.get_popup().add_item(item)
	if key == "profile":
		arrow.get_popup().index_pressed.connect(_select_profile)
	else:
		arrow.get_popup().index_pressed.connect(_choose.bind(key,choices))
	arrow.get_popup().min_size.x = w
	arrow.get_popup().about_to_popup.connect(_align_menu.bind(arrow,field))



# メニューは矢印ではなく値の左端に揃える。
func _align_menu(arrow: MenuButton, field: LineEdit) -> void:
	var popup := arrow.get_popup()
	var point := field.get_screen_position()
	if gui_embed_subwindows:
		point = field.get_global_rect().position
	popup.position = Vector2i(roundi(point.x), popup.position.y)


# 解像度は幅・高さどちらの候補から選んでも対で入れる。
func _choose(index: int, key: String, choices: Array) -> void:
	var value: String = choices[index]
	if key in ["width","height"]:
		var pair := value.split("×")
		fields.width.text = pair[0]
		fields.height.text = pair[1]
	else:
		fields[key].text = value
	fields[key].grab_focus()


func _profile_controls() -> void:
	_field("profile","",332,[],12,211)
	_refresh_profiles()
	var save := Button.new()
	save.name = &"SaveProfile"
	save.tooltip_text = "設定のプリセットを保存"
	var face := _face("fbfbfb","b8b8b8")
	face.set_corner_radius_all(3)
	save.add_theme_stylebox_override("normal",face)
	for state in ["hover","pressed","focus"]:
		save.add_theme_stylebox_override(state,_face("e5f3ff","2279bb"))
	save.draw.connect(Profile.draw_icon.bind(save))
	save.pressed.connect(_save_profile)
	_place(save,227,332,25,25)
	_notice.add_theme_stylebox_override("normal",_face("ffffe1","777777",5))
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_notice,12,303,0,24)
	_notice.hide()
	_timeout.one_shot = true
	_timeout.timeout.connect(_notice.hide)
	add_child(_timeout)


func _refresh_profiles() -> void:
	_profiles = Profile.read_all()
	var names := _profiles.keys()
	names.sort()
	var menu: PopupMenu = $Choices_profile.get_popup()
	menu.clear()
	for caption: String in names:
		menu.add_item(caption)


func _select_profile(index: int) -> void:
	_load_profile($Choices_profile.get_popup().get_item_text(index))


func _load_profile(caption: String) -> void:
	caption = caption.strip_edges()
	if not _profiles.has(caption):
		return
	_notice.hide()
	_profile_name.text = caption
	for key in Profile.KEYS:
		fields[key].text = _profiles[caption][key]
	fields.background.text_changed.emit(fields.background.text)
	_profile_name.grab_focus()
	_profile_name.select_all()


func _notify_profile(message: String) -> void:
	_notice.text = message
	_notice.size.x = 0
	_notice.show()
	_timeout.start(2.5)


func _save_profile() -> void:
	var caption := _profile_name.text.strip_edges()
	if caption.is_empty():
		_profile_name.grab_focus()
		_notify_profile("保存するプリセット名を設定してください")
		return
	if _values(Profile.KEYS).is_empty():
		_notify_profile("値が不正です")
		return
	if Profile.save(caption,fields) != OK:
		_notify_profile("設定のプリセットを保存できませんでした")
		return
	_profile_name.text = caption
	_refresh_profiles()
	_notify_profile("設定のプリセットを保存しました")


# 動画書き出し用の行は配置だけを示す。
func _inactive(text: String, x: int, y: int, w: int) -> void:
	var control := Button.new()
	control.disabled = true
	control.text = text
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.clip_text = true
	control.add_theme_color_override("font_disabled_color",Color("777777"))
	control.add_theme_stylebox_override("disabled",_face("f5f5f5","b0b0b0",4))
	_place(control,x,y,w,25)
	if w > 30:
		control.draw.connect(func(): control.draw_polyline(PackedVector2Array([Vector2(w-17,10),Vector2(w-12,15),Vector2(w-7,10)]),Color("777777"),1,true))


static func _settings(model: Dictionary) -> Dictionary:
	var data: Variant = model.get("scene_settings")
	if not data is Dictionary:
		return {}
	var result: Dictionary = data.duplicate()
	for key in ["label", "background"]:
		if not result.get(key, "") is String:
			result.erase(key)
	return result


# 名前変更と設定の両方で同じ候補を同じ順に出す。
static func scene_labels(root: Dictionary) -> Array:
	var labels: Array = []
	var root_label: String = _settings(root).get("label","")
	if not root_label.is_empty():
		labels.append(root_label)
	for entry: Dictionary in root.get("editor_scenes",[]):
		var label: String = _settings(entry.shot).get("label","")
		if not label.is_empty() and label not in labels:
			labels.append(label)
	return labels


# 作成時の既定値はRootから引き継ぐ。
func _build() -> void:
	if force_native:
		gui_embed_subwindows = false
	transient = true
	exclusive = true
	unresizable = true
	var bg := ColorRect.new()
	bg.color = Color("efefef")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root: Dictionary = _board._navigation.document(_source)
	var settings: Dictionary = _settings(_target)
	var labels := scene_labels(root)
	var captions := ["名前","ラベル","解像度","フレームレート","サンプリングレート","背景色"]
	for i in captions.size():
		_caption(captions[i],12+27*i)
	_field("title",_board._scene_title(_track) if _editing else _board._navigation.next_title(root),12,[],134,300,false)
	_field("label",settings.get("label","") if _editing else "",39,labels)
	_field("width",str(settings.get("width",1920)),66,SIZES,134,148)
	_field("height",str(settings.get("height",1080)),66,SIZES,286,148)
	_field("rate",str(settings.get("rate",int(_board.MARKER_FPS) if _editing else 30)),93,RATES)
	_field("audio",str(settings.get("audio",int(AudioServer.get_mix_rate()) if _editing else 44100)),120,AUDIO)
	_field("background",settings.get("background","") if _editing else "",147,[],134,275,false)
	fields.background.placeholder_text = "透明"
	var sample := ColorPickerButton.new()
	sample.color = Color.from_string(fields.background.text, Color.TRANSPARENT)
	sample.add_theme_stylebox_override("normal",_face("ffffff","666666"))
	sample.color_changed.connect(func(color: Color): fields.background.text = "#" + color.to_html(true))
	fields.background.text_changed.connect(func(value: String): sample.color = Color.from_string(value,Color.TRANSPARENT))
	_place(sample,413,147,21,21)
	var slash := Control.new()
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slash.draw.connect(_draw_transparent.bind(slash))
	sample.add_child(slash)
	slash.visible = sample.color.a == 0.0
	slash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sample.color_changed.connect(func(color: Color): slash.visible = color.a == 0.0)
	fields.background.text_changed.connect(func(_value: String): slash.visible = sample.color.a == 0.0)
	for y in [184,321]:
		var rule := ColorRect.new()
		rule.color = Color("999999")
		_place(rule,12,y,420,1)
	_caption("出力リサイズ",201)
	_caption("出力フレームレート変換",228)
	_caption("音声出力",255)
	_inactive("なし",134,201,148)
	_inactive("なし",286,201,148)
	_inactive("なし",134,228,300)
	_inactive("する",134,255,300)
	_caption("出力設定はファイル出力時に適用されます",288,422)
	_profile_controls()
	_ok.text = "OK"
	var normal := _face("fbfbfb","b8b8b8")
	normal.set_corner_radius_all(4)
	_ok.add_theme_stylebox_override("normal",normal)
	for state in ["hover","pressed","focus","disabled"]:
		_ok.add_theme_stylebox_override(state,_face("e5f3ff","2279bb"))
	_ok.pressed.connect(_submit)
	_place(_ok,350,334,84,21)
	close_requested.connect(_cancel)
	popup_centered(Vector2i(446,367))
	for key: String in fields:
		_initial[key] = fields[key].text
	fields.title.grab_focus()
	fields.title.select_all()


# 実機の透明色見本は右下がりの斜線。
func _draw_transparent(slash: Control) -> void:
	slash.draw_rect(Rect2(0,0,21,21),Color("efefef"))
	slash.draw_rect(Rect2(0,0,21,21),Color("666666"),false)
	slash.draw_line(Vector2(1,1),Vector2(20,20),Color("333333"),1)


# 不完全な入力は該当する欄に戻し、編集面は作らない。
func _values(keys: Array) -> Dictionary:
	var values := {}
	for key: String in keys:
		var field: LineEdit = fields[key]
		var text := field.text.strip_edges()
		var valid := true
		match key:
			"title": valid = not text.is_empty()
			"width","height","audio": valid = text.is_valid_int() and text.to_int() > 0
			"rate": valid = text.is_valid_float() and is_finite(text.to_float()) and text.to_float() > 0
			"background": valid = text.is_empty() or Color.html_is_valid(text)
		if not valid:
			field.grab_focus()
			field.select_all()
			return {}
		values[key] = text
	return values


func _submit() -> void:
	if not visible or not is_instance_valid(_board) or not is_same(_source,_board.shot):
		_cancel()
		return
	var values := _values(fields.keys())
	if values.is_empty():
		return
	if _editing:
		if values != _initial and _still_editable():
			var before: Dictionary = _board._edit_view()
			if values.title != _initial.title:
				_target.scene_name = values.title
			values.erase("title")
			var settings: Dictionary = _settings(_target)
			for key: String in values:
				if values[key] != _initial[key]:
					settings[key] = values[key]
			if not settings.is_empty():
				_target.scene_settings = settings
			_board._changed("シーンの設定",before)
		_cancel()
		return
	var caption: String = values.title
	values.erase("title")
	hide()
	_board._navigation.create_scene(_board,caption,values)
	queue_free()


# 解放した帯や、履歴で別の子に置き換わった帯には書き込まない。
func _still_editable() -> bool:
	if _track.is_empty():
		return is_same(_source,_target)
	return not _track.get("locked",false) and is_same(_track.get("shot"),_target) and _source.tracks.any(
		func(item: Dictionary) -> bool: return is_same(item,_track))


# 閉じる操作では作品に触れない。
func _cancel() -> void:
	hide()
	queue_free()


# Escでも閉じる。
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_cancel()
