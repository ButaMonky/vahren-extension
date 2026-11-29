# パスに沿う高さ・左右の幅・縁のぼかしを、同じ距離軸で表示する。
# タブで編集する曲線を選び、比較時もその曲線の段だけに入力を渡す。
extends VBoxContainer

const IDS := ["height", "width", "soft"]
const TITLES := {"height":"高さ", "width":"幅", "soft":"ぼかし"}
const COLORS := {"height":Color("#77d5ea"), "width":Color("#f7bb70"), "soft":Color("#c8a5ff")}
const NumberSlider := preload("number_slider.gd")

var dialog
var visible_ids := IDS.duplicate()
var charts := {}
var tabs := {}
var active_id := "height"
var station := -1.0
var compare := CheckButton.new()
var minimum := NumberSlider.new()
var maximum := NumberSlider.new()
var header := HBoxContainer.new()
var settings := HBoxContainer.new()
var editors_box := VBoxContainer.new()
var value_label: Label
var relative := OptionButton.new()
var samples := {}
var initial_ranges := {}
var section_shown := false
var syncing := false
var expanded := false

# 編集に使う画面と三本の曲線を用意する。詳細欄のみ縦にスクロールする。
func setup(host) -> void:
	dialog = host
	value_label = host.station_label
	if host.terrain_path:
		visible_ids = ["width"]
		active_id = "width"
		charts = {"width":host.width_editor}
	else:
		charts = {"height":host.longitudinal, "width":host.width_editor, "soft":host.soft_editor}
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(header)
	var group := ButtonGroup.new()
	for id: String in visible_ids:
		var tab := Button.new()
		tab.name = "Track_" + id
		tab.text = TITLES[id]
		tab.toggle_mode = true
		tab.button_group = group
		tab.add_theme_color_override("font_color", COLORS[id])
		tab.add_theme_color_override("font_pressed_color", COLORS[id])
		tab.add_theme_color_override("font_hover_pressed_color", COLORS[id])
		tab.tooltip_text = {"height":"中心の高さ（縦断）","width":"中心から左右それぞれの幅（マス）","soft":"左右の縁のぼかし（マス）。実際のぼかしは、その地点の中心から片側の縁までの幅が上限です。"}[id]
		header.add_child(tab)
		tabs[id] = tab
		tab.pressed.connect(choose_track.bind(id))
	compare.name = "CompareTracks"
	compare.text = "3本を比較"
	compare.tooltip_text = "3段の横軸は同じ距離です。編集中の段をダブルクリックすると拡大し、もう一度で元に戻ります。"
	if host.terrain_path:
		var terrain_id:String = host.ed.tools[host.ed._tool_numbers.tool_terrain].current
		var terrain_name:Label = Label.new()
		terrain_name.text = "塗る地形　" + str(host.ed.map.terrain_defs.get(terrain_id,{}).get("name",terrain_id))
		header.add_child(terrain_name)
	header.add_child(compare)
	compare.visible = visible_ids.size()>1
	compare.toggled.connect(func(_on): expanded = false; redraw())
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value_label.tooltip_text = "測点での各曲線の値。ぼかしがその地点の片側の幅を超えると、地図には片側の幅まで反映します。"
	header.add_child(value_label)
	add_child(settings)
	for field in [minimum, maximum]:
		var lower: bool = field == minimum
		field.name = "TrackMinimum" if lower else "TrackMaximum"
		field.prefix = "最小" if lower else "最大"
		field.tooltip_text = "最小と最大を同じ値にすると一定になります。"
		settings.add_child(field)
		field.value_changed.connect(_change_limit.bind(lower))
	relative.name = "HeightReference"
	relative.add_item("絶対")
	relative.add_item("相対")
	settings.add_child(relative)
	relative.item_selected.connect(_change_reference)
	var align := Button.new()
	align.text = "パスの点に合わせる"
	align.tooltip_text = "パスの点の位置に曲線の点を合わせる"
	settings.add_child(align)
	align.pressed.connect(_align_points)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	editors_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(editors_box)
	for id: String in visible_ids:
		var chart = charts[id]
		chart.tracks = self
		if id != "height": chart.preset_path = "user://path-%s-curve.json" % id
		editors_box.add_child(chart)
		chart.changed.connect(_curve_changed.bind(id))
		chart.visible = id == active_id
	tabs[active_id].set_pressed_no_signal(true)

# 数値を入力する間とキャンセルボタンでは、部品自身に確定キーを渡す。
func _input(event: InputEvent) -> void:
	if not is_instance_valid(dialog) or not dialog.active: return
	var chart = charts[active_id]
	if event is InputEventMouseButton and event.pressed and not event.double_click:
		chart.finish_lane_click()
	if not event is InputEventKey or not event.pressed: return
	chart.finish_lane_click()
	if event.keycode not in [KEY_ENTER, KEY_KP_ENTER]: return
	if event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.meta_pressed: return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus == dialog.get_cancel_button(): return
	get_viewport().set_input_as_handled()
	if not event.echo: dialog.finish(true)

