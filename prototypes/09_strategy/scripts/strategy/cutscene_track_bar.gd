# カットシーンの数値欄。中央の値と左右の増減ボタンを同じ高さに揃える。
# 共通の数値入力と履歴の操作はそのまま使う。マウスとキーの操作は AviUtl2 に合わせる（#1563）。
#  - ホイールだけでは値を変えず、設定画面のスクロールに渡す。Ctrl＋ホイールで値を変える。
#  - 押しただけでは値が飛ばない。Alt＋クリックで押した位置の値にする。
#  - ドラッグは押した所からの差で動かす。Shift を押している間は細かく動く。
#  - ＋/－ボタンとドラッグ中の ←/→ キーは最小単位（step）ずつ。
#  - 直接入力に計算式（100*2+5 など）を打つと、確定した時にその答えの数に置き換える。
extends "res://scripts/editor/number_slider.gd"

const Calc := preload("res://scripts/strategy/cutscene_calc.gd")
const NumberCaption := preload("res://scripts/strategy/cutscene_number_caption.gd")

# Shift＋ドラッグのときに 1px の量に掛ける倍率。AviUtl2 は刻みを10倍細かくする（静的解析からの推定）。
const FINE_DRAG_RATIO := 0.1
# 1px で動く量の上限。AviUtl2 の既定と同じ 10（静的解析からの推定）。
const DRAG_PER_PIXEL_MAX := 10.0
# 1px で動く量の下限は最小単位のこの倍（静的解析からの推定）。
const DRAG_PER_PIXEL_MIN_RATIO := 0.05

var inspector_row := false
var dash_at_zero := false
var endpoint := false
var coordinate := false
var key_time := INF
var pair: HBoxContainer
var pair_active := false
# Alt＋クリックで始めたドラッグは、押した位置の値に追従する。
var _jump_drag := false
# ドラッグ中に Shift を押したか離したかを見て、そこから測り直す。
var _fine_drag := false
# 実機で確認した図形の固定Xだけ、ドラッグ中の背景色を切り替える。
var _figure_x_drag_draw := false


func _init() -> void:
	# ↺ のボタンは使わない（_ready で隠す）。文字を持たせないので字形探しが起きない。
	reset_button = false


# 数値の両端に増減を置き、他のエディターには影響させない。
# 見た目の上書きは begin_bulk_theme_override でまとめる。木に入った後で1つずつ上書きすると、
# そのたびに見た目の通知と大きさの計算が走り、帯を選ぶたびの欄の作り直しが重くなる。
func _ready() -> void:
	super()
	begin_bulk_theme_override()
	# Ctrl なしのホイールを親のスクロールまで届けるため、横棒と本体は入力を通す。
	# それ以外のマウス入力は横棒で受け取り、親へは渡さない（_input_bar）。
	mouse_filter = Control.MOUSE_FILTER_PASS
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.tooltip_text = "ドラッグ：値を増減　Shift＋ドラッグ：細かく　Alt＋クリック：押した位置の値　Ctrl＋ホイール：増減　文字をクリック：直接入力"
	set_process_input(false)
	self_modulate.a = 0
	get_line_edit().begin_bulk_theme_override()
	get_line_edit().add_theme_font_size_override("font_size", 12)
	get_line_edit().add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	get_line_edit().add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	get_line_edit().end_bulk_theme_override()
	strip.move_child(strip.get_child(1), 0)
	strip.get_child(3).hide()
	var menu := get_line_edit().get_menu()
	menu.add_separator()
	menu.add_item("設定を初期化", 1625)
	menu.id_pressed.connect(_reset_from_menu)
	if endpoint:
		strip.get_child(0).hide()
		strip.get_child(2).hide()
	custom_minimum_size = Vector2(60 if endpoint else 94, 22 if inspector_row else 23)
	add_theme_font_size_override("font_size", 12)
	end_bulk_theme_override()
	get_line_edit().alignment = HORIZONTAL_ALIGNMENT_CENTER
	get_line_edit().text_changed.connect(_keep_formula_chars)
	for node in strip.get_children():
		if node is Button:
			node.begin_bulk_theme_override()
			node.add_theme_font_size_override("font_size", 12)
			node.custom_minimum_size.x = 11 if inspector_row else 15
			if inspector_row and node.visible:
				node.clip_text = true
				for color in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
					node.add_theme_color_override(color, Color.TRANSPARENT)
				node.draw.connect(_draw_step.bind(node, node.text == "+"))
			for style in ["hover", "pressed", "disabled", "focus"]:
				node.add_theme_stylebox_override(style, StyleBoxEmpty.new())
			if not inspector_row:
				node.add_theme_color_override("font_color", Color("ababab"))
			node.end_bulk_theme_override()


func _draw_step(button: Button, plus: bool) -> void:
	var ink := Color("606060") if not button.is_hovered() else Color.WHITE
	button.draw_rect(Rect2(1, 9, 9, 4), ink)
	if plus:
		button.draw_rect(Rect2(4, 6, 3, 10), ink)


