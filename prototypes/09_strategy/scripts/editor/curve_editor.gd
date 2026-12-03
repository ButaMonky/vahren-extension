extends VBoxContainer
signal changed

const NO_POINT := Vector2i(-1, 0)
var curve := preload("repeat_curve.gd").new()
var histogram := PackedInt32Array()
var readout:=Label.new()
var canvas:=Control.new()
var precision:=preload("curve_precision.gd").new()
var selected:=-1
var drag_part:=0
var dragging:=false
var repeat_controls:=HBoxContainer.new()
var preset_path:="user://height-curve.json"
var height_waves:=false
var tracks
var lane_press: InputEventMouseButton
var press_area := Rect2()
var click_timer: Timer
var last_single := {}
var show_point_cursor := false
var _pointer_target := NO_POINT

func _ready() -> void:
	canvas.custom_minimum_size=Vector2(256,132 if tracks!=null else 144)
	canvas.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(canvas)
	canvas.draw.connect(_draw_chart)
	canvas.gui_input.connect(_input_chart)
	if show_point_cursor:
		canvas.mouse_exited.connect(_leave_plot)
		canvas.visibility_changed.connect(_reset_plot_cursor)
	add_child(readout)
	var bar:=HBoxContainer.new()
	add_child(bar)
	var choices:=OptionButton.new()
	for name_text in ["直線","ゆるやか","急","S字","階段4段"]: choices.add_item(name_text)
	if height_waves or tracks!=null:
		for name_text in ["ベジェ","サイン波","コサイン波","三角波"]: choices.add_item(name_text)
		choices.tooltip_text="波の形を選んだあと、点を動かして調整できます。"
		choices.select(-1)
		choices.text="縦断の形を選ぶ"
	bar.add_child(choices)
	choices.item_selected.connect(func(i):
		if (height_waves or tracks!=null) and (i==0 or i>=5):
			var amplitude:float=-1.
			if tracks!=null:
				var limits:Vector2=tracks.range_for(self)
				amplitude=minf(.5,16./maxf(1.,limits.y-limits.x)) if height_waves else .25
			curve.set_height_shape(choices.get_item_text(i),precision.relative,amplitude)
		else: curve.preset(i)
		selected=-1
		update_curve())
	for writing in [true,false]:
		var b:=Button.new()
		b.text="曲線を保存" if writing else "曲線を開く"
		bar.add_child(b)
		b.pressed.connect(func():
			if writing:
				var file:=FileAccess.open(preset_path,FileAccess.WRITE)
				if file: file.store_string(JSON.stringify(curve.to_dict()))
			elif FileAccess.file_exists(preset_path):
				var data=JSON.parse_string(FileAccess.get_file_as_string(preset_path))
				if data is Dictionary and curve.from_dict(data): update_curve())
	var repeat_button:=CheckButton.new()
	repeat_button.text="くり返し";bar.add_child(repeat_button)
	add_child(repeat_controls);repeat_controls.visible=false
	repeat_button.toggled.connect(func(v):repeat_controls.visible=v)
	var count:=preload("number_slider.gd").new();count.prefix="回数";count.min_value=1;count.max_value=256;count.value=curve.cycles;repeat_controls.add_child(count)
	var span:=preload("number_slider.gd").new();span.prefix="長さ";span.suffix="マス";span.max_value=4096;span.step=.1;span.value=curve.length_cells;span.tooltip_text="0 は回数指定";repeat_controls.add_child(span)
	var mirrors:=CheckButton.new();mirrors.text="鏡映し";mirrors.button_pressed=curve.mirror;repeat_controls.add_child(mirrors)
	var stack:=CheckButton.new();stack.text="終点から続ける";stack.button_pressed=curve.accumulate;repeat_controls.add_child(stack)
	count.value_changed.connect(func(v):curve.cycles=int(v);update_curve())
	span.value_changed.connect(func(v):curve.length_cells=v;update_curve())
	mirrors.toggled.connect(func(v):curve.mirror=v;update_curve())
	stack.toggled.connect(func(v):curve.accumulate=v;update_curve())
	# 開き直し・プリセットの読込・絶対／相対の切替後にも実際のくり返し設定を表示する。
	changed.connect(func():
		count.set_value_no_signal(curve.cycles)
		span.set_value_no_signal(curve.length_cells)
		mirrors.set_pressed_no_signal(curve.mirror)
		stack.set_pressed_no_signal(curve.accumulate)
		count.bar.queue_redraw()
		span.bar.queue_redraw())
	var expand:=Button.new();expand.text="くり返しを広げる";repeat_controls.add_child(expand)
	expand.pressed.connect(func():curve.expand_repeats();count.set_value_no_signal(1);span.set_value_no_signal(0);mirrors.set_pressed_no_signal(false);stack.set_pressed_no_signal(false);selected=-1;update_curve())
	precision.setup(self)
	if tracks!=null:
		canvas.mouse_exited.connect(precision.hover.hide)
		click_timer=Timer.new()
		click_timer.one_shot=true
		click_timer.wait_time=.5
		add_child(click_timer)
		click_timer.timeout.connect(_single_lane_click)
		# 3本の共通の数値表示は上部に置き、表を開くボタンはプリセットの横に並べる。
		readout.hide()
		var table_toggle:Control=get_child(precision.fields.get_index()-1)
		table_toggle.reparent(bar)
	_coord(0)