# 断面を編集する間は、縦断のタブと範囲設定を退避する。
func show_section(on: bool) -> void:
	section_shown = on
	header.visible = not on
	settings.visible = not on
	charts[active_id].visible = not on
	select_station(-1)

# 表示対象の曲線を切り替え、地図の測点の色も更新する。
func choose_track(id: String) -> void:
	charts[active_id].finish_lane_click()
	charts[active_id].dragging = false
	charts[active_id].visible = false
	active_id = id
	charts[id].visible = true
	tabs[id].set_pressed_no_signal(true)
	sync_controls()
	dialog.ed.path_tool.refresh_profile_marker()

# 数値と色を他の編集部品にも渡す。
func id_for(chart) -> String:
	return charts.find_key(chart)

func range_for(chart) -> Vector2:
	return dialog.track_range(id_for(chart))

func active_color() -> Color:
	return COLORS[active_id]

# 範囲の初期化と表示の切り替えは、曲線の再計算を発火させない。
func sync_controls() -> void:
	syncing = true
	var limits: Vector2 = dialog.track_range(active_id)
	var is_height := active_id == "height"
	var range_key := active_id + ("_relative" if is_height and dialog.opts.get("relative",false) else "")
	if not initial_ranges.has(range_key): initial_ranges[range_key] = limits
	var original: Vector2 = initial_ranges[range_key]
	for field in [minimum, maximum]:
		field.min_value = -255 if is_height and dialog.opts.get("relative",false) else 0
		field.max_value = 255 if is_height else (128 if active_id == "width" else 64)
		field.step = 1 if is_height else 0.1
		field.suffix = "" if is_height else " マス"
		field.set_value_no_signal(limits.x if field == minimum else limits.y)
		field.initial = original.x if field == minimum else original.y
		field.bar.queue_redraw()
	relative.visible = is_height
	relative.select(int(dialog.opts.get("relative",false)))
	syncing = false
	charts[active_id].precision.refresh()
	redraw()

# 相対と絶対の高さを切り替え、各モードの曲線と範囲を復元する。
func _change_reference(index: int) -> void:
	dialog.opts.relative = bool(index)
	dialog.load_profile()
	sync_controls()

# 両端を含む範囲。反対側を越えた時だけ、もう片方も同じ値に動かす。
func _change_limit(value: float, lower: bool) -> void:
	if syncing: return
	var limits: Vector2 = dialog.track_range(active_id)
	if lower: limits = Vector2(value, maxf(value, limits.y))
	else: limits = Vector2(minf(limits.x, value), value)
	dialog.set_track_range(active_id, limits.x, limits.y)
	sync_controls()

# 選択中の曲線へ、地図上の各点と同じ距離の制御点を追加する。
func _align_points() -> void:
	var line: Dictionary = dialog.selected_line()
	var chart = charts[active_id]
	var path := preload("path_model.gd").curve(line)
	for i in line.get("nodes", []).size():
		var t := preload("path_model.gd").station(line, i, path)
		preload("path_model.gd").profile_point(chart.curve, t, chart.curve.sample(t))
	chart.update_curve()

# 曲線変更時だけ標本を捨てる。測点の移動時は描画だけを更新する。
func _curve_changed(id: String) -> void:
	samples.erase(id)
	redraw()

func redraw() -> void:
	charts[active_id].canvas.queue_redraw()
	var length: float = charts[active_id].curve.span_cells
	var active_limits: Vector2 = dialog.track_range(active_id)
	var fixed := is_equal_approx(active_limits.x, active_limits.y)
	var hint := "　固定値（最小と最大が同じ）" if fixed else ""
	if station < 0:
		value_label.text = "始点 0 ～ 終点 %.1f マス" % length + hint
		return
	var parts := PackedStringArray(["距離 %.1f マス" % (length * station)])
	for id: String in visible_ids:
		var limits: Vector2 = dialog.track_range(id)
		parts.append("%s %s" % [TITLES[id], String.num(lerpf(limits.x, limits.y, charts[id].curve.sample(station)), 1)])
	value_label.text = "　".join(parts) + hint

# 地図と全段で共通の現在距離を保持する。
func select_station(x: float) -> void:
	if is_equal_approx(station, x): return
	station = x
	redraw()
	dialog.ed.path_tool.refresh_profile_marker()

