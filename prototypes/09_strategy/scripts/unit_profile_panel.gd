# ユニットの情報パネル。編成済みの行だけ数値編集を許し、候補一覧と戦闘中は閲覧専用。
#   編成画面（test_battle_picker.gd）と戦闘画面（main.gd、一時停止中にユニットをクリック）の両方で使う。
#   show_unit(兵種の定義, 属性の一覧, rules, 戦闘中の今の値) で開く。閉じるボタンか hide() で閉じる。
#   並び（原作の詳細パネルにならう、#2064）：
#     上：左上に小さいユニット絵（味方の色。戦闘中はその陣営の色）、名前（種族）／Lv クラス（性別）
#     左：能力の表（移動型、HP〜財政力。戦闘中は「今/元」、変わった数は黄色）
#     右：技のアイコン（マウスを重ねると名前）、リーダー・アシストスキル、耐性（段階ごとの色）
#     右下：顔（作者の希望、#2116）
extends PanelContainer

const SkillDetail := preload("res://scripts/unit_skill_detail.gd")
const UnitProfile := preload("res://scripts/unit_profile.gd")
const UnitChip := preload("res://scripts/formation_unit_chip.gd")

const PANEL_SIZE := Vector2(640, 640)
const ICON_SIZE := Vector2(32, 32)
const ICON_COLUMNS := 8
const FACE_SIZE := Vector2(96, 96)
const SUB_COLOR := Color("#7fe0ff")
const LABEL_COLOR := Color("#d8d8d8")
const GIVEN_COLOR := Color(0.6, 1.0, 0.6)   # 部隊の中で付いた技（#2126）
const CHANGED_COLOR := Color("#ffff00")
const BOX_COLOR := Color(0.0, 0.0, 0.0, 0.35)

static var _textures := {}   # 絵のパス → 読んだ絵（同じ絵を何度も読まない）
static var _chips: UnitChip   # 小さいユニット絵（同じ絵を何度も読まない）

var _body := VBoxContainer.new()
var _font: Font
# 顔の絵の抜き色（[R, G, B] 0〜255。戦場の face_colorkey）。この色の点を透明にする。null なら抜かない。
var face_colorkey: Variant = null


func _init() -> void:
	visible = false
	custom_minimum_size = PANEL_SIZE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.06, 0.95)
	style.border_color = Color(0.55, 0.45, 0.35, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)


func set_font(font: Font) -> void:
	_font = font


func show_unit(def: Dictionary, attributes: Dictionary, rules: Dictionary, live := {}) -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var m := UnitProfile.model(def, attributes, rules, live)
	_body.add_child(_header(m, _chip_of(def, int(live.get("team_index", 0)))))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	row.add_child(_stats_box(m, live.get("edit_number", Callable()), live.get("edited", {})))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var detail := SkillDetail.new(_font)
	# 固有の技と同じ入力処理に通し、隊長・部下から受け取った技もクリックで開く。
	# skill_list が作った表示専用配列だけに足し、編成を変えたら毎回作り直す。
	var given: Variant = live.get("given")
	if given is Array:
		for pair: Variant in given:
			if pair is Array and pair.size() >= 3 and pair[2] is Array:
				m.skills.append_array(pair[2])
	# 置き換えた技は一覧から外し、覚えた技は名前で足す（#2786）。
	UnitProfile.remove_skills(m.skills, live.get("replaced", []))
	right.add_child(_skill_icons(m.skills, detail))
	right.add_child(detail)
	for pair: Array in [["リーダースキル：", m.leader_skills], ["アシストスキル：", m.assist_skills]]:
		if not (pair[1] as Array).is_empty():
			right.add_child(_label(String(pair[0]) + "、".join(PackedStringArray(pair[1])), 13, LABEL_COLOR, true))
	var learned: Array = live.get("learned", [])
	if not learned.is_empty():
		right.add_child(_label("覚えた技：" + "、".join(PackedStringArray(learned.map(
			func(row: Dictionary) -> String: return row.name))), 13, GIVEN_COLOR, true))
	# 部隊の中で付いた技（原作式のリーダー・アシストスキル、#2126）。live の "given"：[[見出し, [技の名前…]]…]。
	if given is Array:
		for pair: Variant in given:
			if pair is Array and pair.size() >= 2 and pair[1] is Array and not (pair[1] as Array).is_empty():
				# 置き換えた技の名前は、付いた技の行にも残さない（#2786）。
				var gone: Array = live.get("replaced", []).map(func(row: Dictionary) -> String: return row.name)
				var names: Array = pair[1].filter(func(name: String) -> bool: return not name in gone)
				if not names.is_empty():
					right.add_child(_label(String(pair[0]) + "、".join(PackedStringArray(names)), 13, GIVEN_COLOR, true))
	var resist := VBoxContainer.new()
	resist.add_theme_constant_override("separation", 0)
	right.add_child(resist)
	for r: Dictionary in m.resist:
		resist.add_child(_label(String(r.text), 13, Color(String(r.color)), true))
	# 顔は右下に置く。上の中身が少なくても下に寄せる。
	var face := _texture(String(m.face), face_colorkey)
	if face != null:
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(gap)
		var pic := TextureRect.new()
		pic.texture = face
		pic.custom_minimum_size = FACE_SIZE
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_horizontal = Control.SIZE_SHRINK_END
		pic.name = "Face"
		_body.add_child(pic)
	visible = true


