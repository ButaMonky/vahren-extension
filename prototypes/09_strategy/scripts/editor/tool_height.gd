# 高さを変える道具（上げる・下げる・平らに・なめらかに・坂を引く・段々を引く・段差をなおす）
#   坂はドラッグを始めたマスから指定した高低差で引く。終点の高さを直接指定することもできる。
extends "res://scripts/editor/shape_tool.gd"

const HeightShapes := preload("res://scripts/editor/height_shapes.gd")
const MODE_RAMP := 4
const MODE_TERRACE := 5
const MODE_RELAX := 6

var mode := 0          # 0 上げる 1 下げる 2 平らに 3 なめらかに 4 坂を引く 5 段々を引く 6 段差をなおす
var amount := 2
var _flat_h := 80:
	set(value):
		_flat_h = clampi(value, 0, 255)
		if is_instance_valid(_flat_spin):
			_flat_spin.set_value_no_signal(_flat_h)
		if editor != null and "_height_ui" in editor:
			editor._height_ui.refresh_paint_values()
var _flat_spin: SpinBox
var ramp_relative := true
var ramp_delta := 20
var _stroke_start_h := 0
var end_h := 20:       # 段々と、終点を直接指定した坂の終わりの高さ
	set(value):
		end_h = clampi(value, 0, 255)
		if mode == MODE_RAMP:
			ramp_relative = false
var steps := 4         # 段々の段の数
var _end_spin: SpinBox
var falloff := "flat"  # ブラシの効き方（HeightShapes.FALLOFFS）。四角・直線などの形では使わない
var strength := 1.0    # 強さ 0.05〜1.0（上げる・下げる・平らに・なめらかに）
var snap_step := 1     # 高さの刻み（1 = 刻まない）。どのやり方でも、決めた高さをこの倍数にそろえる
var _float := {}       # なぞっている間の高さ（小数）。少しずつ変えても丸めで消えないように


func _init() -> void:
	field = "heights"
	title = "高さ"
	hint = "[左ドラッグ] 高さを変える（押している間くり返す）　[右クリック] その場所の高さを「平らに」の高さにする"
	key = KEY_H


# 形の選択、やり方、やり方に応じた数値、それぞれの説明を分けて表示する。
func sections() -> Array:
	if editor != null and editor.mode == "height" and mode >= MODE_RAMP:
		return [["形", build_options], ["数値", _build_values], ["説明", _build_help]]
	return [["形", build_options], ["やり方", _build_methods], ["数値", _build_values], ["説明", _build_help]]


# 選んだやり方で使えるブラシの効き方、強さ、高さの刻みを上の帯に置く。
func build_quick(bar: HBoxContainer) -> void:
	if mode <= 3:
		bar.add_child(editor.make_label("ブラシの効き方"))
		var fb := OptionButton.new()
		for k in HeightShapes.FALLOFFS.size():
			fb.add_item(HeightShapes.FALLOFF_NAMES[k])
			if HeightShapes.FALLOFFS[k] == falloff:
				fb.selected = k
		fb.item_selected.connect(func(k: int) -> void: falloff = HeightShapes.FALLOFFS[k])
		bar.add_child(fb)
		bar.add_child(editor.make_label("強さ"))
		var sl := preload("number_slider.gd").new()
		sl.min_value = 0.05
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = strength
		sl.custom_minimum_size.x = 140
		var sv: Label = editor.make_label("%.2f" % strength)
		sl.value_changed.connect(func(v: float) -> void:
			strength = v
			sv.text = "%.2f" % v)
		bar.add_child(sl)
		bar.add_child(sv)
	if mode != MODE_RELAX:
		bar.add_child(editor.make_label("高さの刻み（1 = 刻まない）"))
		var ks: SpinBox = editor._spin(1, 32, snap_step)
		ks.value_changed.connect(func(v: float) -> void: snap_step = int(v))
		bar.add_child(ks)
		for v in [1, 2, 3, int(editor.data["rules"]["max_step"])]:
			bar.add_child(editor._button(str(v), func() -> void:
				snap_step = v
				ks.value = v))


