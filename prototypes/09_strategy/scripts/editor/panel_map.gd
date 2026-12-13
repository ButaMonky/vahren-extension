# エディターの「データ」の窓の「この地図」タブ（TASK-013）。
#   地図の名前・世界・既定の天気・戦闘の曲の合図を決め、大きさを変え、地図を検査する。
#   設定の変更は editor.push_custom で記録するので、元に戻す・やり直しができる。
#   検査（scripts/map_check.gd）は、保存したときにも自動で行い、注意があれば知らせる。
#   遠景（#1793）：透過PNGを1枚選ぶと、斜め表示の地形の奥に画面固定で出す。保存すると地図の隣にコピーする。
extends "res://scripts/editor/editor_panel.gd"

const MapCheck := preload("res://scripts/map_check.gd")
const Library := preload("res://scripts/library.gd")
const Backdrop := preload("res://scripts/map_backdrop.gd")
const BACKDROP_PREVIEW := Vector2(240, 120)
const SETTINGS := ["name", "world", "weather", "bgm"]
const CUE_RULE := "^[a-z][a-z0-9_]*$"

var results: Array = []          # 最後に検査した結果
var _box: VBoxContainer


func _init() -> void:
	title = "この地図"


# 天気の一覧 {id: 名前}（data/strategy/rules.json の weathers）
func weathers() -> Dictionary:
	var out := {}
	var rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/strategy/rules.json"))
	if rules is Dictionary:
		for id in rules.get("weathers", {}):
			out[String(id)] = String(rules["weathers"][id].get("name", id))
	return out


func get_setting(key: String) -> String:
	return String(editor.map.get(key))


# 設定を変える。だめなときは理由の文字列を返し、何も変えない
func set_setting(key: String, value) -> String:
	if not SETTINGS.has(key):
		return "変えられない項目です：%s" % key
	var v := String(value).strip_edges()
	match key:
		"name":
			if v == "":
				return "名前が空です"
		"world":
			if v != "" and not preload("../terrain_world.gd").worlds(editor.terrain_library_root).has(v):
				return "素材ライブラリに「%s」という世界はありません" % v
			var available:=preload("../terrain_world.gd").resolve(editor.common_terrain_defs,v,editor.terrain_library_root)
			for id in editor.map.terrain:
				if not available.has(id):
					var title: String = editor.map.terrain_defs.get(id, {}).get("name", id)
					return "この地図で使っている地形「%s」が選んだ世界にありません" % title
		"weather":
			if v != "" and not weathers().has(v):
				return "「%s」という天気はありません" % v
		"bgm":
			if v != "" and RegEx.create_from_string(CUE_RULE).search(v) == null:
				return "曲の合図の名前は英小文字で始め、英小文字・数字・_ だけにしてください"
	var before := get_setting(key)
	if before == v:
		return ""
	_apply(key, v)
	editor.push_custom("地図の設定（%s）" % key, _apply.bind(key, before), _apply.bind(key, v))
	return ""


func _apply(key: String, v: String) -> void:
	editor.map.set(key, v)
	if key=="world": editor.refresh_world_terrains()
	editor.dirty = true
	editor._update_title()
	_refresh()


func _set_threshold(value: int) -> void:
	editor.map.visual_threshold=value
	editor.view.renderer.setup(editor.map,editor.tileset,value)
	editor._queue_height_rect(Rect2i(0,0,editor.map.width,editor.map.height))
	editor.display.clear()
	editor.top_view.queue_redraw()
	editor._overlay.queue_redraw()

# 絵の種は戦闘や木の火に使う種と別に保存する。
func _apply_visual_seed(value: int) -> void:
	editor.map.visual_seed = value
	editor.refresh_tile_variants()
	if is_instance_valid(_box):
		var input := _box.find_child("VisualSeed", true, false) as SpinBox
		if input: input.set_value_no_signal(value)


# 遠景にするPNGを選ぶ。だめなときは理由の文字列を返し、何も変えない。
func set_backdrop_file(path: String) -> String:
	var chosen := Backdrop.choose(path)
	if chosen.has("problem"):
		return chosen.problem
	_change_backdrop(chosen.image, chosen.source, "地図の遠景を選ぶ")
	return ""


# 遠景を外す（元に戻すで戻せる）。
func clear_backdrop() -> void:
	_change_backdrop("", "", "地図の遠景を外す")


