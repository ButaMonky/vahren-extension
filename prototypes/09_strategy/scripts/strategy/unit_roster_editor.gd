# 作品だけの兵種を作り、戦略シナリオの隊長と配下に割り当てる。
extends AcceptDialog

const DataLoader := preload("res://scripts/data_loader.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const Document := preload("scenario_authoring.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const Equipment := preload("scenario_equipment.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const FormationStrip := preload("formation_strip.gd")
const UnitChips := preload("res://scripts/formation_unit_chip.gd")
const FORMATION_CHIP_LIMIT := 24
const BATTLE_MOTION_TITLES := {"idle": "待機", "walk": "歩き", "spear": "槍突き", "hit": "被弾", "defeat": "倒れる"}
const MISSING_MOTION_NOTES := {
	"idle": "待機の動きは未設定です。戦闘では骨の基本姿勢で立ちます。",
	"walk": "歩きの動きは未設定です。戦闘では骨の基本姿勢で移動します。",
	"spear": "槍突きの動きは未設定です。ボーンの槍突きは発動しません。",
	"hit": "被弾の動きは未設定です。戦闘ではそれまでの動きを続けます。",
	"defeat": "倒れる動きは未設定です。戦闘では死亡時にすぐ表示が消えます。",
}
const FORMATION_STATS := [
	["hp", "体力", 1.0],
	["atk", "攻撃", 1.0],
	["def", "守り", 0.0],
	["speed", "移動の速さ（マス/秒）", 1.0],
]
const WINDOW_SETTINGS := "user://unit-roster-editor.cfg"
const DEFAULT_WINDOW := Vector2i(1380, 850)
const MINIMUM_WINDOW := Vector2i(1020, 620)
const STAT_REFERENCE := "authoring_stat_reference"
const STATS := [
	["hp", "UnitHp", "体力", 1.0],
	["atk", "UnitAttack", "攻撃", 1.0],
	["def", "UnitDefense", "守り", 1.0],
	["speed", "UnitSpeed", "移動の速さ（マス/秒）", 0.05],
	["range", "UnitRange", "射程（マス）", 0.05],
	["cooldown", "UnitCooldown", "攻撃の間隔（秒）", 0.05],
	["radius", "UnitRadius", "足元の半径（マス）", 0.01],
]
# 原作と同じ能力の欄（BATTLE-VT-COMBAT.md §1、#1580）。[欄, 部品名, 表示, 最小, 最大, 刻み, 説明]。
#   開くだけでは書き換えず、入力した欄だけを保存する（今の作品の中身を変えない）。
const VT_STATS := [
	["mp", "UnitVtMp", "魔力量", 0.0, 99999.0, 1.0, "技に使う魔力の最大です。"],
	["magic", "UnitVtMagic", "魔力", 0.0, 9999.0, 1.0, "魔法の技の威力の元になります。"],
	["magdef", "UnitVtMagdef", "魔守り", 0.0, 9999.0, 1.0, "魔法の技から受けるダメージを減らします。"],
	["dext", "UnitVtDext", "技術", 0.0, 9999.0, 1.0, "状態異常の掛け合いと、技術型の技の威力に使います。"],
	["hprec", "UnitVtHprec", "体力回復", 0.0, 9999.0, 1.0, "行動の回ごとに体力が戻る量です。"],
	["mprec", "UnitVtMprec", "魔力回復", 0.0, 9999.0, 1.0, "行動の回ごとに魔力が戻る量です。"],
	["brave", "UnitVtBrave", "勇猛（0〜100）", 0.0, 100.0, 1.0, "今は保存と表示だけです。"],
	["summon_max", "UnitVtSummonMax", "召喚の限度（0は指定なし）", 0.0, 999.0, 1.0, "原作式の技の召喚で、1人が戦闘中に呼べる数（0 は既定の 12）。0にすると欄を消します。"],
]
const VT_ACTION_SPEED := ["speed", "UnitVtActionSpeed", "行動の速さ", 0.0, 9999.0, 1.0,
	"新方式の作品で、技の間隔が縮む速さです（100で約0.4秒ごと）。書いていなければ攻撃の間隔と同じになる値を出します。"]
const VT_ACTION_BORDER := 4000.0
const CUSTOM_LIMIT := 999999.0

signal edited

var scenario: Dictionary

var _catalog := {}
var _move_types := {}
var _unit_id := ""
var _person_id := ""
var _defs: ItemList
var _preview: RecruitPreview
var _preview_facing: OptionButton
var _preview_motion: OptionButton
var _preview_replay: Button
var _preview_note: Label
var _unit_search: LineEdit
var _unit_scope: OptionButton
var _unit_results: Label
var _duplicate_button: Button
var _delete_button: Button
var _fields: VBoxContainer
var _people: OptionButton
var _person_search: LineEdit
var _people_results: Label
var _sort_names: CheckButton
var _leader: OptionButton
var _troop: OptionButton
var _notice: Label
var _remove_reason: Label
var _formation: VBoxContainer
var _formation_chips: FormationStrip
var _formation_summary: Label
var _formation_overrides: Label
var _formation_values := {}
var _unit_chips := UnitChips.new()


# 兵種に登録されている絵とボーンを、同じ表示位置と足元で下見する。
class RecruitPreview extends Control:
	var motion_path := ""
	var rig := {}
	var chip: Texture2D
	var chip_path := ""
	var missing_part_paths := PackedStringArray()
	var foot := Vector2.ZERO
	var facing := "near"
	var clip := ""
	var seconds := 0.0
	var _art := {}
	var _fit_box := Rect2()


	func configure(unit: Dictionary) -> void:
		var requested := String(unit.get("motion", ""))
		if motion_path != requested:
			motion_path = requested
			rig = MotionRig.load_file(motion_path) if not motion_path.is_empty() else {}
			_art.clear()
		var source: Dictionary = unit.get("chip", {})
		chip_path = String(source.get("image", ""))
		if "%d" in chip_path:
			chip_path = chip_path % 0
		chip = MotionRig.read_image("", chip_path)
		foot = Vector2(float(source.get("foot_x", 0)), float(source.get("foot_y", 0)))
		set_process(not rig.is_empty())
		queue_redraw()


	func has_visual() -> bool:
		return chip != null or not rig.is_empty()


	func play(direction: String, clip_id: String) -> void:
		facing = direction
		clip = clip_id
		seconds = 0.0
		set_process(not rig.is_empty() and not _defeat_finished())
		_fit_box = Rect2()
		missing_part_paths.clear()
		if not rig.is_empty():
			var interval: Dictionary = rig.get("clips", {}).get(clip, {})
			var duration := float(interval.get("duration", 0.0))
			for fraction: float in [0.0, 0.25, 0.5, 0.75, 0.999]:
				var pose := _sample_at(duration * fraction)
				for part: Dictionary in pose.parts:
					var image := _texture(part.image)
					if image == null:
						var path := MotionRig.image_path(motion_path, part.image)
						if not missing_part_paths.has(path):
							missing_part_paths.append(path)
						continue
					var geometry := RigArt.part_geometry(part, image.get_size())
					for point: Vector2 in geometry.points:
						_fit_box = _fit_box.expand(point)
		queue_redraw()


	func sample_pose() -> Dictionary:
		if rig.is_empty():
			return {}
		return _sample_at(seconds)


	func _duration(id: String) -> float:
		return float(rig.get("clips", {}).get(id, {}).get("duration", 0.0))


	func _defeat_finished() -> bool:
		return clip == "defeat" and seconds >= _duration(clip)


	func _sample_at(time: float) -> Dictionary:
		var id := clip
		var duration := _duration(id)
		if id == "hit" and time >= duration:
			time -= duration
			id = "idle"
			duration = _duration(id)
		var at := fposmod(time, duration) if duration > 0.0 and id not in ["hit", "defeat"] else time
		return MotionRig.sample(rig, id, at, facing)


	func _texture(path: String) -> Texture2D:
		if not _art.has(path):
			_art[path] = MotionRig.read_image(motion_path, path)
		return _art[path]


	func _process(delta: float) -> void:
		if is_visible_in_tree():
			seconds += delta
			if _defeat_finished():
				set_process(false)
			queue_redraw()


	func _uses_chip(pose: Dictionary) -> bool:
		if clip == "defeat":
			return false
		if rig.is_empty():
			return true
		if pose.get("has_hidden_parts", false):
			return false
		for part: Dictionary in pose.parts:
			if _texture(part.image) != null:
				return false
		return true


	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#19232d"))
		var origin := Vector2(size.x * 0.5, size.y * 0.76)
		draw_line(Vector2(14, origin.y), Vector2(size.x - 14, origin.y), Color("#435361"))
		if _defeat_finished():
			return
		var pose := sample_pose()
		var use_chip := _uses_chip(pose)
		var fit := _fit_box
		if use_chip:
			fit = Rect2(-foot, chip.get_size()) if chip != null else Rect2()
		if not fit.has_area():
			return
		var scale := clampf(minf((size.x - 36.0) / fit.size.x, (size.y * 0.68) / fit.size.y), 0.10, 5.0)
		origin.x -= fit.get_center().x * scale
		origin.y -= fit.end.y * scale
		var transform := Transform2D(0.0, Vector2.ONE * scale, 0.0, origin)
		if use_chip:
			draw_set_transform_matrix(transform)
			draw_texture(chip, -foot)
			draw_set_transform_matrix(Transform2D.IDENTITY)
			return
		for part: Dictionary in pose.parts:
			var image := _texture(part.image)
			if image != null:
				RigArt.draw_part(self, part, image, transform)


func _ready() -> void:
	title = "兵種と配属"
	wrap_controls = false
	min_size = MINIMUM_WINDOW
	ok_button_text = "閉じる"
	confirmed.connect(_close_editor)
	canceled.connect(_close_editor)
	about_to_popup.connect(func(): _restore_editor_size.call_deferred(), CONNECT_ONE_SHOT)
	# 複製した兵種を作品へ書き戻すので、名前をそろえる前の兵種を使う（表示は _stats_view でそろえる）。
	_catalog = DataLoader.raw_units_for(scenario)
	_move_types = EffectData.move_types(DataLoader.load_json("res://data/move_types.json"))
	var layout := VBoxContainer.new()
	add_child(layout)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	layout.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 270
	body.add_child(left)
	var section := _label(left, "兵種")
	section.add_theme_font_size_override("font_size", 18)
	var filters := VBoxContainer.new()
	left.add_child(filters)
	_sort_names = CheckButton.new()
	_sort_names.name = "RosterSortNames"
	_sort_names.text = "一覧を名前順にする"
	_sort_names.tooltip_text = "兵種と人材を名前順に並べます。解除すると登録順に戻ります。"
	_sort_names.toggled.connect(func(_enabled: bool): _refresh_lists(_unit_selected()))
	left.add_child(_sort_names)
	_unit_search = _search_field(filters, &"UnitRosterSearch", "兵種名・IDで検索")
	_unit_search.text_changed.connect(func(_text: String): _filter_units())
	_unit_scope = OptionButton.new()
	_unit_scope.name = "UnitRosterScope"
	for option: String in ["すべての兵種", "作品の兵種", "内蔵の兵種"]:
		_unit_scope.add_item(option)
	_unit_scope.item_selected.connect(func(_index: int): _filter_units())
	filters.add_child(_unit_scope)
	_defs = ItemList.new()
	_defs.name = "UnitRosterKind"
	_defs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_defs.custom_minimum_size.y = 180
	left.add_child(_defs)
	_defs.item_selected.connect(_choose_unit)
	_unit_results = _label(left, "該当する兵種がありません。")
	var actions := HBoxContainer.new()
	left.add_child(actions)
	_duplicate_button = _button(actions, "複製して作る", &"UnitRosterDuplicate", _duplicate_unit)
	_delete_button = _button(actions, "削除…", &"UnitRosterDelete", _request_delete)
	_remove_reason = _label(left, "")
	_remove_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(VSeparator.new())
	_build_preview(body)
	body.add_child(VSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.name = "RosterFieldsScroll"
	scroll.custom_minimum_size.x = 365
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right)
	_label(right, "能力と耐性").add_theme_font_size_override("font_size", 18)
	_fields = VBoxContainer.new()
	right.add_child(_fields)
	right.add_child(HSeparator.new())
	var roster := _label(right, "人材ごとの兵種の割り当て")
	roster.add_theme_font_size_override("font_size", 18)
	_person_search = _search_field(right, &"RosterPersonSearch", "人材名・IDで検索")
	_person_search.text_changed.connect(func(_text: String): _refresh_people())
	_people = _picker(right, "人材", &"RosterPerson")
	_people.fit_to_longest_item = false
	_people.item_selected.connect(func(_index: int): _refresh_assignments())
	_people_results = _label(right, "該当する人材がありません。")
	_leader = _picker(right, "隊長の兵種", &"RosterLeader")
	_leader.item_selected.connect(_assign.bind("leader", _leader))
	_troop = _picker(right, "配下の兵種", &"RosterTroop")
	_troop.item_selected.connect(_assign.bind("troop", _troop))
	_build_formation(right)
	_notice = _label(layout, "")
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var people: Array = scenario.get("persons", [])
	if not people.is_empty():
		_person_id = String(people[0].id)
	else:
		_notice.text = "配属できる人材がありません。"
	if not _catalog.is_empty():
		_unit_id = String(_catalog.keys()[0])
	_refresh_lists()
	_rebuild_fields()


# 窓の大きさを同じPCの次回の制作に引き継ぐ。
func _restore_editor_size() -> void:
	if not is_inside_tree() or not visible:
		return
	var stored := ConfigFile.new()
	stored.load(WINDOW_SETTINGS)
	var saved: Variant = stored.get_value("window", "size", DEFAULT_WINDOW)
	var usable := Vector2i(get_tree().root.get_visible_rect().size)
	var available := usable - Vector2i(50, 58)
	size = (saved if saved is Vector2i else DEFAULT_WINDOW).clamp(MINIMUM_WINDOW, available.max(MINIMUM_WINDOW))
	position = (usable - size) / 2


func _close_editor() -> void:
	var stored := ConfigFile.new()
	stored.set_value("window", "size", size)
	stored.save(WINDOW_SETTINGS)
	queue_free()


func _build_preview(parent: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.custom_minimum_size.x = 310
	parent.add_child(column)
	_label(column, "兵種の下見").add_theme_font_size_override("font_size", 18)
	_preview = RecruitPreview.new()
	_preview.name = &"RosterPreviewArt"
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size.y = 280
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.clip_contents = true
	column.add_child(_preview)
	var controls := HBoxContainer.new()
	column.add_child(controls)
	_preview_facing = _picker(controls, "向き", &"RosterPreviewFacing")
	_set_items(_preview_facing, {"near": "手前向き", "far": "奥向き"}, "near")
	_preview_facing.item_selected.connect(_restart_preview)
	_preview_motion = _picker(controls, "動き", &"RosterPreviewMotion")
	_preview_motion.item_selected.connect(_restart_preview)
	_preview_replay = _button(controls, "最初から", &"RosterReplayMotion", _restart_preview.bind(0))
	_preview_note = _label(column, "")
	_preview_note.name = &"RosterPreviewSources"
	_preview_note.mouse_filter = Control.MOUSE_FILTER_PASS
	_preview_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# 画像しかない兵種は静止画、設定済みの兵種は作品にあるクリップを表示する。
func _refresh_preview(unit: Dictionary) -> void:
	var previous: Variant = _preview_motion.get_selected_metadata()
	_preview.configure(unit)
	var clips := {}
	var authored: Dictionary = _preview.rig.get("clips", {})
	if not _preview.rig.is_empty():
		for id: String in BATTLE_MOTION_TITLES:
			clips[id] = BATTLE_MOTION_TITLES[id] if authored.has(id) else "%s（未設定）" % BATTLE_MOTION_TITLES[id]
		for id: String in authored:
			if not clips.has(id):
				clips[id] = id
	var active_clip := String(previous) if previous is String and clips.has(previous) else ""
	if active_clip.is_empty() and not clips.is_empty():
		active_clip = String(clips.keys()[0])
	_set_items(_preview_motion, clips, active_clip)
	_preview_facing.disabled = _preview.rig.is_empty()
	_preview_motion.disabled = clips.is_empty()

	_restart_preview(0)


func _restart_preview(_index: int) -> void:
	var selected: Variant = _preview_motion.get_selected_metadata()
	var clip_id := String(selected) if selected is String else ""
	var authored: Dictionary = _preview.rig.get("clips", {})
	_preview_replay.disabled = not authored.has(clip_id)
	_preview.play(String(_preview_facing.get_selected_metadata()), clip_id)
	var sources := PackedStringArray()
	if not _preview.motion_path.is_empty():
		sources.append("動き: " + _preview.motion_path)
	if not _preview.chip_path.is_empty():
		sources.append("兵種の画像: " + _preview.chip_path)
	var fallback := "兵種の画像を表示" if _preview.chip != null else "代わりの画像もありません"
	if not _preview.motion_path.is_empty() and _preview.rig.is_empty():
		_preview_note.text = "動きのファイルを読めません。" + fallback + "。"
	elif not _preview.missing_part_paths.is_empty():
		var remaining := "表示が消えます" if clip_id == "defeat" else fallback
		_preview_note.text = "この向きで読めない部品が %d 件。描ける部品がないときは%s。" % [
			_preview.missing_part_paths.size(), remaining]
		for path: String in _preview.missing_part_paths:
			sources.append("読めない部品: " + path)
	elif not _preview.rig.is_empty():
		if not authored.has(clip_id):
			_preview_note.text = MISSING_MOTION_NOTES.get(clip_id, "")
		elif clip_id == "spear" and not authored[clip_id].has("spear"):
			_preview_note.text = "槍先と命中時間が未設定です。下見だけ再生できます。"
		elif clip_id == "hit":
			_preview_note.text = "被弾の動きを1回再生し、下見では待機に戻ります。"
		elif clip_id == "defeat":
			_preview_note.text = "倒れる動きを1回再生し、終わると表示が消えます。"
		else:
			_preview_note.text = "選んだ動きを繰り返し表示します。"
	elif _preview.chip != null:
		_preview_note.text = "兵種の画像を表示。ボーン・動きは未指定です。"
	else:
		_preview_note.text = "兵種の画像を読めません。" if not _preview.chip_path.is_empty() else "兵種の画像は未指定です。"
	_preview_note.tooltip_text = "\n".join(sources)
	_preview_note.mouse_default_cursor_shape = Control.CURSOR_ARROW if sources.is_empty() else Control.CURSOR_HELP


func _unit_selected() -> bool:
	return not _defs.get_selected_items().is_empty()


# 選んだ兵種を表示・編集する。
func _choose_unit(index: int) -> void:
	_unit_id = String(_defs.get_item_metadata(index))
	_notice.text = ""
	_rebuild_fields()


# 元の絵・足元の点・能力を引き継ぎ、別の作品内IDにする。
func _duplicate_unit() -> void:
	if not _unit_selected() or not _catalog.has(_unit_id):
		return
	var source := _record()
	var copy: Dictionary = source.duplicate(true)
	var baseline := {}
	var shown := _stats_view(source)
	for spec: Array in STATS:
		baseline[spec[0]] = shown.get(spec[0])
	copy[STAT_REFERENCE] = baseline
	var next := 1
	while _catalog.has("custom_%d" % next):
		next += 1
	_unit_id = "custom_%d" % next
	copy.name = "%sの複製" % String(copy.get("name", "兵種"))
	copy.ranged = bool(copy.get("ranged", false))
	var custom: Dictionary = scenario.get("unit_defs", {})
	custom[_unit_id] = copy
	scenario["unit_defs"] = custom
	_catalog[_unit_id] = copy
	edited.emit()
	_unit_search.text = ""
	if _unit_scope.selected == 2:
		_unit_scope.select(1)
	_refresh_lists()
	_rebuild_fields()
	_notice.text = "作品の兵種を作りました。"


# 元の兵種は閲覧だけにして、作品内の複製に変更を記録する。
func _rebuild_fields() -> void:
	_refresh_formation(_person())
	for child: Node in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	_update_delete()
	_duplicate_button.disabled = not _unit_selected() or not _catalog.has(_unit_id)
	if _duplicate_button.disabled:
		_refresh_preview({})
		return
	var unit := _record()
	var shown := _stats_view(unit)
	_refresh_preview(unit)
	var writable := _can_edit()
	var grid := GridContainer.new()
	grid.columns = 2
	_fields.add_child(grid)
	_label(grid, "名前")
	var field := LineEdit.new()
	field.name = "UnitName"
	field.text = String(unit.get("name", _unit_id))
	field.editable = writable
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	if writable:
		field.text_changed.connect(func(text: String):
			unit.name = text
			_refresh_lists(true)
			edited.emit())
	for spec: Array in STATS:
		_label(grid, spec[2])
		var spin := SpinBox.new()
		spin.name = spec[1]
		var bounds: Array = Document.UNIT_FIELDS[spec[0]]
		spin.min_value = bounds[0]
		spin.max_value = bounds[1]
		spin.step = spec[3]
		spin.value = float(shown.get(spec[0], bounds[0]))
		spin.editable = writable
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.tooltip_text = String(spec[2])
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		cell.add_child(spin)
		var diff := _label(cell, "")
		diff.name = String(spec[1]) + "Delta"
		diff.custom_minimum_size.x = 58
		diff.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_update_delta(diff, unit, String(spec[0]))
		if writable:
			spin.value_changed.connect(_write_stat.bind(unit, String(spec[0]), diff))
	var move := _picker(grid, "動き方", &"UnitMove")
	var move_names := {}
	for id: String in _move_types:
		move_names[id] = _move_types[id].name
	_set_items(move, move_names, String(shown.get("move", "")))
	move.disabled = not writable or move.item_count == 0
	if writable:
		move.item_selected.connect(func(index: int):
			unit[UnitStats.move_type_key(unit)] = String(move.get_item_metadata(index))
			edited.emit()
			_refresh_formation(_person()))
	_label(grid, "攻撃")
	var ranged := CheckButton.new()
	ranged.name = "UnitRanged"
	ranged.text = "遠距離"
	ranged.button_pressed = bool(unit.get("ranged", false))
	ranged.disabled = not writable
	if writable:
		ranged.toggled.connect(func(on: bool):
			unit.ranged = on
			edited.emit())
	grid.add_child(ranged)
	_add_resistances(unit, writable)
	_add_vt_stats(unit, writable)
	var motion := String(unit.get("motion", ""))
	_label(_fields, "動き　" + (motion.get_file() if not motion.is_empty() else "兵種の画像を使う"))
	var art := HBoxContainer.new()
	_fields.add_child(art)
	_button(art, "ボーン・動きのファイルを選ぶ…", &"UnitMotionChoose", _choose_motion.bind(unit)).disabled = not writable
	_button(art, "動きの指定を外す", &"UnitMotionClear", _clear_motion.bind(unit)).disabled = not writable or motion.is_empty()


# 原作と同じ能力（魔力・技術・魔力量・耐性の表・自作の能力など）。入力した欄だけを保存する。
func _add_vt_stats(unit: Dictionary, writable: bool) -> void:
	var section := VBoxContainer.new()
	section.name = "RosterVtStats"
	_fields.add_child(section)
	_label(section, "原作の能力")
	var vt := UnitStats.vt_combat(scenario)
	_label(section, "この作品は新方式（原作の式）で戦います。" if vt
		else "この作品は今の式で戦います。ここの値は保存され、新方式にしたときと Lua で使われます。")
	var grid := GridContainer.new()
	grid.columns = 2
	section.add_child(grid)
	var rows: Array = VT_STATS.duplicate()
	if vt:
		rows.insert(0, VT_ACTION_SPEED)
	for spec: Array in rows:
		var key := String(spec[0])
		_label(grid, spec[2]).tooltip_text = String(spec[6])
		var spin := SpinBox.new()
		spin.name = spec[1]
		spin.min_value = spec[3]
		spin.max_value = spec[4]
		spin.step = spec[5]
		spin.value = _vt_stat_value(unit, key)
		spin.editable = writable
		spin.tooltip_text = String(spec[6])
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(spin)
		if writable:
			spin.value_changed.connect(_write_vt_stat.bind(unit, key))
	_add_consti(section, unit, writable)
	_add_custom_stats(section, unit, writable)


# 欄の今の値。行動の速さは書いていなければ、攻撃の間隔と同じ間隔になる値（境目 ÷ (間隔 × 100)）。
func _vt_stat_value(unit: Dictionary, key: String) -> float:
	var value: Variant = unit.get(key)
	if _is_number(value):
		return float(value)
	if key == "speed":
		var cooldown: Variant = unit.get("cooldown", 1.0)
		return VT_ACTION_BORDER / (maxf(float(cooldown) if _is_number(cooldown) else 1.0, 1.0 / 30.0) * 100.0)
	return 0.0


# 有限の数か（文字や NaN の欄は「書いていない」と同じに扱う）。
static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _write_vt_stat(value: float, unit: Dictionary, key: String) -> void:
	if key == "summon_max" and is_zero_approx(value):
		unit.erase(key)
	else:
		unit[key] = value
	edited.emit()


# 耐性の表 consti（属性ごとに 0〜10、書いていなければ 5）。属性は同梱の一覧の順。兵種にだけある名前も並べる。
func _add_consti(section: VBoxContainer, unit: Dictionary, writable: bool) -> void:
	_label(section, "属性への耐性（0 致死 ／ 5 普通 ／ 10 無効）")
	var saved: Variant = unit.get("consti", {})
	var stored: Dictionary = saved if saved is Dictionary else {}
	var names := {}
	var attributes := UnitStats.load_attributes()
	for id: Variant in attributes:
		var entry: Variant = attributes[id]
		names[String(id)] = String(entry.get("name", id)) if entry is Dictionary else String(id)
	# 表示名で書いた耐性は、その属性の行で読む。一覧に無い名前は行を足す。
	var by_name := {}
	for id: String in names:
		by_name[names[id]] = id
	for key: Variant in stored:
		if key is String and not names.has(key) and not by_name.has(key):
			names[key] = key
	var rows := GridContainer.new()
	rows.name = "RosterConsti"
	rows.columns = 4
	section.add_child(rows)
	for id: String in names:
		var stored_key := id
		if not stored.has(id) and stored.has(names[id]):
			stored_key = names[id]
		_label(rows, names[id]).tooltip_text = id
		var spin := SpinBox.new()
		spin.name = "RosterConsti_" + id.validate_node_name()
		spin.set_meta("attribute_id", id)
		spin.min_value = 0
		spin.max_value = UnitStats.CONSTI_MAX
		spin.step = 1
		var value: Variant = stored.get(stored_key)
		spin.value = float(value) if _is_number(value) else float(UnitStats.CONSTI_DEFAULT)
		spin.editable = writable
		rows.add_child(spin)
		if writable:
			spin.value_changed.connect(_write_consti.bind(unit, stored_key))


# 5（普通）に戻した属性は表から外す。表が空になれば欄ごと外す。
func _write_consti(value: float, unit: Dictionary, key: String) -> void:
	var saved: Variant = unit.get("consti", {})
	var stored: Dictionary = saved.duplicate() if saved is Dictionary else {}
	if roundi(value) == UnitStats.CONSTI_DEFAULT:
		stored.erase(key)
	else:
		stored[key] = clampi(roundi(value), 0, UnitStats.CONSTI_MAX)
	if stored.is_empty():
		unit.erase("consti")
	else:
		unit["consti"] = stored
	edited.emit()


# 自作の能力 custom {名前: 数}。名前を変えたいときは消して足し直す。
func _add_custom_stats(section: VBoxContainer, unit: Dictionary, writable: bool) -> void:
	_label(section, "自作の能力（Lua・成長・表示から名前で読む）")
	var saved: Variant = unit.get("custom", {})
	var stored: Dictionary = saved if saved is Dictionary else {}
	var rows := GridContainer.new()
	rows.name = "RosterCustom"
	rows.columns = 3
	section.add_child(rows)
	for key: Variant in stored:
		var label := _label(rows, String(key))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spin := SpinBox.new()
		spin.name = "RosterCustom_" + String(key).validate_node_name()
		spin.min_value = -CUSTOM_LIMIT
		spin.max_value = CUSTOM_LIMIT
		spin.step = 0.01
		spin.value = float(stored[key]) if _is_number(stored[key]) else 0.0
		spin.editable = writable
		rows.add_child(spin)
		var remove := _button(rows, "消す", StringName("RosterCustomRemove_" + String(key).validate_node_name()),
			_remove_custom.bind(unit, String(key)))
		remove.disabled = not writable
		if writable:
			spin.value_changed.connect(_write_custom.bind(unit, String(key)))
	var add_row := HBoxContainer.new()
	section.add_child(add_row)
	var field := _search_field(add_row, &"RosterCustomName", "新しい能力の名前")
	field.clear_button_enabled = false
	field.editable = writable
	var add := _button(add_row, "足す", &"RosterCustomAdd", _add_custom.bind(unit, field))
	add.disabled = not writable


func _write_custom(value: float, unit: Dictionary, key: String) -> void:
	var saved: Variant = unit.get("custom", {})
	var stored: Dictionary = saved.duplicate() if saved is Dictionary else {}
	stored[key] = value
	unit["custom"] = stored
	edited.emit()


func _add_custom(unit: Dictionary, field: LineEdit) -> void:
	var key := field.text.strip_edges()
	var saved: Variant = unit.get("custom", {})
	var stored: Dictionary = saved.duplicate() if saved is Dictionary else {}
	if key.is_empty() or stored.has(key):
		_notice.text = "自作の能力の名前が空か、もうあります。" if not key.is_empty() else "自作の能力の名前を入れてください。"
		return
	stored[key] = 0
	unit["custom"] = stored
	edited.emit()
	_rebuild_fields()


func _remove_custom(unit: Dictionary, key: String) -> void:
	var saved: Variant = unit.get("custom", {})
	var stored: Dictionary = saved.duplicate() if saved is Dictionary else {}
	stored.erase(key)
	if stored.is_empty():
		unit.erase("custom")
	else:
		unit["custom"] = stored
	edited.emit()
	_rebuild_fields()


# 実際に使う状態効果の分類と、以前の兵種にだけ残っている分類を並べる。
func _add_resistances(unit: Dictionary, writable: bool) -> void:
	var section := VBoxContainer.new()
	section.name = "RosterResistances"
	_fields.add_child(section)
	_label(section, "状態への耐性")
	_label(section, "0% 通常 ／ 50% 半減 ／ 100% 無効 ／ 負の値は弱点")
	var saved: Variant = unit.get("resist", {})
	var stored: Dictionary = saved if saved is Dictionary else {}
	var groups := {}
	for effect: Dictionary in DataLoader.effects_for(scenario).values():
		var category := String(effect.get("resist", ""))
		if category.is_empty():
			continue
		var names: PackedStringArray = groups.get(category, PackedStringArray())
		var title := String(effect.get("name", category))
		if not names.has(title):
			names.append(title)
		groups[category] = names
	for category: Variant in stored:
		if category is String and not groups.has(category):
			groups[category] = PackedStringArray()
	if groups.is_empty():
		_label(section, "耐性を設定できる状態効果がありません。")
		return
	var rows := GridContainer.new()
	rows.columns = 2
	section.add_child(rows)
	var ordered := groups.keys()
	ordered.sort()
	for id: String in ordered:
		var names: PackedStringArray = groups[id]
		var title := id if names.is_empty() else "%s（%s）" % ["・".join(names), id]
		if title.is_empty():
			title = "名前の無い分類"
		var label := _label(rows, title)
		label.tooltip_text = title
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var cell := VBoxContainer.new()
		rows.add_child(cell)
		var percent := SpinBox.new()
		percent.name = "RosterResistance_" + id.validate_node_name()
		percent.set_meta("resistance_id", id)
		percent.min_value = -100.0
		percent.max_value = 100.0
		percent.step = 0.01
		percent.suffix = "%"
		percent.editable = writable
		percent.tooltip_text = "この分類の状態効果の強さを調整します。"
		percent.custom_minimum_size.x = 104
		cell.add_child(percent)

		var value: Variant = stored.get(id, 0.0)
		var valid := (value is int or value is float) and is_finite(float(value))
		var saved_percent := float(value) * 100.0 if valid else 0.0
		percent.value = saved_percent if is_finite(saved_percent) else 0.0
		var legacy_note: Label = null
		if stored.has(id) and (not valid or not is_equal_approx(saved_percent, percent.value)):
			var text := "%s%%" % str(saved_percent) if valid else str(value)
			legacy_note = _label(cell, "保存済み %s" % text)
			legacy_note.tooltip_text = "入力したときだけ、保存済みの値を置き換えます。"
		if writable:
			percent.value_changed.connect(_write_resistance.bind(unit, id, legacy_note))


# 開くだけでは書き換えず、変更した分類だけを保存する。
func _write_resistance(percent: float, unit: Dictionary, id: String, legacy_note: Label) -> void:
	var saved: Variant = unit.get("resist", {})
	var stored: Dictionary = saved.duplicate() if saved is Dictionary else {}
	if is_zero_approx(percent):
		if not stored.erase(id):
			return
	else:
		stored[id] = clampf(percent, -100.0, 100.0) / 100.0
	if stored.is_empty():
		unit.erase("resist")
	else:
		unit["resist"] = stored
	if legacy_note != null:
		legacy_note.hide()
	edited.emit()


func _write_stat(value: float, unit: Dictionary, key: String, result: Label) -> void:
	var vt := UnitStats.vt_combat(scenario)
	# 新方式の移動の速さは数の move。動き方の文字が move にあれば、原作と同じ movetype へ移してから書く
	#   （BATTLE-VT-COMBAT.md §2「数なら歩く速さ、文字なら動き方」。speed は行動の速さなので使わない）。
	if vt and key == "speed" and unit.get("move") is String:
		unit["movetype"] = unit.move
		unit["move"] = value
	# 作者が原作と同じ名前（attack など）で書いた兵種は、その名前へ書き戻す（unit_stats.gd）。
	unit[UnitStats.authored_key(unit, key, vt)] = value
	_update_delta(result, unit, key)
	edited.emit()
	_refresh_formation(_person())


# 複製時の値があるときだけ、作者用に差を符号付きで示す。
func _update_delta(result: Label, unit: Dictionary, key: String) -> void:
	var saved: Variant = unit.get(STAT_REFERENCE, {})
	if not saved is Dictionary:
		return
	var before: Variant = saved.get(key)
	if not before is int and not before is float:
		return
	var delta := snappedf(float(_stats_view(unit).get(key, before)) - float(before), 0.01)
	result.text = ("+" if delta > 0 else "") + String.num(delta, 2).trim_suffix(".0")
	result.tooltip_text = "複製時の値からの差（%s）" % String.num(float(before), 2)
	result.modulate = Color("#9fd9c2") if delta > 0 else Color("#efb8a6") if delta < 0 else Color("#abb6c3")


# 既存の動きと同じ形式を確かめてから、兵種共通の動きに指定する。
func _choose_motion(unit: Dictionary) -> void:
	if not _can_edit():
		return
	var dialog := FileDialog.new()
	dialog.title = "兵種の動きのファイルを選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; ボーン・動き"])
	var motion := String(unit.get("motion", ""))
	if not motion.is_empty():
		dialog.current_dir = ProjectSettings.globalize_path(motion).get_base_dir()
	dialog.file_selected.connect(func(path: String):
		if MotionRig.load_file(path).is_empty():
			_notice.text = "「ボーン・動き」で保存したJSONを選んでください。"
		else:
			unit.motion = ProjectSettings.localize_path(path)
			_notice.text = "兵種に動きを付けました。"
			edited.emit()
			_rebuild_fields()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


func _clear_motion(unit: Dictionary) -> void:
	if _can_edit() and unit.erase("motion"):
		edited.emit()
		_rebuild_fields()
		_notice.text = "兵種の画像で表示します。"


# 兵種名を見せ、重複した名前だけIDを添える。
func _names() -> Dictionary:
	var names := {}
	for id: String in _catalog:
		var unit_name := String(_unit_for(id).get("name", id)).strip_edges()
		names[id] = unit_name if not unit_name.is_empty() else id
	return _disambiguate(names)


func _refresh_lists(keep_editing := false) -> void:
	_refresh_units(keep_editing)
	_refresh_people()


func _filter_units() -> void:
	var was_visible := _unit_selected()
	_refresh_units()
	if was_visible != (_unit_selected()):
		_rebuild_fields()


func _refresh_units(keep_editing := false) -> void:
	var query := _unit_search.text.strip_edges()
	var custom: Dictionary = scenario.get("unit_defs", {})
	var visible := {}
	var names := _names()
	for id: String in names:
		var matches_scope := _unit_scope.selected == 0 or custom.has(id) == (_unit_scope.selected == 1)
		if matches_scope and ((keep_editing and id == _unit_id) or _matches(id, names[id], query)):
			visible[id] = names[id]
	_defs.clear()
	var ordered := _ordered(visible)
	for id: String in ordered:
		var row := _defs.add_item(ordered[id])
		_defs.set_item_metadata(row, id)
		if id == _unit_id:
			_defs.select(row)
			_defs.ensure_current_is_visible.call_deferred()
	_unit_results.visible = visible.is_empty()


func _refresh_people() -> void:
	var query := _person_search.text.strip_edges()
	var names := {}
	for person: Dictionary in scenario.get("persons", []):
		var person_name := String(person.get("name", person.id)).strip_edges()
		names[person.id] = person_name if not person_name.is_empty() else person.id
	_disambiguate(names)
	var visible := {}
	for id: String in names:
		if _matches(id, names[id], query):
			visible[id] = names[id]
	_set_items(_people, _ordered(visible), _person_id)
	_people.disabled = visible.is_empty()
	_people_results.visible = visible.is_empty()
	_refresh_assignments()


func _matches(id: String, label: String, query: String) -> bool:
	return query.is_empty() or id.containsn(query) or label.containsn(query)


func _disambiguate(names: Dictionary) -> Dictionary:
	var counts := {}
	for label: String in names.values():
		counts[label] = int(counts.get(label, 0)) + 1
	for id: String in names:
		if counts[names[id]] > 1:
			names[id] = "%s（%s）" % [names[id], id]
	return names


func _ordered(names: Dictionary) -> Dictionary:
	if not _sort_names.button_pressed:
		return names
	var ids := names.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var diff := String(names[a]).naturalnocasecmp_to(names[b])
		return diff < 0 if diff != 0 else a < b)
	var ordered := {}
	for id: String in ids:
		ordered[id] = names[id]
	return ordered


# 一人ずつ、現在の隊長と配下の指定を保ったまま列挙する。
func _refresh_assignments() -> void:
	var person := _person()
	if not person.is_empty():
		_person_id = String(person.id)
	var names := _ordered(_names())
	_set_items(_leader, names, String(person.get("leader", "")))
	_set_items(_troop, names, String(person.get("troop", "")))
	_leader.disabled = person.is_empty()
	_troop.disabled = person.is_empty()
	_refresh_formation(person)
	_update_delete()


func _assign(index: int, role: String, picker: OptionButton) -> void:
	var person := _person()
	if person.is_empty():
		return
	person[role] = String(picker.get_item_metadata(index))
	edited.emit()
	_refresh_formation(person)
	_update_delete()
	_notice.text = "配属を変更しました。"


# 兵種の編集とは別に、選んだ人材の部隊と装備込みの値を表示する。
func _build_formation(parent: Container) -> void:
	_formation = VBoxContainer.new()
	_formation.name = &"RosterFormation"
	parent.add_child(_formation)
	_formation.add_child(HSeparator.new())
	_label(_formation, "配属した部隊").add_theme_font_size_override("font_size", 18)
	_formation_summary = _label(_formation, "")
	_formation_summary.name = &"RosterFormationSummary"
	_formation_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_formation_chips = FormationStrip.new()
	_formation_chips.name = &"RosterFormationChips"
	_formation.add_child(_formation_chips)
	_formation_overrides = _label(_formation, "")
	_formation_overrides.name = &"RosterFormationOverrides"
	_formation_overrides.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var values := GridContainer.new()
	values.columns = 3
	values.add_theme_constant_override("h_separation", 12)
	_formation.add_child(values)
	for heading: String in ["隊長の能力", "兵種の値", "装備込み"]:
		_label(values, heading)
	for stat: Array in FORMATION_STATS:
		_label(values, stat[1])
		var base := _label(values, "")
		base.name = "RosterFormation" + stat[0] + "Base"
		base.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var equipped := _label(values, "")
		equipped.name = "RosterFormation" + stat[0] + "Equipped"
		equipped.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_formation_values[stat[0]] = [base, equipped]


# 戦闘と同じ方法で装備込みの能力を出し、技と動きは作品に書かれた指定を表示する。
func _refresh_formation(person: Dictionary) -> void:
	_formation.visible = not person.is_empty()
	if person.is_empty():
		return
	var leader_id: String = person.get("leader", "")
	var troop_id: String = person.get("troop", "")
	var leader := _stats_view(_unit_for(leader_id))
	var troop := _stats_view(_unit_for(troop_id))
	var leader_name := String(leader.get("name", leader_id))
	var troop_name := String(troop.get("name", troop_id))
	var count := maxi(0, int(person.get("troops", 0)))
	var level := int(person.get("level", 1))
	var gear := Equipment.resolve(person.get("equipment", {}), scenario.get("equipment_defs", {}))
	var equipped := Equipment.apply(leader, gear)
	for stat: Array in FORMATION_STATS:
		var labels: Array = _formation_values[stat[0]]
		var base: float = float(leader.get(stat[0], stat[2]))
		var final_value: float = float(equipped.get(stat[0], stat[2]))
		labels[0].text = "―" if leader.is_empty() else String.num(base, 2).trim_suffix(".0")
		labels[1].text = "―" if leader.is_empty() else String.num(final_value, 2).trim_suffix(".0")
		labels[1].modulate = Color("#abe8ca") if not is_equal_approx(base, final_value) else Color.WHITE

	var faction := _formation_record_name("factions", person.get("faction", ""), "在野")
	var base_name := _formation_record_name("bases", person.get("base", ""), "未配置")
	var roster_line := "隊長　%s Lv%d　／　配下　%s %d人" % [leader_name, level, troop_name, count]
	_formation_summary.text = "所属　%s　／　初期配置　%s\n%s\n移動　隊長 %s　／　配下 %s" % [
		faction, base_name, roster_line, _formation_move(leader), _formation_move(troop)]
	if count >= FORMATION_CHIP_LIMIT:
		_formation_summary.text += "\nチップは先頭%d体を表示" % FORMATION_CHIP_LIMIT
	var visible_troops := mini(count, FORMATION_CHIP_LIMIT - 1)
	var captain_chip := _unit_chips.texture({leader_id: leader}, leader_id, 0)
	var troop_chip := _unit_chips.texture({troop_id: troop}, troop_id, 0) if count > 0 else null
	_formation_chips.setup(captain_chip, troop_chip, String(person.get("name", "")), leader_name, troop_name, level, visible_troops)

	var skill_id: String = person.get("battle_skill", "")
	var skill: Dictionary = scenario.get("battle_skills", {}).get(skill_id, {})
	var skill_label := "兵種の攻撃"
	if not skill_id.is_empty():
		skill_label = "兵種の攻撃（%s が見つからない）" % skill_id if skill.is_empty() else "%s（人材指定）" % skill.get("name", skill_id)
	var default_motion := String(leader.get("motion", ""))
	var motion: String = person.get("leader_motion", "")
	var motion_label := "兵種の画像" if default_motion.is_empty() else "兵種の動き（%s）" % default_motion.get_file()
	if not motion.is_empty():
		motion_label = "%s（人材指定）／ 既定は%s" % [motion.get_file(), motion_label]
	var gear_names := PackedStringArray()
	for item: Dictionary in gear:
		gear_names.append(item.name)
	var gear_label := "装備なし" if gear_names.is_empty() else "装備　" + "、".join(gear_names)
	_formation_overrides.text = "攻撃　%s\n動きの設定　%s\n%s" % [skill_label, motion_label, gear_label]


# 作品内の表示名を使い、参照先が残っていない場合はそのIDを表示する。
func _formation_record_name(group: String, id: String, empty_label: String) -> String:
	for record: Dictionary in scenario.get(group, []):
		if record.id == id:
			return String(record.get("name", id))
	return empty_label if id.is_empty() else id


# 戦場で使う移動の種類の名前を表示する。
func _formation_move(unit: Dictionary) -> String:
	var id: String = unit.get("move", "foot")
	return "―" if unit.is_empty() else String(_move_types.get(id, {}).get("name", id))


func _person() -> Dictionary:
	if _people.selected < 0:
		return {}
	var id: String = _people.get_item_metadata(_people.selected)
	for person: Dictionary in scenario.get("persons", []):
		if person.id == id:
			return person
	return {}


func _can_edit() -> bool:
	return scenario.get("unit_defs", {}).has(_unit_id)


# 表示用に、原作と同じ名前の能力も計算で使う名前にそろえた兵種（元の辞書は書き換えない）。
func _stats_view(unit: Dictionary) -> Dictionary:
	return UnitStats.unit_def(unit, UnitStats.vt_combat(scenario))


func _unit_for(id: String) -> Dictionary:
	return scenario.get("unit_defs", {}).get(id, _catalog.get(id, {}))


func _record() -> Dictionary:
	return _unit_for(_unit_id)


# 隊長・配下や召喚の参照が一つでもあれば削除できない。
func _in_use(id: String) -> String:
	for person: Dictionary in scenario.get("persons", []):
		if person.get("leader") == id or person.get("troop") == id:
			return "「%s」に配属されています。" % String(person.get("name", person.id))
	var skills: Dictionary = scenario.get("battle_skills", {})
	for skill: Dictionary in skills.values():
		if skill.get("kind") == "summon_wave" and skill.get("unit") == id:
			return "「%s」の召喚先です。" % String(skill.get("name", "召喚"))
	return ""


func _update_delete() -> void:
	var reason := ""
	if _unit_selected():
		reason = _in_use(_unit_id) if _can_edit() else "内蔵の兵種は複製して編集します。"
	_delete_button.disabled = not _unit_selected() or not reason.is_empty()
	_delete_button.tooltip_text = reason if _unit_selected() else "一覧から兵種を選んでください。"
	_remove_reason.text = reason
	_remove_reason.visible = not reason.is_empty()


func _request_delete() -> void:
	if not _unit_selected() or not _can_edit() or not _in_use(_unit_id).is_empty():
		return
	var id := _unit_id
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "兵種「%s」をこの作品から削除しますか？" % _record().name
	dialog.confirmed.connect(func():
		if _in_use(id).is_empty() and scenario.unit_defs.erase(id):
			_catalog.erase(id)
			_unit_id = String(_catalog.keys()[0]) if not _catalog.is_empty() else ""
			edited.emit()
			_refresh_lists()
			_rebuild_fields()
			_notice.text = "作品の兵種を削除しました。"
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Container, text: String, node_name: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _picker(parent: Container, text: String, node_name: StringName) -> OptionButton:
	_label(parent, text)
	var picker := OptionButton.new()
	picker.name = node_name
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(picker)
	return picker


func _search_field(parent: Container, node_name: StringName, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = node_name
	field.placeholder_text = hint
	field.clear_button_enabled = true
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


# 名前と保存されるIDを分け、存在しない値を選んだ状態に見せない。
func _set_items(picker: OptionButton, names: Dictionary, current: String) -> void:
	picker.clear()
	var selected := -1
	for id: String in names:
		picker.add_item(names[id])
		var index := picker.item_count - 1
		picker.set_item_metadata(index, id)
		if id == current:
			selected = index
	picker.select(selected)
