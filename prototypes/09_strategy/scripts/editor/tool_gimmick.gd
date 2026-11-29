# マップギミックの台本を作る道具。選ぶと画面の下にタイムラインが出る。
#   右の設定欄：台本の選択・トラックを足す・選んだトラックの設定
#   下：タイムライン（timeline_view.gd）と再生ボタン
#   地図：選んだトラックの範囲・道筋・変わるマスを描く。「地図で引く」ボタンのあとは、左ドラッグで四角を引く
# 再生すると、地図の上で台本を実際に動かす（計算に効く部分も、見た目の部分も）。止めると地図はもとに戻る。
extends "res://scripts/editor/editor_tool.gd"

const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const TimelineView := preload("res://scripts/editor/timeline_view.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const GimmickView := preload("res://scripts/gimmick_view.gd")
const RATE := 30

var doc_i := 0                  # 編集中の台本（editor.gimmick_docs の番号）
var selected := -1              # 選んでいるトラック
var time := 0.0                 # 再生位置（秒）
var playing := false
var loop_span := false
var speed := 1.0
var picking := ""               # 地図で引いている項目（"area" など）。"path" は道筋をクリックで足す
var _pick_start := Vector2i(-1, -1)
var _pick_end := Vector2i(-1, -1)
var _path_i := -1

var _panel: Control             # 下の欄
var _timeline: TimelineView
var _time_label: Label
var _play_button: Button
var _props: VBoxContainer
var _box: VBoxContainer

# 再生（試しに動かす）
var _preview := false
var _snap_terrain: Array = []
var _snap_heights := PackedInt32Array()
var _snap_edge := PackedByteArray()
var _psim                       # 台本を動かすための計算（ユニットなし）
var _ptick := 0
var _pchanged := {}             # 再生で変わったマス（止めたときに描き直す）
var _gv                         # GimmickView（見た目）

# 地形の変化を描いて記録する
var _record_track := -1
var _record_terrain: Array = []
var _record_heights := PackedInt32Array()
var _record_undo := 0


func _init() -> void:
	title = "マップギミック"
	hint = "[下のタイムライン] 棒・◆をドラッグで時間を動かす　目盛りをドラッグで再生位置　[Space] 再生・一時停止"
	key = KEY_M


func uses_brush() -> bool:
	return false


# ---------- 台本 ----------
func doc() -> Dictionary:
	var docs: Array = editor.gimmick_docs
	if docs.is_empty():
		return {}
	doc_i = clampi(doc_i, 0, docs.size() - 1)
	return docs[doc_i]["data"]


func tracks() -> Array:
	var d := doc()
	return d.get("tracks", []) if not d.is_empty() else []


func select(i: int) -> void:
	if selected != i:
		picking = ""
	selected = i
	_build_props()
	_redraw()


func edit_begin() -> void:
	editor.begin_meta_edit()


func edit_end() -> void:
	editor.end_meta_edit()
	_build_props()


# 台本が変わった（再生中なら、その時間の様子を作り直す）
func changed() -> void:
	if _preview:
		if doc().is_empty():
			stop()
		else:
			_restart_at(time)
	_redraw()


func _redraw() -> void:
	if is_instance_valid(_timeline):
		_timeline.queue_redraw()


# ---------- 道具を選んだ・やめた ----------
func activate() -> void:
	if _panel == null:
		_make_panel()
	editor.set_bottom_panel(_panel)
	_panel.owner = editor
	_timeline.owner = editor


func deactivate() -> void:
	stop()
	picking = ""
	editor.set_bottom_panel(null)


func _make_panel() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	_play_button = editor._button("▶ 再生", toggle_play)
	_play_button.custom_minimum_size = Vector2(96, 30)
	bar.add_child(_play_button)
	bar.add_child(editor._button("■ 止める（地図を戻す）", stop))
	bar.add_child(editor._button("⏮ 最初へ", func() -> void: seek(0.0)))
	var sp := OptionButton.new()
	for s in [0.25, 0.5, 1.0, 2.0]:
		sp.add_item("×%s" % str(s))
	sp.selected = 2
	sp.item_selected.connect(func(i: int) -> void: speed = [0.25, 0.5, 1.0, 2.0][i])
	bar.add_child(sp)
	_time_label = Label.new()
	_time_label.custom_minimum_size = Vector2(120, 0)
	bar.add_child(_time_label)
	bar.add_child(editor._button("◀ 1コマ", _step_frame.bind(-1)))
	bar.add_child(editor._button("1コマ ▶", _step_frame.bind(1)))
	var loop := CheckBox.new()
	loop.text = "選択区間をループ"
	loop.toggled.connect(func(on: bool): loop_span = on)
	bar.add_child(loop)
	var note := Label.new()
	note.text = "Ctrl＋ホイールで時間軸を拡大"
	note.clip_text = true
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	bar.add_child(note)
	v.add_child(bar)
	_timeline = TimelineView.new()
	_timeline.name = "TimelineView"
	_timeline.tool = self
	_timeline.font = editor._font
	_timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_timeline.custom_minimum_size = Vector2(0, 200)
	v.add_child(_timeline)
	_panel = v


# ---------- 右の設定欄 ----------
func build_options(box: VBoxContainer) -> void:
	_box = box
	box.add_child(editor.make_note("地図に入れる仕掛け（雨・氾濫・土砂崩れなど）の台本です。地図と一緒に保存され、この地図を使う戦闘ではいつも同じように動きます"))
	box.add_child(editor.make_label("台本"))
	var row := HBoxContainer.new()
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for d in editor.gimmick_docs:
		ob.add_item(String(d["data"].get("name", d["path"])))
	if editor.gimmick_docs.is_empty():
		ob.add_item("（台本がありません）")
		ob.disabled = true
	else:
		ob.selected = clampi(doc_i, 0, editor.gimmick_docs.size() - 1)
	ob.item_selected.connect(func(i: int) -> void:
		stop()
		doc_i = i
		selected = -1
		editor._select_tool(editor.tool_i))
	row.add_child(ob)
	row.add_child(editor._button("新しく", func() -> void:
		stop()
		editor.new_gimmick_doc()
		doc_i = editor.gimmick_docs.size() - 1
		selected = -1
		editor._select_tool(editor.tool_i)))
	box.add_child(row)
	if editor.gimmick_docs.is_empty():
		return
	var name_edit := LineEdit.new()
	name_edit.text = String(doc().get("name", ""))
	name_edit.placeholder_text = "台本の名前"
	name_edit.text_submitted.connect(func(t: String) -> void:
		edit_begin()
		doc()["name"] = t
		edit_end())
	box.add_child(name_edit)
	var start_row := HBoxContainer.new()
	start_row.add_child(editor.make_label("始まり：戦闘開始の"))
	var st := preload("number_slider.gd").new()
	st.min_value = 0
	st.max_value = 9999
	st.step = 0.5
	st.value = float(doc().get("start", {}).get("t", 0))
	st.suffix = "秒後"
	st.custom_minimum_size = Vector2(120, 0)
	st.value_changed.connect(func(v: float) -> void:
		edit_begin()
		doc()["start"] = {"type": "time", "t": v}
		editor.end_meta_edit())
	start_row.add_child(st)
	box.add_child(start_row)
	var add := MenuButton.new()
	add.text = "＋ トラックを足す（再生位置に）"
	add.flat = false
	for i in Schema.TYPES.size():
		add.get_popup().add_item(Schema.TYPES[i][1] + "　—　" + Schema.TYPES[i][3], i)
	add.get_popup().id_pressed.connect(func(id: int) -> void:
		edit_begin()
		tracks().append(Schema.make(Schema.TYPES[id][0], snappedf(time, 0.1), editor.map))
		selected = tracks().size() - 1
		editor.end_meta_edit()
		changed()
		_build_props())
	box.add_child(add)
	box.add_child(HSeparator.new())
	_props = VBoxContainer.new()
	_props.add_theme_constant_override("separation", 4)
	box.add_child(_props)
	_build_props()


func _build_props() -> void:
	if _props == null or not is_instance_valid(_props):
		return
	for ch in _props.get_children():
		ch.queue_free()
	var trs := tracks()
	if selected < 0 or selected >= trs.size():
		_props.add_child(editor.make_note("タイムラインの行をクリックすると、そのトラックの設定がここに出ます"))
		return
	var tr: Dictionary = trs[selected]
	var head := HBoxContainer.new()
	var lab: Label = editor.make_label("%s の設定" % Schema.type_name(String(tr["type"])))
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(lab)
	head.add_child(editor._button("写す", func() -> void:
		edit_begin()
		trs.insert(selected + 1, tr.duplicate(true))
		selected += 1
		editor.end_meta_edit()
		changed()
		_build_props()))
	head.add_child(editor._button("消す", func() -> void:
		edit_begin()
		trs.remove_at(selected)
		selected = -1
		editor.end_meta_edit()
		changed()
		_build_props()))
	_props.add_child(head)
	_props.add_child(editor.make_note(Schema.info(String(tr["type"]))[3]))
	for f in Schema.fields(String(tr["type"])):
		_add_field(tr, f)


func _set_field(tr: Dictionary, k: String, v) -> void:
	edit_begin()
	tr[k] = v
	editor.end_meta_edit()
	changed()


func _spin(v: float, lo: float, hi: float, st: float, cb: Callable) -> SpinBox:
	var s := preload("number_slider.gd").new()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = v
	s.custom_minimum_size = Vector2(70, 0)
	s.value_changed.connect(cb)
	return s


func _add_field(tr: Dictionary, f: Dictionary) -> void:
	var k: String = f["key"]
	var kind: String = f["kind"]
	_props.add_child(editor.make_label(String(f["label"])))
	match kind:
		"number":
			_props.add_child(_spin(float(tr.get(k, 0)), f["min"], f["max"], f["step"], func(v: float) -> void: _set_field(tr, k, v)))
		"bool":
			var cb := CheckBox.new()
			cb.text = "はい"
			cb.button_pressed = bool(tr.get(k, false))
			cb.toggled.connect(func(on: bool) -> void: _set_field(tr, k, on))
			_props.add_child(cb)
		"choice":
			var ob := OptionButton.new()
			var cs := Schema.choices(String(f["choices"]), editor)
			for i in cs.size():
				ob.add_item(String(cs[i][1]))
				if cs[i][0] == String(tr.get(k, "")):
					ob.selected = i
			ob.item_selected.connect(func(i: int) -> void: _set_field(tr, k, cs[i][0]))
			_props.add_child(ob)
		"vec2":
			var row := HBoxContainer.new()
			var v: Array = tr.get(k, [0, 0])
			row.add_child(editor.make_label("横"))
			row.add_child(_spin(float(v[0]), -20, 20, 0.1, func(x: float) -> void: _set_field(tr, k, [x, float(tr.get(k, [0, 0])[1])])))
			row.add_child(editor.make_label("縦"))
			row.add_child(_spin(float(v[1]), -20, 20, 0.1, func(y: float) -> void: _set_field(tr, k, [float(tr.get(k, [0, 0])[0]), y])))
			_props.add_child(row)
		"rect":
			var r: Array = tr.get(k, [[0, 0], [0, 0]])
			var row := HBoxContainer.new()
			var l: Label = editor.make_label("(%d, %d) 〜 (%d, %d)" % [r[0][0], r[0][1], r[1][0], r[1][1]])
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var b: Button = editor._button("地図で引く", func() -> void:
				stop()
				picking = k)
			row.add_child(b)
			_props.add_child(row)
		"keys":
			_add_keys(tr, k, f)
		"times":
			for i in tr[k].size():
				var row := HBoxContainer.new()
				var idx: int = i
				row.add_child(_spin(float(tr[k][i]), 0, 9999, 0.1, func(v: float) -> void:
					edit_begin()
					tr[k][idx] = v
					editor.end_meta_edit()
					changed()))
				row.add_child(editor._button("×", func() -> void:
					edit_begin()
					tr[k].remove_at(idx)
					edit_end()
					changed()))
				_props.add_child(row)
			_props.add_child(editor._button("＋ 再生位置に足す", func() -> void:
				edit_begin()
				tr[k].append(snappedf(time, 0.1))
				tr[k].sort()
				edit_end()
				changed()))
		"cells":
			var n: int = tr.get(k, []).size()
			_props.add_child(editor.make_note("%d マスが変わります。「変化後の形を描く」を押すと、地形や高さの道具で変化後の形を描けます。描き終わったら上の「決定」を押します（地図はもとに戻り、描いた差分が変化になります）。上の方のマスから先に崩れます" % n))
			var row := HBoxContainer.new()
			row.add_child(editor._button("変化後の形を描く", func() -> void: start_record(selected)))
			row.add_child(editor._button("全部消す", func() -> void: _set_field(tr, k, [])))
			_props.add_child(row)
		"paths":
			_props.add_child(editor._button("コマと道筋を編集…", _open_animation.bind(tr)))
			_props.add_child(editor.make_note("道筋 %d 本。「道筋を足す」を押してから地図をクリックすると、点が足されます（1点ごとに 0.7 秒進む）。最初の点は再生位置の時刻です" % tr.get(k, []).size()))
			var row := HBoxContainer.new()
			row.add_child(editor._button("道筋を足す", func() -> void:
				stop()
				edit_begin()
				tr[k].append([])
				editor.end_meta_edit()
				_path_i = tr[k].size() - 1
				picking = "path"))
			row.add_child(editor._button("全部消す", func() -> void: _set_field(tr, k, [])))
			_props.add_child(row)


# コマの順序・再生方式・道筋を一度の操作で変更する。
func _open_animation(tr: Dictionary) -> void:
	var dialog := preload("animation_dialog.gd").new()
	editor._ui.add_child(dialog)
	dialog.open_track(tr, editor.map)
	dialog.applied.connect(func(values: Dictionary):
		edit_begin()
		tr.merge(values, true)
		picking = ""
		edit_end()
		changed())


func _add_keys(tr: Dictionary, k: String, f: Dictionary) -> void:
	var is_color := bool(f.get("color", false))
	for i in tr[k].size():
		var idx: int = i
		var key: Array = tr[k][i]
		var row := HBoxContainer.new()
		row.add_child(_spin(float(key[0]), 0, 9999, 0.1, func(v: float) -> void:
			edit_begin()
			key[0] = v
			tr[k].sort_custom(func(a, b): return float(a[0]) < float(b[0]))
			editor.end_meta_edit()
			changed()))
		if is_color:
			var cp := ColorPickerButton.new()
			cp.color = Color(String(key[1]))
			cp.custom_minimum_size = Vector2(44, 0)
			cp.color_changed.connect(func(c: Color) -> void:
				edit_begin()
				key[1] = "#" + c.to_html(false)
				editor.end_meta_edit()
				changed())
			row.add_child(cp)
		else:
			row.add_child(_spin(float(key[1]), f["min"], f["max"], f["step"], func(v: float) -> void:
				edit_begin()
				key[1] = v
				editor.end_meta_edit()
				changed()))
		var ob := OptionButton.new()
		for j in Schema.EASES.size():
			ob.add_item(Schema.EASE_NAMES[j])
		ob.selected = maxi(0, Schema.EASES.find(String(key[2]) if key.size() > 2 else "linear"))
		ob.tooltip_text = "この点から次の点までの変わり方"
		ob.item_selected.connect(func(j: int) -> void:
			edit_begin()
			if key.size() > 2:
				key[2] = Schema.EASES[j]
			else:
				key.append(Schema.EASES[j])
			editor.end_meta_edit()
			changed())
		row.add_child(ob)
		row.add_child(editor._button("×", func() -> void:
			edit_begin()
			tr[k].remove_at(idx)
			edit_end()
			changed()))
		_props.add_child(row)
	_props.add_child(editor._button("＋ 再生位置にキーを足す", func() -> void:
		edit_begin()
		var t := snappedf(time, 0.1)
		var v = "#ffffff" if is_color else (float(tr[k][0][1]) if tr[k].size() > 0 else 0.0)
		if not is_color and tr[k].size() > 0:
			v = Keyframes_sample(tr[k], t)
		tr[k].append([t, v, "linear"])
		tr[k].sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		edit_end()
		changed()))


func Keyframes_sample(keys: Array, t: float) -> float:
	return float(preload("res://scripts/keyframes.gd").sample(keys, t))


# ---------- 地図の上の操作（範囲を引く・道筋を足す） ----------
func begin_stroke(start: Vector2i) -> void:
	if picking == "path":
		var trs := tracks()
		if selected < 0 or selected >= trs.size():
			return
		var paths: Array = trs[selected]["paths"]
		if _path_i < 0 or _path_i >= paths.size():
			return
		var path: Array = paths[_path_i]
		var t := snappedf(time, 0.1) if path.is_empty() else float(path[path.size() - 1][0]) + 0.7
		edit_begin()
		path.append([snappedf(t, 0.1), start.x + 0.5, start.y + 0.5])
		editor.end_meta_edit()
		changed()
		return
	if picking != "":
		_pick_start = start
		_pick_end = start


func apply(cells: Array[Vector2i]) -> void:
	if picking != "" and picking != "path" and not cells.is_empty():
		_pick_end = cells[0]


func end_stroke() -> void:
	if picking == "" or picking == "path" or _pick_start.x < 0:
		return
	var trs := tracks()
	if selected >= 0 and selected < trs.size():
		var a := Vector2i(mini(_pick_start.x, _pick_end.x), mini(_pick_start.y, _pick_end.y))
		var b := Vector2i(maxi(_pick_start.x, _pick_end.x), maxi(_pick_start.y, _pick_end.y))
		_set_field(trs[selected], picking, [[a.x, a.y], [b.x, b.y]])
	picking = ""
	_pick_start = Vector2i(-1, -1)
	_build_props()


func pick(_c: Vector2i) -> void:
	# 右クリック：範囲を引く・道筋を足すのをやめる
	picking = ""
	_build_props()


func draw_preview(node: Node2D) -> void:
	var trs := tracks()
	for i in trs.size():
		var tr: Dictionary = trs[i]
		var sel := i == selected
		var col := Schema.color(String(tr["type"]))
		var a := 0.9 if sel else 0.3
		for k in ["area", "rect"]:
			if tr.has(k) and tr[k] is Array and tr[k].size() == 2 and tr[k][0] is Array:
				var r: Array = tr[k]
				var rr := Rect2i(int(r[0][0]), int(r[0][1]), int(r[1][0]) - int(r[0][0]) + 1, int(r[1][1]) - int(r[0][1]) + 1)
				editor.draw_ground_rect(node, rr, Color(col, a), Color(col, 0.10 if sel else 0.0))
		if tr["type"] == "sprite":
			for path in tr["paths"]:
				var pts := PackedVector2Array()
				for p in path:
					pts.append(editor._g(float(p[1]), float(p[2])))
				if pts.size() >= 2:
					node.draw_polyline(pts, Color(col, a), 2.0)
				for p in pts:
					node.draw_circle(p, 3.0, Color(col, a))
		if tr["type"] == "terrain" and sel:
			for c in tr["cells"]:
				var p: Vector2 = editor._g(float(c[0]) + 0.5, float(c[1]) + 0.5)
				node.draw_circle(p, 2.0, Color(0.4, 0.7, 1.0, 0.9) if int(c[2]) > 0 else Color(1.0, 0.5, 0.3, 0.9))
	if picking != "" and picking != "path" and _pick_start.x >= 0 and editor._painting:
		var a := Vector2i(mini(_pick_start.x, _pick_end.x), mini(_pick_start.y, _pick_end.y))
		var b := Vector2i(maxi(_pick_start.x, _pick_end.x), maxi(_pick_start.y, _pick_end.y))
		editor.draw_ground_rect(node, Rect2i(a, b - a + Vector2i.ONE), Color(1, 1, 0.6, 0.95), Color(1, 1, 0.6, 0.15))


func status_text() -> String:
	if picking == "path":
		return "道筋を足しています：地図をクリックで点を足す（右クリックでやめる）"
	if picking != "":
		return "範囲を引いています：地図を左ドラッグ（右クリックでやめる）"
	return ""


# ---------- 再生 ----------
func process(delta: float) -> void:
	if playing:
		var next := time + delta * speed
		if loop_span and selected >= 0 and selected < tracks().size():
			var bounds := Schema.span(tracks()[selected])
			if bounds.x >= 0 and bounds.y > bounds.x:
				if next < bounds.x: next = bounds.x
				elif next >= bounds.y: next = bounds.x + fmod(next - bounds.x, bounds.y - bounds.x)
		seek(next)
	elif _preview and _gv != null:
		_gv.update(time, delta)
	if _time_label != null:
		_time_label.text = "台本 %.2f 秒%s" % [time, "（再生中）" if playing else ("（止めている）" if _preview else "")]


# 再生を止め、選択した絵の速度で正確に1コマ進める・戻す。
func _step_frame(direction: int) -> void:
	if playing: toggle_play()
	var fps := float(RATE)
	if selected >= 0 and selected < tracks().size() and tracks()[selected].type == "sprite":
		fps = maxf(1, float(tracks()[selected].get("fps", 12)))
	seek(time + direction / fps)


func toggle_play() -> void:
	if not playing and doc().is_empty():
		return
	playing = not playing
	if _play_button != null:
		_play_button.text = "⏸ 一時停止" if playing else "▶ 再生"


func seek(t: float) -> void:
	if doc().is_empty():
		return
	var prev := time
	time = maxf(0.0, t)
	if not _preview:
		_start_preview()
	var target := int(round(time * RATE))
	if target < _ptick:
		_restart_at(time)
		return
	while _ptick < target:
		_ptick += 1
		_psim.gimmicks.step(_ptick)
	_flush_changes()
	if _gv != null:
		_gv.update(time, maxf(0.0, time - prev))
	_redraw()


func _start_preview() -> void:
	if editor.gimmick_docs.is_empty():
		return
	_snap_terrain = editor.map.terrain.duplicate()
	_snap_heights = editor.map.heights.duplicate()
	_snap_edge = editor.map.edge.duplicate()
	_pchanged.clear()
	_preview = true
	_make_runner()


func _make_runner() -> void:
	_psim = BattleSim.new()
	var local_doc := doc().duplicate()
	local_doc.start = {"type": "time", "t": 0}
	_psim.setup(editor.map, {"squads": []}, editor.data["units"], editor.data["rules"], 1, [local_doc], {}, {}, false)
	_ptick = 0
	if _gv != null:
		_gv.queue_free()
	_gv = GimmickView.new()
	editor.add_child(_gv)
	_gv.setup(editor.view, editor.camera, _psim.gimmicks)


func _flush_changes() -> void:
	var ch: Array = _psim.gimmicks.changed
	if ch.is_empty():
		return
	for c in ch:
		_pchanged[c] = true
	editor.view.terrain_changed(ch)
	_psim.gimmicks.changed.clear()


# 地図をもとに戻してから、時間 t の様子まで進め直す
func _restart_at(t: float) -> void:
	_restore_map()
	_make_runner()
	time = t
	var target := int(round(time * RATE))
	while _ptick < target:
		_ptick += 1
		_psim.gimmicks.step(_ptick)
	_flush_changes()
	if _gv != null:
		_gv.update(time, 0.0)


func _restore_map() -> void:
	if _snap_terrain.is_empty():
		return
	editor.map.terrain = _snap_terrain.duplicate()
	editor.map.heights = _snap_heights.duplicate()
	editor.map.edge = _snap_edge.duplicate()
	if not _pchanged.is_empty():
		editor.view.terrain_changed(_pchanged.keys())
		_pchanged.clear()


func stop() -> void:
	if playing:
		toggle_play()
	if not _preview:
		return
	_restore_map()
	_preview = false
	_psim = null
	_snap_terrain = []
	if _gv != null:
		_gv.queue_free()
		_gv = null
	editor.camera.offset = Vector2.ZERO
	_redraw()


# ---------- 地形の変化を描いて記録する ----------
func start_record(i: int) -> void:
	stop()
	_record_track = i
	_record_terrain = editor.map.terrain.duplicate()
	_record_heights = editor.map.heights.duplicate()
	_record_undo = editor.history.undo_count()
	editor.begin_recording(self)
	editor._select_tool(1)   # 高さの道具に切り替える（地形の道具も使える）


func finish_record(ok: bool) -> void:
	var m = editor.map
	var cells: Array = []
	if ok:
		# いちばん高い所（崩れ始め）から近い順に遅らせる
		var changed_idx: Array[int] = []
		for i in m.terrain.size():
			if m.heights[i] != _record_heights[i] or m.terrain[i] != _record_terrain[i]:
				changed_idx.append(i)
		var top := -1
		for i in changed_idx:
			if top < 0 or _record_heights[i] > _record_heights[top]:
				top = i
		for i in changed_idx:
			var x: int = i % m.width
			var y: int = i / m.width
			var dist := Vector2(x, y).distance_to(Vector2(top % m.width, top / m.width)) if top >= 0 else 0.0
			cells.append([x, y, m.heights[i] - _record_heights[i], m.terrain[i] if m.terrain[i] != _record_terrain[i] else "", snappedf(dist * 0.1, 0.01)])
	# 地図をもとに戻す（描いている間の「元に戻す」の記録も消す）
	var touched: Array = []
	for i in m.terrain.size():
		if m.heights[i] != _record_heights[i] or m.terrain[i] != _record_terrain[i]:
			touched.append(Vector2i(i % m.width, i / m.width))
	m.terrain = _record_terrain
	m.heights = _record_heights
	editor.history.truncate(_record_undo)
	if not touched.is_empty():
		editor.view.terrain_changed(touched)
	editor.end_recording()
	var trs := tracks()
	editor._select_tool(editor.tools.find(self))
	if ok and _record_track >= 0 and _record_track < trs.size():
		selected = _record_track
		_set_field(trs[_record_track], "cells", cells)
		_build_props()
	_record_track = -1