func update_curve() -> void:
	canvas.queue_redraw()
	changed.emit()

func _coord(x: float) -> void:
	readout.text="%.3f → %.3f"%[x,curve.sample(x)]

# 作業中の曲線の座標系。比較時は該当する段の矩形を返す。
func plot_rect() -> Rect2:
	if tracks!=null: return tracks.lane_rect(tracks.id_for(self))
	return Rect2(Vector2.ZERO,canvas.size)

func _pos(v: Vector2) -> Vector2:
	var area:=plot_rect()
	return area.position+Vector2(v.x,1-v.y)*area.size

func _draw_chart() -> void:
	if tracks!=null:
		tracks.draw_plot(self)
		var limits:Vector2=tracks.range_for(self)
		if is_equal_approx(limits.x,limits.y):return
	else:
		_draw_single_curve()
	_draw_edit_points()

# 単独で使う調整画面では、従来の目盛りとヒストグラムを描く。
func _draw_single_curve() -> void:
	var s:=canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO,s),Color("#232936"))
	if not histogram.is_empty():
		var peak:=1
		for count in histogram: peak=maxi(peak,count)
		for i in histogram.size():
			var h:=s.y*histogram[i]/peak
			canvas.draw_rect(Rect2(i*s.x/histogram.size(),s.y-h,s.x/histogram.size()+0.5,h),Color("#546478"))
	for i in range(1,4):
		canvas.draw_line(Vector2(s.x*i/4,0),Vector2(s.x*i/4,s.y),Color.DIM_GRAY)
		canvas.draw_line(Vector2(0,s.y*i/4),Vector2(s.x,s.y*i/4),Color.DIM_GRAY)
	var path:=PackedVector2Array()
	for i in 129: path.append(_pos(Vector2(i/128.0,curve.sample(i/128.0))))
	canvas.draw_polyline(path,Color.WHITE,2,true)

# 繰り返しの元曲線や取っ手は、操作中の曲線だけに表示する。
func _draw_edit_points() -> void:
	if curve.periods()!=1:
		var base:=PackedVector2Array()
		for i in 129:base.append(_pos(Vector2(i/128.,curve.unit_sample(i/128.))))
		canvas.draw_polyline(base,Color.SKY_BLUE,1)
	if selected>=0 and selected<curve.nodes.size():
		for side in [-1,1]:
			if selected+side<0 or selected+side>=curve.nodes.size():continue
			var grip:=_pos(curve.control(selected,side))
			canvas.draw_line(_pos(curve.nodes[selected]),grip,Color.GOLD)
			canvas.draw_circle(grip,4,Color.GOLD)
	for i in [0,curve.nodes.size()-1]:
		if i==selected or curve.nodes.size()<2:continue
		var end:=_pos(curve.control(i,1 if i==0 else -1))
		canvas.draw_line(_pos(curve.nodes[i]),end,Color.GOLD);canvas.draw_circle(end,4,Color.GOLD)
	for p in curve.nodes:
		canvas.draw_circle(_pos(p),4,tracks.active_color() if tracks!=null else Color.SKY_BLUE)
	if _pointer_target.x >= 0 and _pointer_target.x < curve.nodes.size():
		var point := curve.nodes[_pointer_target.x] if _pointer_target.y == 0 else curve.control(_pointer_target.x, _pointer_target.y)
		canvas.draw_arc(_pos(point), 6.5, 0, TAU, 24, Color.WHITE, 1.5, true)