# 小数部は最低2桁を確保する。
func _display_number() -> String:
	if dash_at_zero and value == 0.0:
		return "---"
	return "%.*f" % [digits if digits >= 0 else maxi(2, step_decimals(step)), value]


# 数字に重ねてクリックしたときだけ直接入力に入る。
func _number_bounds() -> Rect2:
	var width := minf(bar.size.x, get_theme_default_font().get_string_size(_display_number(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6)
	return Rect2((bar.size.x - width) * 0.5, 0, width, bar.size.y)


# Xの名前はキーが1個あるときも共通。図形の選択欄と時計の状態も確かめる。
func _is_fixed_figure_x() -> bool:
	if not inspector_row or endpoint or pair_active or name != &"StoryPropertyValue_x":
		return false
	var rows := get_node_or_null("../..")
	var caption := get_node_or_null("../StoryPropertyLabel_x") as NumberCaption
	return rows is VBoxContainer and rows.name == &"StoryPropertyRows" \
		and caption != null and not caption.animated \
		and rows.find_child("StoryFigureType", true, false) is OptionButton


func _set_figure_x_drag_draw(active: bool) -> void:
	if _figure_x_drag_draw != active:
		_figure_x_drag_draw = active
		bar.queue_redraw()


# 数値欄に現在の位置を縦線で表示する。
func _draw_bar() -> void:
	var font := get_theme_default_font()
	var bounds := Rect2(Vector2.ZERO, bar.size)
	var highlighted := _figure_x_drag_draw and held and editable and _is_fixed_figure_x()
	bar.draw_rect(bounds, Color("7070c0") if highlighted else Color("606060"))
	if endpoint:
		var left := get_index() == 0
		var edge := 0.0 if left else bar.size.x - 2
		var inner := 3.0 if left else bar.size.x - 4
		bar.draw_rect(Rect2(edge, 0, 2, bar.size.y), Color("909090"))
		bar.draw_rect(Rect2(inner, 0, 1, bar.size.y), Color("909090"))
	elif inspector_row:
		for x in [0.0, bar.size.x - 2]:
			bar.draw_rect(Rect2(x, 0, 2, bar.size.y), Color("909090"))
	else:
		bar.draw_rect(bounds, Color("858585"), false)
	if not endpoint and max_value > min_value:
		var x := clampf(inverse_lerp(min_value, max_value, value), 0, 1) * bar.size.x
		bar.draw_line(Vector2(x, 1), Vector2(x, bar.size.y - 1), Color("373737"), 2)
	var baseline := (bar.size.y - font.get_height(12)) * 0.5 + font.get_ascent(12)
	bar.draw_string(font, Vector2(0, baseline), _display_number(), HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 12)

# 数値を直接入力するときのメニューから、その行だけを元の値に戻す。
func _reset_from_menu(id: int) -> void:
	if id != 1625 or not editable:
		return
	get_line_edit().text = str(initial)
	_button("↺")
	get_line_edit().release_focus()


# 端点の短い横棒では、押した位置からの移動量で調整する。
func _at_position(x: float, fine: bool) -> void:
	if not endpoint:
		super(x, fine)
		return
	# 2.1.21aのX・Yは12pxで120変化する。
	var unit := 10.0 if coordinate else minf(_increment(false), maxf(step, (max_value - min_value) / 100.0))
	value = start_value + (x - origin.x) * unit * (FINE_DRAG_RATIO if fine else 1.0)


# 最小単位。step が 0 の欄でも動けるように小さな値を使う。
func _unit() -> float:
	return step if step > 0 else 0.001


# 1px あたりの量。棒の幅いっぱい動かすと、表示している範囲（最小〜最大）を動き切る。
func drag_per_pixel(fine: bool) -> float:
	var amount := (max_value - min_value) / maxf(bar.size.x, 1)
	amount = clampf(amount, _unit() * DRAG_PER_PIXEL_MIN_RATIO, DRAG_PER_PIXEL_MAX)
	return amount * (FINE_DRAG_RATIO if fine else 1.0)


# ドラッグの量を丸める刻み。最小単位の 1・2・5・10… 倍のうち、1px の量を超えない最大のもの。
func drag_quantum(per_pixel: float) -> float:
	var quantum := _unit()
	var turn := 0
	while true:
		var next := quantum * (2.5 if turn % 3 == 1 else 2.0)
		if next > per_pixel + 0.000001:
			break
		quantum = next
		turn += 1
	return quantum


# 押した所からの差で値を決める。Alt＋クリックで始めたときだけ位置の値にする。
func _drag_to(x: float, fine: bool) -> void:
	if _jump_drag:
		super._at_position(x, false)
		return
	if fine != _fine_drag:
		# 途中で Shift を変えたら、今の位置と値から測り直して値を飛ばさない。
		_fine_drag = fine
		origin.x = x
		start_value = value
		return
	if endpoint:
		_at_position(x, fine)
		return
	var per_pixel := drag_per_pixel(fine)
	value = start_value + snappedf((x - origin.x) * per_pixel, drag_quantum(per_pixel))


# 棒のマウス操作。Ctrl なしのホイールだけは受け取らずに親（スクロール）へ渡す。
func _input_bar(event: InputEvent) -> void:
	if event is InputEventPanGesture:
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		if not event.ctrl_pressed or event.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return
		if event.pressed and editable:
			# Ctrl＋Shift＋ホイールは最小単位ずつ。
			var amount := _unit() if event.shift_pressed else _increment(false)
			var before := value
			value += amount * (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			# 相対ドラッグの基準には、上下限で止まった分を除く実際の増減だけを反映する。
			if held and not _jump_drag and value != before:
				if (before == max_value and not allow_greater) or (before == min_value and not allow_lesser):
					# 端から内側へ戻したときは、ドラッグで端を越えた距離を持ち越さない。
					origin.x = event.position.x
					start_value = value
				else:
					start_value += value - before
		bar.accept_event()
		return
	bar.accept_event()
	if not editable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_set_figure_x_drag_draw(false)
			held = true
			set_process_input(true)
			origin = event.position
			start_value = value
			_fine_drag = event.shift_pressed
			_jump_drag = event.alt_pressed and not endpoint
			var bounds := _number_bounds()
			pending_text_click = not _jump_drag and (bounds.has_point(origin) or _label_bounds(bounds).has_point(origin))
			if _jump_drag:
				_drag_to(origin.x, false)
		elif held:
			held = false
			_set_figure_x_drag_draw(false)
			set_process_input(false)
			if pending_text_click:
				_edit()
			else:
				released.emit()
	elif event is InputEventMouseMotion and held:
		if pending_text_click and absf(event.position.x - origin.x) < 2:
			return
		pending_text_click = false
		if not _figure_x_drag_draw and not _jump_drag and not is_equal_approx(event.position.x, origin.x) and _is_fixed_figure_x():
			_set_figure_x_drag_draw(true)
		_drag_to(event.position.x, event.shift_pressed)


# 別の埋込み窓へ移ったときは保持だけ解き、直接入力を開かない。
func finish_embedded_window_drag() -> bool:
	if not held:
		return false
	held = false
	pending_text_click = false
	_jump_drag = false
	set_process_input(false)
	bar.queue_redraw()
	return true


# ドラッグ中の ←/→ は最小単位で 1 つずつ動かす。押した所からの差も同じだけずらす。
func _input(event: InputEvent) -> void:
	if not held or not editable or not event is InputEventKey or not event.pressed:
		return
	if event.keycode not in [KEY_LEFT, KEY_RIGHT]:
		return
	var amount := _unit() * (1 if event.keycode == KEY_RIGHT else -1)
	pending_text_click = false
	start_value += amount
	value += amount
	get_viewport().set_input_as_handled()


# ＋/－ボタンは最小単位ずつ。↺は初期値に戻す。
func _button(symbol: String) -> void:
	if not editable:
		return
	if symbol == "↺":
		value = initial
	else:
		value += _unit() * (-1 if symbol == "−" else 1)


# Enter で確定する前に、計算式を答えの数に置き換える。
func _edit_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_apply_formula()
	super(event)


# 打った文字を計算して、欄の文字を答えの数にする。SpinBox はその数をそのまま読む。
# 式が読めない・答えが数にならないときは、元の値に戻す（値は変えない）。
# Godot の SpinBox は自前で式を実行するが、記号の意味が AviUtl2（Lua）と違い、関数も通るので使わない。
func _apply_formula() -> void:
	var field := get_line_edit()
	var result := Calc.number_field(field.text)
	field.text = String.num(result.value, 12) if result.ok else str(value)


# AviUtl2 の数値欄と同じく、数字と計算の記号だけを打てるようにする。
func _keep_formula_chars(text: String) -> void:
	var kept := ""
	for character in text:
		if Calc.FIELD_CHARS.contains(character):
			kept += character
	if kept == text:
		return
	var field := get_line_edit()
	var caret := field.caret_column - (text.length() - kept.length())
	field.text = kept
	field.caret_column = clampi(caret, 0, kept.length())


# 現在値の直接入力を終えたときは表示中の区間に戻す。
# 欄の外を押して確定したときも、SpinBox が読む前に計算式を数にしておく。
func _end_edit() -> void:
	if editing:
		_apply_formula()
		# 下見で先に対象が切り替わる前に、編集中だった固定欄の値を確定する。
		# 欄を破棄しているときは、入力部より先に増減ボタン列がツリーから外れる。
		if inspector_row and editable and not endpoint and not pair_active and strip.is_inside_tree():
			if float(get_line_edit().text) != value:
				apply()
	super()
	if pair != null:
		show_pair(pair_active)


func show_pair(active: bool) -> void:
	pair_active = active
	if pair == null and active:
		pair = HBoxContainer.new()
		pair.add_theme_constant_override("separation", 2)
		add_child(pair)
		pair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if pair != null:
		pair.visible = active and not editing
		strip.visible = not active and not editing
