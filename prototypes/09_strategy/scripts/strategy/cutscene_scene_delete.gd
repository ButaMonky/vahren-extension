# 一覧の行押下、－、時間軸、編集メニュー共通の確認窓。
extends Window

const Ui := preload("cutscene_ui_font.gd")
var _ok := Button.new()
var _cancel := Button.new()


static func open(board: Control, host: Window, entry: Dictionary) -> void:
	if entry.is_empty() or board._media_import_thread != null:
		return
	board._finish_current_gesture()
	board.pause()
	var owner: Dictionary = board.shot
	# 実機の確認の有無は、押下行とは別に現在の面に帯があるかで決まる。
	if owner.tracks.is_empty():
		board._navigation.delete_scene(board,entry)
		return
	var dialog := new()
	dialog.name = &"StorySceneDelete"
	dialog.title = board.get_window().title
	dialog.force_native = host != board.get_window()
	dialog.transient = true
	dialog.exclusive = true
	dialog.unresizable = true
	host.add_child(dialog)
	board.tree_exiting.connect(dialog.queue_free,CONNECT_ONE_SHOT)
	dialog.close_requested.connect(dialog.queue_free)
	dialog._build(is_same(owner,entry.shot))
	dialog._ok.pressed.connect(func():
		dialog.queue_free()
		if is_instance_valid(board) and is_same(board.shot,owner):
			board._navigation.delete_scene(board,entry), CONNECT_ONE_SHOT)


func _build(current: bool) -> void:
	var width := 342 if current else 302
	var body := ColorRect.new()
	body.color = Color.WHITE
	body.size = Vector2(width,204)
	add_child(body)
	var foot := ColorRect.new()
	foot.position.y = 128
	foot.size = Vector2(width,76)
	foot.color = Color("efefef")
	body.add_child(foot)
	body.draw.connect(_warning.bind(body))
	var label := Label.new()
	label.text = "現在のシーンを削除しますか？" if current else "シーンを削除しますか？"
	label.position = Vector2(90,52)
	label.size = Vector2(205 if current else 164,26)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font",Ui.regular())
	label.add_theme_font_size_override("font_size",17)
	label.add_theme_color_override("font_color",Color.BLACK)
	body.add_child(label)
	_button(_ok,"OK",79 if current else 38)
	_button(_cancel,"キャンセル",203 if current else 162)
	_cancel.pressed.connect(queue_free)
	popup_centered(Vector2i(width,204))
	_cancel.grab_focus()


func _button(button: Button, caption: String, x: int) -> void:
	button.text = caption
	button.position = Vector2(x+1,145)
	button.add_theme_font_override("font",Ui.regular())
	button.add_theme_font_size_override("font_size",17)
	for state in ["normal","hover","pressed","focus"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(4)
		box.set_border_width_all(1)
		box.border_color = Color("0067c0" if state=="focus" else "cecece")
		box.bg_color = Color("fcfcfc" if state=="normal" else "efefef")
		box.draw_center = state!="focus"
		button.add_theme_stylebox_override(state,box)
		button.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color.BLACK)
	add_child(button)
	button.size = Vector2(111,38)


func _warning(body: Control) -> void:
	var corners := [Vector2(56,46),Vector2(38,82),Vector2(74,82)]
	var points := PackedVector2Array()
	# 黄色い三角形の各頂点を半径3pxで丸める。
	for i in 3:
		var start: float = [TAU-0.46,PI+0.46,PI/2][i]
		var finish: float = [PI+0.46,PI/2,-0.46][i]
		for j in 9:
			points.append(corners[i]+Vector2.from_angle(lerpf(start,finish,j/8.0))*3)
	body.draw_colored_polygon(points,Color("ffcb00"))
	points.append(points[0])
	body.draw_polyline(points,Color("e6a000"),1.5,true)
	body.draw_line(Vector2(56,55),Vector2(56,70),Color.BLACK,3,true)
	body.draw_circle(Vector2(56,76),2,Color.BLACK)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		set_input_as_handled()
		queue_free()