func _change_backdrop(image: String, source: String, label: String) -> void:
	var m = editor.map
	if m.backdrop_image == image and m.backdrop_source == source:
		return
	var before := [m.backdrop_image, m.backdrop_source]
	_apply_backdrop(image, source)
	editor.push_custom(label, _apply_backdrop.bind(before[0], before[1]), _apply_backdrop.bind(image, source))


func _apply_backdrop(image: String, source: String) -> void:
	editor.map.backdrop_image = image
	editor.map.backdrop_source = source if not image.is_empty() else ""
	editor.dirty = true
	editor._update_title()
	editor.sync_backdrop()
	_refresh()


# 遠景の状態の案内（なし・ファイル名・欠落）。
func backdrop_status() -> String:
	var m = editor.map
	if m == null or m.backdrop_image.is_empty():
		return "なし"
	if Backdrop.read_image(m.backdrop_source) == null:
		return "画像が見つかりません（遠景なしで表示します）：" + m.backdrop_image.trim_prefix("./")
	return m.backdrop_source.get_file()


func _ask_backdrop() -> void:
	var file := FileDialog.new()
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file.filters = PackedStringArray(["*.png ; PNG画像"])
	file.title = "遠景の画像を選ぶ"
	file.file_selected.connect(func(path: String) -> void: _show(set_backdrop_file(path)))
	editor.add_child(file)
	file.visibility_changed.connect(func(): if not file.visible: file.queue_free())
	file.popup_centered_ratio(0.7)


func _backdrop_row(grid: GridContainer) -> void:
	grid.add_child(editor.make_label("遠景（PNG 1枚）"))
	var column := VBoxContainer.new()
	column.name = "Backdrop"
	var row := HBoxContainer.new()
	var status: Label = editor.make_label(backdrop_status())
	status.name = "BackdropStatus"
	row.add_child(editor._button("画像を選ぶ…", _ask_backdrop))
	var clear: Button = editor._button("解除", clear_backdrop)
	clear.name = "BackdropClear"
	clear.disabled = editor.map.backdrop_image.is_empty()
	row.add_child(clear)
	row.add_child(status)
	column.add_child(row)
	var image: Image = null
	if not editor.map.backdrop_image.is_empty():
		image = Backdrop.read_image(editor.map.backdrop_source)
	if image != null:
		var preview := TextureRect.new()
		preview.name = "BackdropPreview"
		preview.texture = ImageTexture.create_from_image(image)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.custom_minimum_size = BACKDROP_PREVIEW
		column.add_child(preview)
	grid.add_child(column)


func run_check() -> Array:
	results = MapCheck.run(editor.map)
	_refresh()
	return results


# 結果の場所へ画面を動かす
func focus(r: Dictionary) -> void:
	var cells: Array = r.get("cells", [])
	if cells.is_empty():
		return
	var c: Vector2i = cells[0]
	var split = editor.split_view
	var focus_both: bool = split.enabled and not split.linked
	# 非連動の二画面も今回の位置だけそろえ、移動後は独立した操作に戻す。
	if focus_both:
		split.set_linked(true)
	editor.look_at_cell(Vector2(c) + Vector2(0.5, 0.5))
	if focus_both:
		split.set_linked(false)
	# 物の結果は、物の道具で当てはまる物を選んだ状態にする（そのまま直せる）
	var objs: Array = r.get("objects", [])
	if not objs.is_empty():
		editor.set_mode("object")
		var tool = editor.tools[editor.tool_i]
		if tool.has_method("_choose_mode"):
			tool._choose_mode(tool.Mode.SELECT)
			tool.object_selection.filter = 0
			tool._after_op("", objs)


# 移動先をデータ窓で隠さない。次に窓を開いても検査結果は残る。
func _show_result_on_map(r: Dictionary) -> void:
	focus(r)
	editor.data_window.hide()


