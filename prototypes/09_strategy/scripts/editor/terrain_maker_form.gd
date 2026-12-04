# 地形の下書きの中身を編集する。世界に書き込む前に中央の下見にも変更を渡す。
# 効果を選び直すとき、元から付いていた効果の重なり数を保つ。
extends VBoxContainer

signal edited(key: String, value: Variant)
signal import_requested
signal variant_import_requested(face: String)
var advanced := Button.new()
var id_field := LineEdit.new()
var title_field := LineEdit.new()
var category := LineEdit.new()
var color_field := ColorPickerButton.new()
var tile := OptionButton.new()
var can_cover := CheckBox.new()
var cliff_tile := OptionButton.new()
var lip_enabled := CheckBox.new()
var lip_tile := OptionButton.new()
var blend_group := VBoxContainer.new()
var blend_priority := SpinBox.new()
var blend_width := SpinBox.new()
var blend_shape := OptionButton.new()
var blend_tile := OptionButton.new()
var _priority_explicit := false
var passable := CheckBox.new()
var cost := preload("number_slider.gd").new()
var tags := LineEdit.new()
var effects := MenuButton.new()
var description := TextEdit.new()
var lua_source := CodeEdit.new()
var variants := preload("tile_variants_form.gd").new()
var auto_objects := preload("auto_objects_form.gd").new()
var object_defs := {}
var _effect_list: Array = []
var _effect_defs := {}
var _loading := false


# 編集項目に一定の幅のラベルを付ける。
func _row(title: String, field: Control, id: String, parent: Container = null) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 70
	row.add_child(label)
	field.name = "TerrainMaker"+id
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	if parent == null: add_child(row)
	else: parent.add_child(row)


# スライダーの数値とチェック欄の状態を、下書きの項目に対応させる。
func setup(defs: Dictionary) -> void:
	_effect_defs = defs
	_row("表示名",title_field,"Name")
	advanced.name = "TerrainMakerAdvanced"
	advanced.text = "詳しい設定"
	advanced.toggle_mode = true
	add_child(advanced)
	_row("地形ID",id_field,"Id")
	var id_row := id_field.get_parent() as HBoxContainer
	id_row.hide()
	advanced.toggled.connect(id_row.set_visible)
	id_field.tooltip_text = "地図・パレット・台本で使うID。保存すると使用箇所を確認できます。"
	_row("分類",category,"Category")
	_row("地図での色",color_field,"Color")
	color_field.edit_alpha = false
	_row("タイル",tile,"Tile")
	tile.fit_to_longest_item = false
	tile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var import_button := Button.new()
	import_button.name = "TerrainMakerImport"
	import_button.text = "タイル画像を取り込む…"
	import_button.pressed.connect(func(): import_requested.emit())
	add_child(import_button)
	can_cover.name = "TerrainMakerCanCover"
	can_cover.text = "覆いにできる"
	add_child(can_cover)
	_row("崖の面の絵", cliff_tile, "CliffTile")
	lip_enabled.name = "TerrainMakerLipEnabled"
	lip_enabled.text = "上の縁に飾りを付ける"
	add_child(lip_enabled)
	_row("縁の飾りの絵", lip_tile, "LipTile")
	for choice in [cliff_tile, lip_tile]:
		choice.fit_to_longest_item = false
		choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	can_cover.toggled.connect(func(on): _change("can_cover", on))
	cliff_tile.item_selected.connect(func(i): _change("cliff_tile", cliff_tile.get_item_metadata(i)))
	lip_enabled.toggled.connect(func(on): lip_tile.disabled = not on; _change("lip_enabled", on))
	lip_tile.item_selected.connect(func(i): _change("lip_tile", lip_tile.get_item_metadata(i)))
	variants.setup()
	add_child(variants)
	variants.edited.connect(_change)
	variants.import_requested.connect(func(face): variant_import_requested.emit(face))
	_setup_blend()
	auto_objects.setup()
	add_child(auto_objects)
	auto_objects.edited.connect(func(rule): _change("auto_objects", rule))
	passable.name = "TerrainMakerPassable"
	passable.text = "歩いて通れる"
	add_child(passable)
	cost.min_value = 1
	cost.max_value = 100
	cost.allow_greater = true
	cost.step = 1
	cost.initial = 10
	_row("移動の重さ",cost,"Cost")
	tags.placeholder_text = "複数の印は読点で区切る"
	_row("印",tags,"Tags")
	_row("効果",effects,"Effects")
	effects.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var popup := effects.get_popup()
	popup.hide_on_checkable_item_selection = false
	for id: String in defs:
		popup.add_check_item(String(defs[id].get("name",id)))
		popup.set_item_metadata(popup.item_count-1,id)
	popup.index_pressed.connect(_toggle_effect)
	description.custom_minimum_size.y = 76
	description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_row("説明",description,"Description")
	var caption := Label.new()
	caption.text = "戦闘開始時のスクリプト（Lua）"
	add_child(caption)
	lua_source.name = "TerrainMakerLua"
	lua_source.custom_minimum_size.y = 120
	lua_source.gutters_draw_line_numbers = true
	lua_source.placeholder_text = '-- 雨の戦闘だけ毒を付ける\nif battle_weather() == "rain" then\n    add_terrain_effect("poison")\nend'
	lua_source.tooltip_text = "battle_weather() は開始時の天気IDを返します（雨: rain、雪: snow、晴れ: clear）。\nadd_terrain_effect(効果ID, 重数) でこの戦闘だけ地形に効果を足します。重数は省略できます。"
	add_child(lua_source)
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(self, lua_source, "terrain")
	lua_source.text_changed.connect(func(): _change("battle_start_lua",lua_source.text))
	title_field.text_changed.connect(func(value): _change("name",value))
	category.text_changed.connect(func(value): _change("category",value))
	color_field.color_changed.connect(func(value: Color): _change("color","#"+value.to_html(false)))
	tile.item_selected.connect(_tile_changed)
	passable.toggled.connect(func(on): cost.editable=on; _change("passable",on))
	cost.value_changed.connect(func(value): _change("move_cost",roundi(value)))
	tags.text_changed.connect(_set_tags)
	description.text_changed.connect(func(): _change("description",description.text))