# 高さを変えるやり方を選び直したら、数値と説明も更新する。
func _build_methods(box: VBoxContainer) -> void:
	var group := ButtonGroup.new()
	var methods := GridContainer.new()
	methods.columns = 2
	box.add_child(methods)
	var names := ["上げる", "下げる", "平らにする", "なめらかにする", "坂を引く", "段々を引く", "段差をなおす"]
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == mode
		b.custom_minimum_size = Vector2(118, 32)
		b.pressed.connect(func() -> void:
			mode = i
			editor._select_tool(editor.tool_i))
		methods.add_child(b)


# 選んだやり方で使う量、高さ、段の数の入力欄を作る。
func _build_values(box: VBoxContainer) -> void:
	if mode <= 1:
		box.add_child(editor.make_label("1回に変える量"))
		var sp: SpinBox = editor._spin(1, 20, amount)
		sp.value_changed.connect(func(v: float) -> void: amount = int(v))
		box.add_child(sp)
	elif mode == 2:
		box.add_child(editor.make_label("そろえる高さ（0～255）"))
		_flat_spin = editor._spin(0, 255, _flat_h)
		_flat_spin.value_changed.connect(func(v: float) -> void: _flat_h = int(v))
		box.add_child(_flat_spin)
		var slider := preload("number_slider.gd").new()
		slider.max_value = 255
		slider.step = 1
		_flat_spin.share(slider)
		box.add_child(slider)
	elif mode == MODE_RAMP or mode == MODE_TERRACE:
		if mode == MODE_RAMP:
			var target := OptionButton.new()
			target.add_item("始点からの高低差")
			target.add_item("終わりの高さ")
			target.select(0 if ramp_relative else 1)
			target.item_selected.connect(func(i: int) -> void:
				ramp_relative = i == 0
				editor._select_tool(editor.tool_i))
			box.add_child(target)
		if mode == MODE_RAMP and ramp_relative:
			box.add_child(editor.make_label("高低差（＋で上り、－で下り）"))
			_end_spin = editor._spin(-255, 255, ramp_delta)
			_end_spin.value_changed.connect(func(v: float) -> void: ramp_delta = int(v))
		else:
			box.add_child(editor.make_label("終わりの高さ（0～255）"))
			_end_spin = editor._spin(0, 255, end_h)
			_end_spin.value_changed.connect(func(v: float) -> void: end_h = int(v))
		box.add_child(_end_spin)
		if mode == MODE_TERRACE:
			box.add_child(editor.make_label("段の数"))
			var ss: SpinBox = editor._spin(2, 64, steps)
			ss.value_changed.connect(func(v: float) -> void: steps = int(v))
			box.add_child(ss)


# やり方ごとの操作と、高低差が地図で持つ意味を表示する。
func _build_help(box: VBoxContainer) -> void:
	if mode <= 3:
		box.add_child(editor.make_note("効き方は「ブラシ」の形のときだけ使います。なめらか・丸・とがりは、真ん中ほど強く、端ほど弱く効きます。強さを下げると、何度もなぞって少しずつ変えられます"))
	if mode == 2:
		box.add_child(editor.make_note("数値を入力するか、地図を右クリックして高さを採ります。"))
	elif mode == MODE_RELAX:
		box.add_child(editor.make_note("なぞった所の段差を、となりとの差が %d 以下（登れる坂）になるまでならします。なぞった所の外は動かしません" % int(editor.data["rules"]["max_step"])))
	elif mode == MODE_RAMP or mode == MODE_TERRACE:
		if mode == MODE_RAMP and ramp_relative:
			box.add_child(editor.make_note("前の坂の先端から引くと、その高さから続く坂を作れます。高さを刻んでも両端の高さは保ちます。"))
		box.add_child(editor.make_note("始めのマスから終わりのマスへドラッグします（幅はブラシの大きさ、Shift で45度刻み）。右クリックでそのマスの高さを終点に指定します。表示 →「崖」で登れない段差が赤い線で出ます"))
	box.add_child(editor.make_note("高さ1 = 画面で2ピクセル。となりとの差が %d までなら斜面、それより大きいと崖になります" % int(editor.data["rules"]["max_step"])))