# ---------- 画面 ----------
func build(box: VBoxContainer) -> void:
	_box = box
	box.visibility_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if _box == null or not is_instance_valid(_box):
		return
	for ch in _box.get_children():
		ch.queue_free()
	var m = editor.map
	var grid := GridContainer.new()
	grid.columns = 2
	_box.add_child(grid)
	grid.add_child(editor.make_label("坂か段差かのしきい値（見た目）"))
	var threshold:=preload("number_slider.gd").new()
	threshold.max_value=255
	threshold.value=m.visual_threshold
	grid.add_child(threshold)
	threshold.value_changed.connect(func(v):
		var old:int=m.visual_threshold
		_set_threshold(int(v))
		editor.push_custom("坂か段差かのしきい値",_set_threshold.bind(old),_set_threshold.bind(int(v))))
	grid.add_child(editor.make_label("基準の高さ（海面）"))
	var sea := preload("number_slider.gd").new()
	sea.max_value = 255
	sea.value = m.sea
	grid.add_child(sea)
	sea.value_changed.connect(func(v):
		var old: int=m.sea
		var apply:=func(level): m.sea=level; editor.layer_stack.compose(editor,Rect2i(0,0,m.width,m.height))
		apply.call(int(v))
		editor.push_custom("基準の高さ",apply.bind(old),apply.bind(int(v))))
	grid.add_child(editor.make_label("絵のばらつきの種"))
	var seed_field := SpinBox.new()
	seed_field.name = "VisualSeed"
	seed_field.min_value = -2147483648
	seed_field.max_value = 2147483647
	seed_field.value = m.visual_seed
	grid.add_child(seed_field)
	seed_field.value_changed.connect(func(next: float):
		var before: int = editor.map.visual_seed
		if before != int(next):
			_apply_visual_seed(int(next))
			editor.push_custom("絵のばらつきの種",_apply_visual_seed.bind(before),_apply_visual_seed.bind(int(next))))
	grid.add_child(editor.make_label("名前"))
	var ne := LineEdit.new()
	ne.text = m.name
	ne.custom_minimum_size = Vector2(320, 0)
	ne.text_submitted.connect(func(v: String) -> void: _show(set_setting("name", v)))
	grid.add_child(ne)
	grid.add_child(editor.make_label("世界（素材）"))
	var wb := OptionButton.new()
	wb.add_item("（決めない）")
	var ws := preload("../terrain_world.gd").worlds(editor.terrain_library_root)
	for w in ws:
		wb.add_item(w)
		if w == m.world:
			wb.selected = wb.item_count - 1
	wb.item_selected.connect(func(k: int) -> void: _show(set_setting("world", "" if k == 0 else ws[k - 1])))
	grid.add_child(wb)
	grid.add_child(editor.make_label("既定の天気"))
	var hb := OptionButton.new()
	hb.add_item("（なし）")
	var wt := weathers()
	var wids: Array = wt.keys()
	for id in wids:
		hb.add_item("%s（%s）" % [wt[id], id])
		if id == m.weather:
			hb.selected = hb.item_count - 1
	hb.item_selected.connect(func(k: int) -> void: _show(set_setting("weather", "" if k == 0 else wids[k - 1])))
	grid.add_child(hb)
	grid.add_child(editor.make_label("戦闘の曲の合図"))
	var be := LineEdit.new()
	be.text = m.bgm
	be.placeholder_text = "空なら自動（battle_field など）"
	be.text_submitted.connect(func(v: String) -> void: _show(set_setting("bgm", v)))
	grid.add_child(be)
	_backdrop_row(grid)
	grid.add_child(editor.make_label("大きさ"))
	var sr := HBoxContainer.new()
	sr.add_child(editor.make_label("%d × %d マス" % [m.width, m.height]))
	if editor.mode != "height":
		sr.add_child(editor._button("大きさを変える", func() -> void: preload("res://scripts/editor/resize_map.gd").ask(editor)))
	grid.add_child(sr)
	_box.add_child(editor.make_note("天気は、戦略画面から始めた戦闘では戦略画面の天気が使われます。曲の合図は、その名前の曲が設定に無ければ自動で選びます"))
	_box.add_child(editor.make_note("遠景は斜め表示の地形の奥に、画面に固定して出します（真上表示・二画面では出しません）。通行や高さには影響しません。保存すると、地図ファイルの隣に画像をコピーします"))
	_box.add_child(editor._button("地図を検査する", func() -> void: run_check()))
	if results.is_empty():
		_box.add_child(editor.make_note("検査の結果：まだ検査していないか、問題はありません"))
	for r in results:
		var b := Button.new()
		b.text = ("✖ " if r["level"] == "error" else "⚠ ") + String(r["message"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if r.get("cells", []).is_empty():
			b.text += "（位置なし）"
			b.disabled = true
			b.tooltip_text = "この警告には地図上の位置がありません"
		else:
			b.tooltip_text = "地図でこの場所を表示します"
			if not r.get("objects", []).is_empty():
				b.tooltip_text = "その場所を表示し、当てはまる物を選びます"
			b.pressed.connect(_show_result_on_map.bind(r))
		_box.add_child(b)


func _show(msg: String) -> void:
	if msg != "":
		editor._message(msg)