# 境目の設定だけを開けるようにし、作成済みの16枚素材と自動の型を選べるようにする。
func _setup_blend() -> void:
	var toggle := Button.new()
	toggle.name = "TerrainMakerBlend"
	toggle.text = "境目のなじませ"
	toggle.toggle_mode = true
	add_child(toggle)
	add_child(blend_group)
	blend_group.hide()
	toggle.toggled.connect(blend_group.set_visible)
	blend_priority.min_value = -9999
	blend_priority.max_value = 9999
	blend_priority.allow_lesser = true
	blend_priority.allow_greater = true
	blend_priority.tooltip_text = "大きい数字の地形が、隣の地形にはみ出します。"
	_row("重なりの順番", blend_priority, "BlendPriority", blend_group)
	blend_width.min_value = 0
	blend_width.max_value = 8
	blend_width.suffix = "px"
	blend_width.tooltip_text = "自動の型の幅です。16枚素材を指定したときは絵の幅を使います。0にすると、どちらもはみ出しません。"
	_row("はみ出す幅", blend_width, "BlendWidth", blend_group)
	for style in [["smooth", "なめらか"], ["jagged", "ぎざぎざ"], ["noise", "ノイズ"]]:
		blend_shape.add_item(style[1])
		blend_shape.set_item_metadata(blend_shape.item_count - 1, style[0])
	_row("自動の型", blend_shape, "BlendShape", blend_group)
	blend_tile.fit_to_longest_item = false
	blend_tile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_row("境目の絵", blend_tile, "BlendTile", blend_group)
	blend_priority.value_changed.connect(func(value):
		_priority_explicit = true
		_change("blend_priority", roundi(value)))
	blend_width.value_changed.connect(func(value): _change("blend_width", roundi(value)))
	blend_shape.item_selected.connect(func(i): _change("blend_shape", blend_shape.get_item_metadata(i)))
	blend_tile.item_selected.connect(func(i):
		blend_shape.disabled = i != 0
		_change("blend_tile", blend_tile.get_item_metadata(i)))


# 順番を指定していない地形は、タイルを替えるときも素材本来の並びを使う。
func _tile_changed(index: int) -> void:
	if not _priority_explicit: blend_priority.set_value_no_signal(index)
	_change("tile", tile.get_item_metadata(index))


# 下書きを画面に写す間は、保存前の変更として扱わない。
func _change(key: String, value: Variant) -> void:
	if _loading: return
	if key in ["tile", "cliff_tile"]: variants.set_fallback("top" if key == "tile" else "cliff", String(value))
	edited.emit(key,value)