# 兵種の小さいユニット絵（chip.image）。無ければ null。
static func _chip_of(def: Dictionary, team: int) -> Texture2D:
	if _chips == null:
		_chips = UnitChip.new()
	return _chips.texture({"u": def}, "u", clampi(team, 0, 1))


func _header(m: Dictionary, chip: Texture2D = null) -> Control:
	var top := HBoxContainer.new()
	if chip != null:
		var small := TextureRect.new()
		small.texture = chip
		small.custom_minimum_size = Vector2(UnitChip.CHIP_SIZE, UnitChip.CHIP_SIZE)
		small.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		small.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		small.name = "Chip"
		top.add_child(small)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_label(String(m.title), 18, Color.WHITE))
	if not String(m.subtitle).is_empty():
		names.add_child(_label(String(m.subtitle), 15, SUB_COLOR))
	top.add_child(names)
	var close := Button.new()
	close.text = "×"
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(hide)
	top.add_child(close)
	return top


# 能力の表。編集先が指定されたときだけ、数値を押して変更できるようにする。
func _stats_box(m: Dictionary, edit := Callable(), edited := {}) -> Control:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = BOX_COLOR
	style.border_color = Color(0.8, 0.8, 0.8, 0.6)
	style.set_border_width_all(1)
	style.set_content_margin_all(8)
	box.add_theme_stylebox_override("panel", style)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)
	if edit.is_valid():
		grid.add_child(_label("レベル", 15, LABEL_COLOR))
		grid.add_child(_edit_button("level", "Lv", int(edited.get("current_level", 1)), edited.has("level"), edit))
	if not String(m.movetype).is_empty():
		grid.add_child(_label("移動型", 15, LABEL_COLOR))
		grid.add_child(_label(String(m.movetype), 15, Color.WHITE, false, HORIZONTAL_ALIGNMENT_RIGHT))
	for row: Dictionary in m.stats:
		var changed: bool = row.now != row.base
		grid.add_child(_label(String(row.label), 15, LABEL_COLOR))
		if edit.is_valid():
			var key := _stat_key(row.label)
			if not key.is_empty():
				grid.add_child(_edit_button(key, row.label, int(row.now), edited.get("stats", {}).has(key), edit))
				continue
		grid.add_child(_label("%s/%s" % [row.now, row.base], 15, CHANGED_COLOR if changed else Color.WHITE, false, HORIZONTAL_ALIGNMENT_RIGHT))
	if edit.is_valid():
		grid.add_child(_label("この行", 13, LABEL_COLOR))
		var reset := Button.new()
		reset.text = "初期化"
		reset.tooltip_text = "この行のレベルと能力値をすべて元に戻す"
		reset.disabled = not edited.has("level") and edited.get("stats", {}).is_empty()
		reset.pressed.connect(edit.bind("", "", 0))
		grid.add_child(reset)
	return box


# 詳細パネルの項目名から、試験用の上書きで使う能力名を得る。
func _stat_key(label: String) -> String:
	for entry: Array in UnitProfile.STAT_ROWS:
		if entry[1] == label:
			return entry[0][0]
	return ""


