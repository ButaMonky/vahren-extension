# 高さを変える道具（上げる・下げる・平らに・なめらかに）
extends "res://scripts/editor/editor_tool.gd"

var mode := 0          # 0 上げる 1 下げる 2 平らに 3 なめらかに
var amount := 2
var _flat_h := 0
var _flat_label: Label


func _init() -> void:
	title = "高さ"
	hint = "[左ドラッグ] 高さを変える（押している間くり返す）　[右クリック] その場所の高さを「平らに」の高さにする"
	key = KEY_H


func build_options(box: VBoxContainer) -> void:
	box.add_child(editor.make_label("やり方"))
	var group := ButtonGroup.new()
	var names := ["上げる", "下げる", "平らにする", "なめらかにする"]
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == mode
		b.custom_minimum_size = Vector2(0, 32)
		b.pressed.connect(func() -> void: mode = i)
		box.add_child(b)
	box.add_child(editor.make_label("1回に変える量"))
	var sp := SpinBox.new()
	sp.min_value = 1
	sp.max_value = 20
	sp.value = amount
	sp.value_changed.connect(func(v: float) -> void: amount = int(v))
	box.add_child(sp)
	_flat_label = editor.make_label("")
	box.add_child(_flat_label)
	_update_label()
	box.add_child(editor.make_note("高さ1 = 画面で2ピクセル。となりとの差が %d までなら斜面、それより大きいと崖になります" % int(editor.data["rules"]["max_step"])))


func _update_label() -> void:
	if _flat_label != null:
		_flat_label.text = "平らにする高さ：%d" % _flat_h


func repeat_interval() -> float:
	return 0.09 if mode <= 1 else 0.0


func begin_stroke(start: Vector2i) -> void:
	if mode == 2 and not Input.is_key_pressed(KEY_SHIFT):
		pass


func apply(cells: Array[Vector2i]) -> void:
	var m = editor.map
	match mode:
		0, 1:
			var d := amount if mode == 0 else -amount
			for c in cells:
				editor.set_cell(c, "", clampi(m.h_at(c) + d, 0, 255), -1)
		2:
			for c in cells:
				editor.set_cell(c, "", _flat_h, -1)
		3:
			# まわり8マスとの平均に少し近づける
			var next := {}
			for c in cells:
				var sum := 0
				var cnt := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var n: Vector2i = c + Vector2i(dx, dy)
						if m.in_bounds(n):
							sum += m.h_at(n)
							cnt += 1
				next[c] = int(round(lerpf(float(m.h_at(c)), float(sum) / cnt, 0.5)))
			for c in next:
				editor.set_cell(c, "", next[c], -1)


func pick(c: Vector2i) -> void:
	_flat_h = editor.map.h_at(c)
	_update_label()