# 同じ左右余白を使い、重ね描き・三段表示とも距離の位置を一致させる。
func lane_rect(id: String) -> Rect2:
	var size_px: Vector2 = charts[active_id].canvas.size
	var area := Rect2(60, 6, maxf(1, size_px.x-74), maxf(1, size_px.y-28))
	if compare.button_pressed:
		var pitch := area.size.y / (5. if expanded else 3.)
		var row := IDS.find(id)
		if expanded and row > IDS.find(active_id): row += 2
		area.position.y += row * pitch + 2
		area.size.y = maxf(1, pitch * (3 if expanded and id == active_id else 1) - 5)
	return area

# 最小と最大が等しいときは、各項目の入力可能な範囲を縦軸にする。
func _full_range(id: String) -> Vector2:
	match id:
		"height": return Vector2(-255 if dialog.opts.get("relative",false) else 0,255)
		"width": return Vector2(0,128)
		_: return Vector2(0,64)

# 縦の目盛りは重ね表示で編集項目の数値、比較表示で各段の範囲を示す。
func _draw_grid(canvas: Control, id: String) -> void:
	var area := lane_rect(id)
	var font := canvas.get_theme_default_font()
	var limits: Vector2 = dialog.track_range(id)
	var ink: Color = COLORS[id]
	if compare.button_pressed and id == active_id:
		canvas.draw_rect(Rect2(0,area.position.y-2,canvas.size.x,area.size.y+4), Color("#293645"))
	for i in 5:
		var x := area.position.x + area.size.x*i/4.
		canvas.draw_line(Vector2(x,area.position.y),Vector2(x,area.end.y), Color("#475564"))
	if compare.button_pressed:
		var compact := area.size.y < 25
		var title_y := area.get_center().y + (5 if compact else 0)
		canvas.draw_string(font,Vector2(6,title_y),TITLES[id],HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
		if compact: return
		var span_text := String.num(limits.x,1)
		if not is_equal_approx(limits.x,limits.y): span_text += "–"+String.num(limits.y,1)
		canvas.draw_string(font,Vector2(6,title_y+13),span_text,HORIZONTAL_ALIGNMENT_LEFT,52,11,Color("#c2cbd3"))
		return
	if is_equal_approx(limits.x,limits.y): limits = _full_range(id)
	for i in 3:
		var y := area.end.y - area.size.y*i/2.
		canvas.draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("#384655"))
		var caption := String.num(lerpf(limits.x,limits.y,i/2.),1)
		canvas.draw_string(font,Vector2(3,clampf(y+4,15,area.end.y)),caption,HORIZONTAL_ALIGNMENT_RIGHT,48,13,ink)

# 全曲線を描いてから、曲線エディターが選択中の点と取っ手を重ねる。
func draw_plot(chart) -> void:
	var canvas: Control = chart.canvas
	var font := canvas.get_theme_default_font()
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color("#1e2731"))
	var order := visible_ids.duplicate()
	order.erase(active_id)
	order.append(active_id)
	for id: String in visible_ids:
		if compare.button_pressed or id==active_id: _draw_grid(canvas,id)
	var paths := {}
	for id: String in order:
		var area := lane_rect(id)
		var limits: Vector2 = dialog.track_range(id)
		var ink: Color = COLORS[id]
		if not samples.has(id):
			var values := PackedFloat32Array()
			for i in 129: values.append(charts[id].curve.sample(i/128.))
			samples[id] = values
		var points := PackedVector2Array()
		var fixed := is_equal_approx(limits.x,limits.y)
		var domain := _full_range(id)
		var level := inverse_lerp(domain.x,domain.y,limits.x)
		for i in 129:
			var y: float = level if fixed else samples[id][i]
			points.append(area.position + Vector2(i/128.,1.-y)*area.size)
		paths[id] = points
		canvas.draw_polyline(points, ink if id==active_id or compare.button_pressed else Color(ink,0.7), 2.5 if id==active_id else 1.5, true)
	if not compare.button_pressed:
		# 曲線が完全に重なっても、一定の間隔で各曲線の色が見える。
		for id: String in order:
			if id==active_id: continue
			var pts: PackedVector2Array = paths[id]
			for i in range(3+IDS.find(id)*4,126,16):
				canvas.draw_line(pts[i],pts[i+1],COLORS[id],2.5,true)
	var axis := lane_rect(active_id)
	var baseline := canvas.size.y-4
	var length: float = charts[active_id].curve.span_cells
	for i in 5:
		var label_text := "%s マス" % String.num(length*i/4.,1) if i==4 else String.num(length*i/4.,1)
		var x := axis.position.x + axis.size.x*i/4.
		if i==4: x -= font.get_string_size(label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		canvas.draw_string(font,Vector2(x,baseline),label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#b4c0cb"))
	if station>=0:
		var marker_x := axis.position.x + axis.size.x*station
		canvas.draw_dashed_line(Vector2(marker_x,4),Vector2(marker_x,baseline-14),Color.WHITE,1,4)