# 読点またはカンマで印を区切り、空欄と重複を取り除く。
func _set_tags(value: String) -> void:
	var items: Array[String] = []
	for entry in value.replace("、",",").replace("，",",").split(",",false):
		var label := entry.strip_edges()
		if not label.is_empty() and label not in items: items.append(label)
	_change("tags",items)


# タイルの一覧にライブラリの絵と名前を並べる。
func set_tiles(layers: Array, icons: Dictionary, cliff_icon: Texture2D) -> void:
	variants.set_tiles(layers, icons)
	tile.clear()
	blend_tile.clear()
	blend_tile.add_item("型から自動で作る")
	blend_tile.set_item_metadata(0, "")
	cliff_tile.clear()
	cliff_tile.add_icon_item(cliff_icon, "標準の崖")
	cliff_tile.set_item_metadata(0, "")
	lip_tile.clear()
	lip_tile.add_item("上の面と同じ絵")
	lip_tile.set_item_metadata(0, "")
	for layer: Dictionary in layers:
		var id := String(layer.id)
		for choice in [tile, cliff_tile, lip_tile, blend_tile]:
			choice.add_icon_item(icons.get(id), String(layer.get("name", id)))
			choice.set_item_metadata(choice.item_count-1, id)


# 名前・色・印・選んだ見た目を編集欄へ写す。
func show_record(id: String, record: Dictionary, tile_id: String) -> void:
	_loading = true
	variants.show_record(record, tile_id)
	auto_objects.show_rule(record.get("auto_objects", {}), object_defs)
	id_field.text = id
	title_field.text = String(record.get("name",id))
	category.text = String(record.get("category","従来の地形"))
	color_field.color = Color.from_string(String(record.get("color","#777777")),Color.GRAY)
	for i in tile.item_count:
		if tile.get_item_metadata(i)==tile_id: tile.select(i); break
	_priority_explicit = record.has("blend_priority")
	blend_priority.set_value_no_signal(record.get("blend_priority", maxi(tile.selected,0)))
	blend_width.set_value_no_signal(record.get("blend_width", 3))
	for i in blend_shape.item_count:
		if blend_shape.get_item_metadata(i) == record.get("blend_shape", "smooth"): blend_shape.select(i); break
	can_cover.set_pressed_no_signal(record.get("can_cover", false))
	lip_enabled.set_pressed_no_signal(record.get("lip_enabled", false))
	lip_tile.disabled = not lip_enabled.button_pressed
	for pair in [[cliff_tile, "cliff_tile"], [lip_tile, "lip_tile"], [blend_tile, "blend_tile"]]:
		var choice: OptionButton = pair[0]
		choice.select(0)
		for i in choice.item_count:
			if choice.get_item_metadata(i) == record.get(pair[1], ""): choice.select(i); break
	blend_shape.disabled = blend_tile.selected > 0
	passable.set_pressed_no_signal(bool(record.get("passable",true)))
	cost.editable = passable.button_pressed
	cost.set_value_no_signal(int(record.get("move_cost",10)))
	tags.text = "、".join(PackedStringArray(record.get("tags",[])))
	description.text = String(record.get("description",""))
	lua_source.text = String(record.get("battle_start_lua",""))
	_effect_list = preload("res://scripts/effect_data.gd").normalize_applies(record.get("effects",[]))
	_sync_effects()
	_loading = false


# 既存の効果はその定義ごと残し、指定した効果だけを追加・削除する。
func _toggle_effect(index: int) -> void:
	var id := String(effects.get_popup().get_item_metadata(index))
	var previous := _effect_list.size()
	_effect_list = _effect_list.filter(func(item): return item.id!=id)
	if _effect_list.size()==previous: _effect_list.append({"id":id,"stacks":1})
	_sync_effects()
	_change("effects",_effect_list.duplicate(true))


# 複数の効果名を選択ボタンとチェックに反映する。
func _sync_effects() -> void:
	var ids := []
	var names := PackedStringArray()
	for entry in _effect_list:
		var id := String(entry.id)
		ids.append(id)
		names.append(String(_effect_defs.get(id,{}).get("name",id)))
	var popup := effects.get_popup()
	for i in popup.item_count: popup.set_item_checked(i,popup.get_item_metadata(i) in ids)
	effects.text = "なし" if ids.is_empty() else "、".join(names)
