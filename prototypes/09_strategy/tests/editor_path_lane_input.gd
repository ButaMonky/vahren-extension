# パスの高さの編集面に、比較段を拡大する二打と数値・適用の確定キーを送る。
# 比較の切り替えだけで曲線の点や選択、地図の下見が変わらないことも調べる。
extends "res://tests/editor_path_easing_tracks.gd"

func _initialize() -> void:
	await launch()
	var original_embed := root.gui_embed_subwindows
	ed._height_ui.select_tool("path")
	ed.path_tool.command("新規")
	var model = ed.path_tool.Model
	ed.path_tool.active().lines = [{"closed":false,"nodes":[model.node(Vector2(4.5,12.5)),model.node(Vector2(28.5,12.5))]}]
	ed.path_tool.line_index = 0
	for embedded: bool in [true,false]:
		if not embedded and not DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS): continue
		root.gui_embed_subwindows = embedded
		for code: Key in [KEY_ENTER,KEY_KP_ENTER]:
			ed.path_tool.open_height_profile()
			await settle()
			form = ed.path_tool.profile_window
			check("指定した表示方法で開く " + str(embedded), is_instance_valid(form) and form.is_embedded() == embedded)
			if not is_instance_valid(form): continue
			if embedded and code == KEY_ENTER: await compare_gestures()
			await check_apply_key(code)
	root.gui_embed_subwindows = original_embed
	await finish("パス比較段の拡大と確定キー")

# 親窓のヒット判定を通し、通常の一打と OS が二打目につける印を順に送る。
func double_at(point: Vector2, slow := false) -> void:
	await motion(point,root.get_mouse_position())
	for i in 2:
		for down: bool in [true,false]:
			var event := InputEventMouseButton.new()
			event.position = point
			event.global_position = point
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			event.double_click = down and i == 1
			event.pressed = down
			root.push_input(event,true)
		await settle()
		if slow and i == 0: await create_timer(.65).timeout

# 空白と既存点をそれぞれ二打し、段の高さだけが往復することを確かめる。
func compare_gestures() -> void:
	var tracks = form.tracks_panel
	await press_form_button(form,tracks.compare)
	var chart = form.longitudinal
	chart.selected = 1
	var before := {}
	for id: String in IDS: before[id] = settings_for(id)
	var heights: PackedInt32Array = ed.map.heights.duplicate()
	var normal: Rect2 = tracks.lane_rect("height")
	var base: Vector2 = chart.canvas.global_position
	await double_at(form_point(base + normal.position + normal.size * Vector2(.38,.56)))
	var large: Rect2 = tracks.lane_rect("height")
	check("空白の二打で選択段が広がり測点と選択点を保持", large.size.y > normal.size.y * 1.5 and absf(tracks.station-.38)<.01 and chart.selected == 1)
	for id: String in ["width","soft"]:
		var other: Rect2 = tracks.lane_rect(id)
		await double_at(form_point(base + other.get_center()))
		check("他の段は細く残り二打でも拡大も編集もしない " + id, other.size.y > 0 and other.size.y < normal.size.y and other.position.x == normal.position.x and other.size.x == normal.size.x and tracks.lane_rect("height") == large and settings_for(id) == before[id])
	var node_pos: Vector2 = chart._pos(chart.curve.nodes[0])
	await double_at(form_point(base+node_pos),true)
	await create_timer(.6).timeout
	check("点の二打で元の大きさに戻り選択を保持", tracks.lane_rect("height") == normal and chart.selected == 1)
	for id: String in IDS: check("二打では点・滑らかさ・範囲を保持 " + id, settings_for(id) == before[id])
	check("下見の全マスが一致", ed.map.heights == heights)

# 窓へ通常のキーイベントを送る。文字キーでは入力する文字も指定する。
func send_key(dialog: Window, code: Key, character := 0, repeat_press := false) -> void:
	for down: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = character if down else 0
		event.pressed = down
		event.echo = repeat_press and down
		if dialog.is_embedded(): root.push_input(event,true)
		else: dialog.push_input(event,true)
	await settle()

# 同じ確定キーでも、数値を入力中なら値を受け取り、曲線に戻ったら下見を記録する。
func check_apply_key(code: Key) -> void:
	var field = form.tracks_panel.maximum
	var target := 73 if field.value != 73 else 86
	form.grab_focus()
	field.get_line_edit().grab_focus()
	await settle()
	field.get_line_edit().select_all()
	for digit: String in str(target):
		await send_key(form,digit.unicode_at(0) as Key,digit.unicode_at(0))
	await send_key(form,code)
	check("数値の確定で窓を保ち、入力を保存 " + str(code), is_instance_valid(form) and form.active and form.track_range("height").y == target)
	if not is_instance_valid(form): return
	form.longitudinal.canvas.grab_focus()
	var old_count := 0
	for item: Dictionary in ed.history._past:
		if item.label == "パスで高さを決める": old_count += 1
	await send_key(form,code,0,true)
	check("押し続けた反復入力で確定しない " + str(code), is_instance_valid(form) and form.active)
	if not is_instance_valid(form): return
	var preview: PackedInt32Array = ed.map.heights.duplicate()
	await send_key(form,code)
	var new_count := 0
	for item: Dictionary in ed.history._past:
		if item.label == "パスで高さを決める": new_count += 1
	check("確定キーで閉じて下見を一度だけ記録 " + str(code), not is_instance_valid(form) and old_count + 1 == new_count and ed.map.heights == preview)
	if is_instance_valid(form):
		form.finish(false)
		await settle()