# ホバーとクリックに同じ当たり判定を使い、重なった取っ手と点でも表示と操作を合わせる。
func _target_at(position: Vector2, include_handles: bool) -> Vector2i:
	var count := curve.nodes.size()
	if include_handles:
		if selected >= 0 and selected < count:
			for side: int in [-1, 1]:
				if selected + side >= 0 and selected + side < count and _pos(curve.control(selected, side)).distance_to(position) < 7:
					return Vector2i(selected, side)
		if count > 1:
			for index: int in [0, count - 1]:
				var side := 1 if index == 0 else -1
				if _pos(curve.control(index, side)).distance_to(position) < 7:
					return Vector2i(index, side)
	for index in count:
		if _pos(curve.nodes[index]).distance_to(position) < 9:
			return Vector2i(index, 0)
	return NO_POINT

# 入力によって変わった点の位置と持ち手を、同じイベントでカーソルへ反映する。
func _input_chart(ev: InputEvent) -> void:
	_handle_chart_input(ev)
	if not show_point_cursor or not ev is InputEventMouse:
		return
	var left_held: bool = (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		left_held = ev.pressed
	_update_plot_cursor(ev.position, left_held)

# 比較中は編集中の段だけが対象。離したあとはポインターの位置から判定し直す。
func _update_plot_cursor(position: Vector2, left_held: bool) -> void:
	if left_held and dragging and selected >= 0:
		_show_plot_cursor(Vector2i(selected, drag_part), true)
		return
	if left_held and lane_press != null:
		_show_plot_cursor(_target_at(lane_press.position, true), true)
		return
	if tracks != null:
		var limits: Vector2 = tracks.range_for(self)
		if tracks.id_for(self) != tracks.active_id or tracks.section_shown or is_equal_approx(limits.x, limits.y):
			_reset_plot_cursor()
			return
		var area := plot_rect()
		if tracks.compare.button_pressed and (position.y < area.position.y or position.y > area.end.y):
			_reset_plot_cursor()
			return
		if not area.grow(4).has_point(position):
			_reset_plot_cursor()
			return
	if not Rect2(Vector2.ZERO, canvas.size).has_point(position):
		_reset_plot_cursor()
		return
	_show_plot_cursor(_target_at(position, true), false)

func _show_plot_cursor(target: Vector2i, held: bool) -> void:
	var shape := Control.CURSOR_ARROW
	if target.x >= 0:
		shape = Control.CURSOR_DRAG if held else Control.CURSOR_MOVE
	if canvas.mouse_default_cursor_shape != shape:
		canvas.mouse_default_cursor_shape = shape
	if _pointer_target != target:
		_pointer_target = target
		canvas.queue_redraw()

func _reset_plot_cursor() -> void:
	_show_plot_cursor(NO_POINT, false)

func _leave_plot() -> void:
	if not dragging:
		_reset_plot_cursor()

func _handle_chart_input(ev: InputEvent) -> void:
	var area:=plot_rect()
	if tracks!=null:
		if tracks.id_for(self)!=tracks.active_id or tracks.section_shown:return
		if tracks.compare.button_pressed and _comparison_input(ev,area):return
		if ev is InputEventMouseMotion or ev is InputEventMouseButton:
			tracks.select_station(clampf((ev.position.x-area.position.x)/area.size.x,0,1))
			if not dragging and not area.grow(4).has_point(ev.position):return
			if not dragging and tracks.compare.button_pressed and (ev.position.y<area.position.y or ev.position.y>area.end.y):return
		var limits:Vector2=tracks.range_for(self)
		if is_equal_approx(limits.x,limits.y):return
	if ev is InputEventKey:
		if precision.key(ev):canvas.accept_event()
		return
	if not(ev is InputEventMouseButton or ev is InputEventMouseMotion): return
	_edit_chart(ev,area)

# 比較中の単クリックは二打目を待つ。ドラッグは動き始めた時点で編集に引き渡す。
func _comparison_input(ev: InputEvent, area: Rect2) -> bool:
	if ev is InputEventMouseMotion and lane_press!=null and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if ev.position.distance_to(lane_press.position)<4: return true
		finish_lane_click(true)
		return false
	if not ev is InputEventMouseButton or ev.button_index!=MOUSE_BUTTON_LEFT:return false
	if not ev.pressed:
		if lane_press!=null: click_timer.start()
		dragging=false
		return true
	if ev.position.y<area.position.y or ev.position.y>area.end.y:return false
	if ev.double_click:
		click_timer.stop()
		lane_press=null
		dragging=false
		if not last_single.is_empty():
			# OS がゆっくりした二打を認めた場合も、一打目より前の曲線と選択に戻す。
			curve.from_dict(last_single.curve)
			selected=last_single.selected
			drag_part=last_single.part
			update_curve()
			if last_single.draft==null:tracks.dialog.edited_profiles.erase(last_single.key)
			else:tracks.dialog.edited_profiles[last_single.key]=last_single.draft
			last_single.clear()
		tracks.expanded=not tracks.expanded
		tracks.redraw()
		return true
	if not area.grow(4).has_point(ev.position):return true
	var limits:Vector2=tracks.range_for(self)
	if not is_equal_approx(limits.x,limits.y):
		lane_press=ev.duplicate()
		press_area=area
	canvas.grab_focus()
	return true

# OS の二打の間隔は利用者が変更できる。次の入力までは、一打分を戻せるように控える。
func _single_lane_click() -> void:
	var id:String=tracks.id_for(self)
	var key:String=tracks.dialog.height_key() if id=="height" else id+"_curve"
	var previous := {"curve":curve.to_dict(),"selected":selected,"part":drag_part,"key":key,"draft":tracks.dialog.edited_profiles.get(key)}
	finish_lane_click()
	last_single=previous

# 先に別の操作へ移った場合も、保留した一打は元の座標で一度だけ反映する。
func finish_lane_click(held:=false) -> void:
	last_single.clear()
	if lane_press==null:return
	click_timer.stop()
	var press:=lane_press
	lane_press=null
	_edit_chart(press,press_area,held)
	dragging=held

# 判定済みの入力を、押した時点の作図領域に合わせて編集する。
func _edit_chart(ev: InputEvent,area: Rect2, adjust_input:=true) -> void:
	var uv: Vector2=((ev.position-area.position)/area.size).clamp(Vector2.ZERO,Vector2.ONE)
	uv.y=1-uv.y
	if adjust_input:uv=precision.adjust(uv,ev)
	_coord(uv.x)
	var pts:=curve.nodes.duplicate()
	var flags:=curve.smooth.duplicate()
	if ev is InputEventMouseButton:
		if not ev.pressed:
			dragging=false
			return
		dragging=ev.button_index==MOUSE_BUTTON_LEFT
		var target := _target_at(ev.position, dragging)
		selected = target.x
		drag_part = target.y
		if drag_part != 0:
			return
		if ev.button_index==MOUSE_BUTTON_RIGHT:
			if selected>0 and selected<pts.size()-1:
				pts.remove_at(selected)
				flags.remove_at(selected)
			selected=-1
		elif ev.button_index==MOUSE_BUTTON_LEFT:
			if selected>=0 and ev.double_click: flags[selected]=1-flags[selected];curve.handles.erase(selected)
			elif selected<0 and uv.x>0 and uv.x<1:
				selected=0
				while pts[selected].x<uv.x: selected+=1
				pts.insert(selected,uv)
				flags.insert(selected,1)
	elif selected>=0 and dragging:
		if drag_part!=0:
			curve.set_control(selected,drag_part,uv);update_curve();return
		if selected==0 or selected==pts.size()-1: uv.x=pts[selected].x
		else: uv.x=clampf(uv.x,pts[selected-1].x+0.000001,pts[selected+1].x-0.000001)
		pts[selected]=uv
	else: return
	if curve.configure(pts,flags): update_curve()