# 編集した項目だけを黄色にする。数値の保存先は編成画面が決める。
func _edit_button(key: String, label: String, value: int, changed: bool, edit: Callable) -> Button:
	var button := Button.new()
	button.name = "Edit_" + key
	button.text = str(value)
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.custom_minimum_size.x = 86
	button.tooltip_text = label + " を変更"
	if changed:
		button.add_theme_color_override("font_color", CHANGED_COLOR)
	button.pressed.connect(edit.bind(key, label, value))
	return button


# 技のアイコンを並べる。アイコンの無い技は名前の札。マウスを重ねると技の名前、クリックでその技の詳細。
func _skill_icons(skills: Array, detail: SkillDetail = null) -> Control:
	var grid := GridContainer.new()
	grid.columns = ICON_COLUMNS
	for skill: Dictionary in skills:
		var cell := Control.new()
		cell.custom_minimum_size = ICON_SIZE
		for layer: Variant in skill.icon:
			var path: Variant = layer.get("path") if layer is Dictionary else layer
			if not path is String:
				continue
			var alpha: Variant = layer.get("alpha", 0) if layer is Dictionary else 0
			var flag: Variant = layer.get("original_black_key", false) if layer is Dictionary else false
			var keyed: bool = flag is bool and flag and (alpha is int or alpha is float) and is_finite(alpha) and float(alpha) == 0.0
			var tex := _icon_layer_texture(path, keyed)
			if tex == null:
				continue
			var r := TextureRect.new()
			r.texture = tex
			# 同じ画像を別の濃さで使えるよう、キャッシュされた画像には触れない。
			if (alpha is int or alpha is float) and is_finite(alpha) and int(alpha) != 0:
				r.self_modulate.a = float(int(alpha) & 255) / 255.0
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(r)
		if cell.get_child_count() == 0:
			cell.free()
			var tag := _label(String(skill.name).left(3), 11, Color.WHITE)
			tag.custom_minimum_size = ICON_SIZE
			tag.clip_text = true
			cell = tag
		cell.tooltip_text = String(skill.get("tooltip", skill.name))
		if detail != null:
			cell.tooltip_text = String(skill.name) + "\nクリックで詳細"
			detail.bind_cell(cell, skill)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(cell)
	return grid


func _label(text: String, font_size: int, color: Color, wrap := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	if _font != null:
		label.add_theme_font_override("font", _font)
	return label


# 原作の整数0だけ、指定された層の黒を抜く。キャッシュの元絵は書き換えない。
static func _icon_layer_texture(path: String, keyed: bool) -> Texture2D:
	if not keyed:
		return _texture(path)
	if not path.begins_with("res://"):
		return _texture(path, [0, 0, 0])
	var cache_key := path + "\n原作技能アイコン黒抜き"
	if _textures.has(cache_key):
		return _textures[cache_key]
	var source := _texture(path)
	if source == null:
		return null
	var image := source.get_image()
	if image == null or image.is_empty():
		return source
	image = image.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return source
	_cut_colorkey(image, [0, 0, 0])
	var tex := ImageTexture.create_from_image(image)
	_textures[cache_key] = tex
	return tex


# 絵のパス（res:// か、作者の PC の中の絶対パス）から絵を読む。読めなければ null。
static func _texture(path: String, colorkey: Variant = null) -> Texture2D:
	if path.is_empty():
		return null
	var cache_key := path + str(colorkey)
	if _textures.has(cache_key):
		return _textures[cache_key]
	var tex: Texture2D = null
	if path.begins_with("res://"):
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			_cut_colorkey(image, colorkey)
			tex = ImageTexture.create_from_image(image)
	_textures[cache_key] = tex
	return tex


# 抜き色（[R, G, B]）の点を透明にする。
static func _cut_colorkey(image: Image, colorkey: Variant) -> void:
	if not colorkey is Array or (colorkey as Array).size() < 3:
		return
	var key := Color8(int(colorkey[0]), int(colorkey[1]), int(colorkey[2]))
	image.convert(Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if is_equal_approx(c.r, key.r) and is_equal_approx(c.g, key.g) and is_equal_approx(c.b, key.b):
				image.set_pixel(x, y, Color(0, 0, 0, 0))