# 左下に現在地と次の操作の結果を出す。
func status_text() -> String:
	if not editor.map.in_bounds(editor._hover):
		return ""
	var before: int = editor.map.h_at(editor._hover)
	match mode:
		0: return "高さ %d → %d" % [before, mini(255, before + amount)]
		1: return "高さ %d → %d" % [before, maxi(0, before - amount)]
		2: return "高さ %d → %d" % [before, _flat_h]
	if mode == MODE_RELAX:
		var cells_r: Array[Vector2i] = editor.brush_cells(editor._hover)
		var limit_r := int(editor.data["rules"]["max_step"])
		return "段差をなおす：ブラシの中の登れない段差 %d か所" % HeightShapes.count_steep(cells_r, limit_r, editor.map.h_at, editor.map.in_bounds)
	if mode == MODE_RAMP or mode == MODE_TERRACE:
		var title_ := "坂" if mode == MODE_RAMP else "段々"
		if not editor._painting:
			return "%s：ここから終わりの高さ %d へドラッグ（今の高さ %d）" % [title_, _target_height(before), before]
		var next := planned()
		if next.is_empty():
			return ""
		var worst := HeightShapes.max_step_within(next)
		var limit := int(editor.data["rules"]["max_step"])
		var end := Shapes.snapped(start, editor._hover) if Input.is_key_pressed(KEY_SHIFT) else Vector2i(editor._hover)
		return "%s：高さ %d → %d　中の段差 最大 %d（%s）" % [title_, next[start], next.get(end, _target_height(_stroke_start_h)), worst, "登れる" if worst <= limit else "登れない段差ができる"]
	return "高さ %d → %d" % [before, _smoothed(editor._hover)]


# 坂・段々はいつも直線の形で引く
func uses_shape() -> bool:
	return mode == MODE_RAMP or mode == MODE_TERRACE or super()


func _prepare() -> void:
	if (mode == MODE_RAMP or mode == MODE_TERRACE) and shape != 2:
		shape = 2
	super()


# 今ドラッグしている坂・段々を確定したときの {マス: 高さ}
func planned() -> Dictionary:
	if not (mode == MODE_RAMP or mode == MODE_TERRACE) or not editor.map.in_bounds(start):
		return {}
	_prepare()
	var end: Vector2i = Shapes.snapped(start, editor._hover) if Input.is_key_pressed(KEY_SHIFT) else editor._hover
	return plan(start, end, cells)


func _target_height(base: int) -> int:
	if mode == MODE_RAMP and ramp_relative:
		return clampi(base + ramp_delta, 0, 255)
	return HeightShapes.snap(end_h, snap_step)


# 下見と確定で同じ始点・高低差・刻みを使う。
func plan(a: Vector2i, b: Vector2i, list: Array[Vector2i]) -> Dictionary:
	var ha: int = _stroke_start_h if editor._painting and a == start else editor.map.h_at(a)
	var relative := mode == MODE_RAMP and ramp_relative
	var hb := _target_height(ha) if relative else end_h
	var next: Dictionary
	if mode == MODE_TERRACE:
		next = HeightShapes.terraces(list, a, b, ha, hb, steps)
	else:
		next = HeightShapes.ramp(list, a, b, ha, hb)
	if snap_step > 1:
		for c in next:
			var h: int = next[c]
			if relative:
				if h != ha and h != hb:
					next[c] = clampi(HeightShapes.snap(h, snap_step), mini(ha, hb), maxi(ha, hb))
			else:
				next[c] = HeightShapes.snap(h, snap_step)
	return next


func begin_stroke(c: Vector2i) -> void:
	super(c)
	if (mode == MODE_RAMP or mode == MODE_TERRACE) and editor.map.in_bounds(c):
		_stroke_start_h = editor.map.h_at(c)
	_float = {}


# ブラシの形（shape 0）のときの効き目。四角・直線・塗りつぶしは 1
func weight_at(c: Vector2i) -> float:
	if shape != 0 or falloff == "flat":
		return 1.0
	var center := Vector2(editor._hover)
	if editor.brush_diameter % 2 == 0: center += Vector2(0.5, 0.5)
	var distance := Vector2(c).distance_to(center)
	if editor.symmetry_mode != "none":
		for source: Vector2i in editor.symmetry_targets(c):
			distance = minf(distance, Vector2(source).distance_to(center))
	return HeightShapes.falloff_weight(falloff, distance / ((editor.brush_diameter + 1) * 0.5))


