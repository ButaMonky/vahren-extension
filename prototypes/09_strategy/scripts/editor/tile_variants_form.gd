# 地形の上面・崖面それぞれに使う絵と出やすさを編集する。
# 候補ごとに素材一覧を複製せず、面ごとに一つの一覧から追加する。
extends VBoxContainer

signal edited(key: String, value: Variant)
signal import_requested(face: String)
var _options := VBoxContainer.new()
var _avoid := CheckBox.new()
var _faces := {}
var _fallback := {}
var _entries := {}
var _names := {}
var _icons := {}


# 設定を折りたたんで、地形メーカーのほかの項目にも届くようにする。
func setup() -> void:
	var open := Button.new()
	open.name = "TerrainMakerVariants"
	open.text = "絵のばらつき"
	open.toggle_mode = true
	add_child(open)
	add_child(_options)
	_options.hide()
	open.toggled.connect(_options.set_visible)
	for face in ["top", "cliff"]:
		_add_face(face)
	_avoid.name = "TerrainMakerAvoidRepeat"
	_avoid.text = "隣に同じ絵が続きにくくする"
	_avoid.toggled.connect(func(on): edited.emit("variant_avoid_repeat", on))
	_options.add_child(_avoid)


# 上面と崖面で独立した候補・素材の取り込み先を用意する。
func _add_face(face: String) -> void:
	var label := Label.new()
	label.text = "上の面" if face == "top" else "崖の面"
	_options.add_child(label)
	var rows := VBoxContainer.new()
	_options.add_child(rows)
	var line := HBoxContainer.new()
	var picker := OptionButton.new()
	picker.name = "VariantLibrary_" + face
	picker.fit_to_longest_item = false
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.tooltip_text = "素材ライブラリから絵を選ぶ"
	picker.item_selected.connect(func(_index): _update_add(face))
	line.add_child(picker)
	var add := Button.new()
	add.name = "VariantAdd_" + face
	add.text = "追加"
	add.pressed.connect(_add_selected.bind(face))
	line.add_child(add)
	var file := Button.new()
	file.name = "VariantImport_" + face
	file.text = "取り込む…"
	file.tooltip_text = "16枚形式のPNGを素材ライブラリに取り込み、この面に追加する"
	file.pressed.connect(func(): import_requested.emit(face))
	line.add_child(file)
	_options.add_child(line)
	_faces[face] = {"rows":rows, "picker":picker, "add":add}
	_entries[face] = []


# 素材一覧を世界の変更・取り込みのときにだけ再作成する。
func set_tiles(layers: Array, icons: Dictionary) -> void:
	_icons = icons
	_names.clear()
	for face in _faces:
		var picker: OptionButton = _faces[face].picker
		picker.clear()
		for layer: Dictionary in layers:
			var id := String(layer.id)
			_names[id] = String(layer.get("name", id))
			picker.add_icon_item(icons.get(id), _names[id])
			picker.set_item_metadata(picker.item_count - 1, id)


# 古い地形は候補なしのまま現在のタイルを使う。選択だけで下書きを変更しない。
func show_record(record: Dictionary, top_tile: String) -> void:
	_fallback = {"top":top_tile, "cliff":String(record.get("cliff_tile",""))}
	_avoid.set_pressed_no_signal(record.get("variant_avoid_repeat", false))
	for face: String in _faces:
		_entries[face] = []
		var entries = record.get(face + "_variants", [])
		if entries is Array:
			for entry in entries:
				if entry is Dictionary and entry.get("tile") is String and not entry.tile.is_empty():
					_entries[face].append(entry.duplicate(true))
		_rebuild_rows(face)


# 元のタイルの選択を変えた場合も、最初に候補を足すときは最新の選択を残す。
func set_fallback(face: String, id: String) -> void:
	_fallback[face] = id
	if _entries[face].is_empty(): _rebuild_rows(face)


# 選択中の素材を候補に足す。
func _add_selected(face: String) -> void:
	var picker: OptionButton = _faces[face].picker
	if picker.selected >= 0: add_tile(face, String(picker.get_selected_metadata()))


# 最初に別の絵を足すときは、既に使っていた素材も重み1で候補に残す。
func add_tile(face: String, id: String) -> void:
	var list: Array = _entries[face]
	if list.any(func(entry): return entry.tile == id): return
	var base := String(_fallback.get(face, ""))
	if list.is_empty() and not base.is_empty() and base != id:
		list.append({"tile":base,"weight":1})
	list.append({"tile":id,"weight":1})
	_rebuild_rows(face)
	edited.emit(face + "_variants", list.duplicate(true))


# 使用中の素材には追加ボタンを重ねて押せないようにする。
func _update_add(face: String) -> void:
	var picker: OptionButton = _faces[face].picker
	var chosen = picker.get_selected_metadata() if picker.selected >= 0 else null
	_faces[face].add.disabled = chosen == null or _entries[face].any(func(entry): return entry.tile == chosen)


# 候補に付けた重みと小さい見本を並べ、見失った素材もIDで示す。
func _rebuild_rows(face: String) -> void:
	var rows: VBoxContainer = _faces[face].rows
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	var list: Array = _entries[face]
	if list.is_empty():
		var base := String(_fallback.get(face, ""))
		var note := Label.new()
		note.text = "現在の絵　" + String(_names.get(base, "標準の崖" if base.is_empty() else base))
		rows.add_child(note)
	for i in list.size():
		var id := String(list[i].tile)
		var row := HBoxContainer.new()
		var icon := TextureRect.new()
		icon.texture = _icons.get(id)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(32, 16)
		row.add_child(icon)
		var label := Label.new()
		label.text = String(_names.get(id, id))
		label.tooltip_text = id
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var weight := SpinBox.new()
		weight.min_value = .01
		weight.max_value = 10000
		weight.allow_greater = true
		weight.step = .01
		weight.prefix = "重み"
		weight.value = float(list[i].get("weight", 1))
		weight.value_changed.connect(_weight.bind(face, i))
		row.add_child(weight)
		var remove := Button.new()
		remove.text = "外す"
		remove.pressed.connect(_remove.bind(face, i))
		row.add_child(remove)
		rows.add_child(row)
	_update_add(face)


# 他の候補の重みを変えずに比率を更新する。
func _weight(value: float, face: String, i: int) -> void:
	_entries[face][i].weight = value
	edited.emit(face + "_variants", _entries[face].duplicate(true))


# 最後の候補を外すと従来の上面・崖面に戻る。
func _remove(face: String, i: int) -> void:
	_entries[face].remove_at(i)
	_rebuild_rows(face)
	edited.emit(face + "_variants", _entries[face].duplicate(true))