# なぞっている間の小数の高さ
func _current(c: Vector2i) -> float:
	return float(_float.get(c, float(editor.map.h_at(c))))


func _put(c: Vector2i, f: float) -> void:
	f = clampf(f, 0.0, 255.0)
	_float[c] = f
	editor.set_cell(c, "", HeightShapes.snap(f, snap_step), -1)


func repeat_interval() -> float:
	return 0.09 if mode <= 1 else 0.0


func apply(cells: Array[Vector2i]) -> void:
	var m = editor.map
	cells = editor.symmetry_cells(cells)
	match mode:
		0, 1:
			var d := float(amount if mode == 0 else -amount)
			for c in cells:
				_put(c, _current(c) + d * strength * weight_at(c))
		2:
			# 強さ1・平らな筆の目標値は全マスで共通。途中の小数を保持する必要がない。
			if strength == 1.0 and (falloff == "flat" or shape != 0):
				var level := HeightShapes.snap(_flat_h, snap_step)
				for c in cells: editor.set_cell(c, "", level, -1)
			else:
				for c in cells:
					_put(c, lerpf(_current(c), float(_flat_h), strength * weight_at(c)))
		3:
			# まわり8マスとの平均に少し近づける（強さ 1・平らなら半分だけ近づける）
			var next := {}
			for c in cells:
				next[c] = _smoothed_f(c, 0.5 * strength * weight_at(c))
			for c in next:
				_put(c, next[c])
		4, 5:
			var next := planned()
			var sources: Dictionary = editor.symmetry_sources(next.keys())
			for c in sources:
				editor.set_cell(c, "", next[sources[c]], -1)
		6:
			var next := HeightShapes.relax(cells, int(editor.data["rules"]["max_step"]), editor.map.h_at, editor.map.in_bounds)
			var tip:Dictionary=editor._height_ui.paint_options() if editor.mode=="height" and shape==0 and editor._height_ui.selected_id=="fix" else {}
			for c in next:
				var target:int=next[c]
				if not tip.is_empty():
					var w:float=editor.brush_tools.weight(tip,c,editor._cell_tip_center)
					if editor.symmetry_mode!="none":
						for mirror:Vector2i in editor.symmetry_targets(c):
							w=maxf(w,editor.brush_tools.weight(tip,mirror,editor._cell_tip_center))
					target=roundi(lerpf(editor.map.h_at(c),target,w))
				editor.set_cell(c,"",target,-1)


# なめらかにした高さ（小数）。k はどれだけ平均に近づけるか
func _smoothed_f(c: Vector2i, k: float) -> float:
	var sum := 0
	var count := 0
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := c + Vector2i(x, y)
			if editor.map.in_bounds(n):
				sum += editor.map.h_at(n)
				count += 1
	return lerpf(_current(c), float(sum) / count, k)


# 同じ計算を下見と確定に使い、複数マスはすべて計算した後に書き込む。
func _smoothed(c: Vector2i) -> int:
	var sum := 0
	var count := 0
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := c + Vector2i(x, y)
			if editor.map.in_bounds(n):
				sum += editor.map.h_at(n)
				count += 1
	return roundi(lerpf(editor.map.h_at(c), float(sum) / count, 0.5))


# 地面の高さを両方の数値設定に採り、選択中のやり方は保つ。
func sample_cell(c: Vector2i) -> void:
	_flat_h = editor.layer_stack.sampled_height(editor,c)
	end_h = _flat_h
	editor._select_tool(editor.tool_i)


func pick(c: Vector2i) -> void:
	if mode == MODE_RAMP or mode == MODE_TERRACE:
		end_h = editor.map.h_at(c)
		editor._select_tool(editor.tool_i)
		return
	_flat_h = editor.map.h_at(c)
	mode = 2
	editor._select_tool(editor.tool_i)
