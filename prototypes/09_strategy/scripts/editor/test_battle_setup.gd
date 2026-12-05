# 編集中の地図で一時的な編成を試す。設定は地図にもセーブにも入れない。
extends ConfirmationDialog

const Loader := preload("res://scripts/data_loader.gd")
const Deploy := preload("res://scripts/deploy.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const UnitChip := preload("res://scripts/formation_unit_chip.gd")
const DIR_NAMES := {"west": "西", "east": "東", "north": "北", "south": "南"}

var map
var units: Dictionary
var launch: Callable
var edit_deployment: Callable
var work := {}

var _work_status: Label
var _leader_heading: Label
var _direction: OptionButton
var _teams: Array[Dictionary] = []
var _totals: Label
var _status: Label
var _zone_note: Label
var _edit_zone_button: Button
var _placement_preview: DeploymentPreview
var _capacities := {}
var _extra_box: VBoxContainer
var _extras: Array[Dictionary] = []
var _add_buttons: Array[Button] = []
var _unit_chips := UnitChip.new()

# 前回の編成を覚えておく場所（地図には入れない）。
const REMEMBER := "user://test_battle_setup.cfg"


# 地図の色は窓を開いたときに一度だけ縮小して取り、編成を変えたときは点だけを描き直す。
class DeploymentPreview extends Control:
	const TEAM_COLORS := [Color("#77b8ff"), Color("#ff8073")]
	var markers: Array[Dictionary] = []
	var _map_size := Vector2.ONE
	var _terrain: ImageTexture

	func setup(battle_map) -> void:
		_map_size = Vector2(battle_map.width, battle_map.height)
		var scale := minf(128.0 / _map_size.x, 96.0 / _map_size.y)
		var pixels := Vector2i(_map_size * minf(scale, 1.0)).max(Vector2i.ONE)
		var image := Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGB8)
		for y in pixels.y:
			for x in pixels.x:
				var cell := Vector2i((Vector2(x, y) + Vector2(0.5, 0.5)) * _map_size / Vector2(pixels))
				var color := Color("#1b2228")
				if not battle_map.is_void(cell):
					color = Color(String(battle_map.terrain_def(cell).get("color", "#68766b"))).darkened(0.32)
				image.set_pixel(x, y, color)
		_terrain = ImageTexture.create_from_image(image)

	func update_squads(squads: Array) -> void:
		markers.clear()
		for squad: Dictionary in squads:
			if squad.has("x"):
				markers.append({"team": int(squad.team), "at": Vector2(float(squad.x), float(squad.y))})
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#171b20"))
		var available := (size - Vector2(12, 12)) / _map_size
		var factor := minf(available.x, available.y)
		var extent := _map_size * factor
		var bounds := Rect2((size - extent) * 0.5, extent)
		if _terrain != null:
			draw_texture_rect(_terrain, bounds, false)
		draw_rect(bounds, Color("#69727c"), false)
		for marker: Dictionary in markers:
			var point: Vector2 = bounds.position + marker.at * factor
			draw_circle(point, 5.0, Color("#15191e"), true, -1.0, true)
			draw_circle(point, 3.5, TEAM_COLORS[marker.team], true, -1.0, true)


func _ready() -> void:
	title = "試験戦闘の編成"
	dialog_hide_on_ok = false
	ok_button_text = "試験戦闘を開始"
	cancel_button_text = "キャンセル"
	exclusive = true
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 650
	box.add_theme_constant_override("separation", 10)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 18)
	add_child(layout)
	layout.add_child(box)
	var preview_column := VBoxContainer.new()
	layout.add_child(preview_column)
	preview_column.add_child(_label("配置の下見（真上）"))
	_placement_preview = DeploymentPreview.new()
	_placement_preview.name = "TrialPlacementPreview"
	_placement_preview.custom_minimum_size = Vector2(176, 132)
	_placement_preview.tooltip_text = "各部隊の先頭の位置。青が攻め、赤が守りです。"
	if map != null:
		_placement_preview.setup(map)
	preview_column.add_child(_placement_preview)
	preview_column.add_child(_label("青：攻め　赤：守り"))
	_edit_zone_button = Button.new()
	_edit_zone_button.name = "TrialEditDeployment"
	_edit_zone_button.text = "配置区域を引く"
	_edit_zone_button.pressed.connect(_go_to_deployment_tool)
	preview_column.add_child(_edit_zone_button)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	heading.add_child(_label("攻めの方角"))
	_direction = OptionButton.new()
	_direction.name = "TrialAttackDirection"
	# 攻め側の配置区域がある方角を先に並べ、「（区域あり）」と書く（#835）。
	var zoned := attack_zone_dirs()
	var ordered: Array = Loader.TEST_BATTLE_DIRECTIONS.filter(func(id: String) -> bool: return id in zoned)
	ordered += Loader.TEST_BATTLE_DIRECTIONS.filter(func(id: String) -> bool: return id not in zoned)
	for id: String in ordered:
		_direction.add_item(DIR_NAMES[id] + ("（区域あり）" if id in zoned else ""))
		_direction.set_item_metadata(_direction.item_count - 1, id)
	heading.add_child(_direction)
	_direction.item_selected.connect(_choice_changed)
	var work_gap := Control.new()
	work_gap.custom_minimum_size.x = 12
	heading.add_child(work_gap)
	var choose_work := Button.new()
	choose_work.name = "TrialChooseWork"
	choose_work.text = "作品を選ぶ…"
	choose_work.pressed.connect(_choose_work)
	heading.add_child(choose_work)
	_work_status = _label("作品未選択（兵種で編成）")
	_work_status.name = "TrialWorkStatus"
	_work_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_work_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(_work_status)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_leader_heading = _label("隊長の兵種")
	_leader_heading.name = "TrialLeaderHeading"
	grid.add_child(_label("陣営"))
	grid.add_child(_leader_heading)
	grid.add_child(_label("兵の兵種"))
	grid.add_child(_label("兵数（隊長を除く）"))
	_add_team(grid, "攻め", "TrialAttack", 0)
	_add_team(grid, "守り", "TrialDefend", 1)
	_extra_box = VBoxContainer.new()
	_extra_box.name = "TrialExtraSquads"
	box.add_child(_extra_box)
	var adders := HBoxContainer.new()
	box.add_child(adders)
	for team in 2:
		var add := Button.new()
		add.name = "TrialAddAttack" if team == 0 else "TrialAddDefend"
		add.text = "＋ 攻めの部隊を足す" if team == 0 else "＋ 守りの部隊を足す"
		add.tooltip_text = "試験戦闘にだけ使う部隊を増やします（%d部隊まで）。" % Loader.TEST_BATTLE_MAX_EXTRA
		add.pressed.connect(func(): add_squad(team))
		adders.add_child(add)
		_add_buttons.append(add)
	_totals = _label("")
	_totals.name = "TrialRosterTotals"
	box.add_child(_totals)
	_zone_note = _label("")
	_zone_note.name = "TrialZoneNote"
	_zone_note.add_theme_color_override("font_color", Color("#ffd27a"))
	_zone_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_zone_note.custom_minimum_size.x = 540
	box.add_child(_zone_note)
	_status = _label("")
	_status.name = "TrialRosterStatus"
	_status.custom_minimum_size = Vector2(540, 42)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	confirmed.connect(_start)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	_restore()
	_prefer_zoned_direction()
	_refresh()


# 地図の攻め側の配置区域がある方角（「どの方角でも」の区域があれば全部）。
func attack_zone_dirs() -> Array:
	var dirs := []
	if map != null:
		for dir: String in Loader.TEST_BATTLE_DIRECTIONS:
			if not Deploy.deploy_items_for(map, 0, {"role": "attack", "dir": dir}).is_empty():
				dirs.append(dir)
	return dirs


func has_defend_zone() -> bool:
	return map != null and not Deploy.deploy_items_for(map, 1, {"role": "defend"}).is_empty()

# 選んでいる方角に区域が無く、ほかの方角にあるなら、区域のある方角にする（前回の方角に区域があればそのまま）。
func _prefer_zoned_direction() -> void:
	var zoned := attack_zone_dirs()
	if zoned.is_empty() or _selected(_direction) in zoned:
		return
	_pick(_direction, String(zoned[0]))


# 配置区域が無い役割を知らせる。
func zone_notice() -> String:
	var lines: Array[String] = []
	var dir := _selected(_direction)
	if dir not in attack_zone_dirs():
		lines.append("この地図に%sの攻め側の配置区域がありません（攻め側は地図の%sの端に並びます）。" % [DIR_NAMES.get(dir, dir), DIR_NAMES.get(dir, dir)])
	if not has_defend_zone():
		lines.append("この地図に守り側の配置区域がありません（守り側は地図の真ん中に並びます）。")
	return "\n".join(lines)


# 編集中の地図を開いたまま、足りない側の区域を引く道具へ移る。
func _go_to_deployment_tool() -> void:
	if not edit_deployment.is_valid():
		return
	var dir := _selected(_direction)
	var role := "defend" if dir in attack_zone_dirs() else "attack"
	hide()
	edit_deployment.call(role, dir)
	queue_free()


func _label(caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	return label


# 先頭の2部隊も、追加部隊と同じ選択肢を使う。
func _add_team(grid: GridContainer, side: String, prefix: String, team: int) -> void:
	grid.add_child(_label(side))
	var leader := _unit_choice(prefix + "Leader", team)
	var troop := _unit_choice(prefix + "Troop", team)
	var count := SpinBox.new()
	count.name = prefix + "Count"
	count.max_value = Loader.TEST_BATTLE_MAX_TROOPS
	count.step = 1
	count.value = 3
	count.value_changed.connect(_number_changed)
	var entry := {"team": team, "leader": leader, "troop": troop, "count": count}
	grid.add_child(_leader_controls(entry, prefix))
	grid.add_child(troop)
	grid.add_child(count)
	_teams.append(entry)


# 候補に付けた絵は、選択後もボタンに表示される。
func _unit_choice(node_name: String, team: int) -> OptionButton:
	var choice := OptionButton.new()
	choice.name = node_name
	choice.fit_to_longest_item = false
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.custom_minimum_size.x = 190
	choice.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fill_units(choice, team)
	choice.item_selected.connect(_choice_changed)
	return choice


func _fill_units(choice: OptionButton, team: int) -> void:
	var previous := _selected(choice)
	choice.clear()
	for id: String in units:
		var index := choice.item_count
		choice.add_item(String(units[id].get("name", id)))
		var icon := _unit_chips.texture(units, id, team)
		if icon != null:
			choice.set_item_icon(index, icon)
		choice.set_item_metadata(index, id)
		if id == "soldier":
			choice.select(index)
	_pick(choice, previous)


func _leader_controls(entry: Dictionary, prefix: String) -> HBoxContainer:
	var box := HBoxContainer.new()
	var mode := OptionButton.new()
	mode.name = prefix + "LeaderMode"
	mode.add_item("兵種")
	mode.add_item("人材")
	mode.tooltip_text = "作品を選ぶと、その作品の人材を隊長にできます。"
	box.add_child(mode)
	box.add_child(entry.leader)
	var person := OptionButton.new()
	person.name = prefix + "Person"
	person.fit_to_longest_item = false
	person.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	person.custom_minimum_size.x = entry.leader.custom_minimum_size.x
	person.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(person)
	entry["mode"] = mode
	entry["person"] = person
	mode.item_selected.connect(func(_index: int):
		_sync_leader_mode(entry)
		if mode.selected == 1:
			_use_person(entry)
		_refresh())
	person.item_selected.connect(func(_index: int):
		_use_person(entry)
		_refresh())
	_fill_people(entry)
	return box


func _choose_work() -> void:
	var picker := FileDialog.new()
	picker.name = "TrialWorkPicker"
	picker.title = "試験戦闘で使う作品を開く"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.json ; 作品のJSON"])
	picker.file_selected.connect(func(path: String):
		_open_work(path)
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered_ratio(0.75)


func _open_work(path: String) -> void:
	var document := Document.new()
	if document.open(path) != OK:
		_work_status.text = "作品を開けません：" + document.problem
		_work_status.tooltip_text = _work_status.text
		if not work.is_empty():
			_work_status.text += "（選択中の作品は変更していません）"
		return
	work = Loader.test_battle_work(document.data)
	units = Loader.units_for(work)
	var count: int = work.get("persons", []).size()
	_leader_heading.text = "隊長（兵種・人材）" if count > 0 else "隊長の兵種"
	_work_status.text = "%s（人材 %d人）" % [document.data.get("name", path.get_file()), count]
	_work_status.tooltip_text = path
	for entry: Dictionary in _teams + _extras:
		_fill_units(entry.leader, entry.team)
		_fill_units(entry.troop, entry.team)
		_fill_people(entry)
	_refresh()


func _fill_people(entry: Dictionary) -> void:
	var choice: OptionButton = entry.person
	choice.clear()
	for person: Dictionary in work.get("persons", []):
		if not units.has(person.get("leader", "")):
			continue
		var index := choice.item_count
		choice.add_item("%s（Lv %d）" % [person.get("name", person.id), person.get("level", 1)])
		var icon := _unit_chips.texture(units, person.leader, entry.team)
		if icon != null:
			choice.set_item_icon(index, icon)
		choice.set_item_metadata(index, person.id)
	entry.mode.select(0)
	entry.mode.set_item_disabled(1, choice.item_count == 0)
	_sync_leader_mode(entry)


func _sync_leader_mode(entry: Dictionary) -> void:
	entry.leader.visible = entry.mode.selected == 0
	entry.person.visible = entry.mode.selected == 1


func _use_person(entry: Dictionary) -> void:
	for person: Dictionary in work.get("persons", []):
		if person.id == _selected(entry.person):
			_pick(entry.troop, String(person.get("troop", "")))
			entry.count.set_value_no_signal(clampi(int(person.get("troops", 0)), 0, Loader.TEST_BATTLE_MAX_TROOPS))
			return


func _selected(choice: OptionButton) -> String:
	return String(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else ""


func _setup(include_people := true) -> Dictionary:
	var teams: Array[Dictionary] = []
	for row in _teams:
		teams.append(_row_setup(row, include_people))
	var setup := {"attack_dir": _selected(_direction), "teams": teams}
	if not _extras.is_empty():
		var extra: Array[Dictionary] = []
		for row in _extras:
			var entry := _row_setup(row, include_people)
			entry["team"] = row.team
			extra.append(entry)
		setup.extra_squads = extra
	return setup


func _row_setup(row: Dictionary, include_people: bool) -> Dictionary:
	var entry := {"leader": _selected(row.leader), "troop": _selected(row.troop), "count": int(row.count.value)}
	if include_people and row.mode.selected == 1:
		entry["leader_person"] = _selected(row.person)
	return entry


# 部隊の行を足す。消すときは行の「×」。
func add_squad(team: int, leader := "", troop := "", count := 3) -> void:
	if _extras.size() >= Loader.TEST_BATTLE_MAX_EXTRA:
		return
	var row := HBoxContainer.new()
	row.name = "TrialExtra%d" % _extras.size()
	var side := Label.new()
	side.text = "攻め" if team == 0 else "守り"
	side.custom_minimum_size.x = 40
	row.add_child(side)
	var leader_choice := _unit_choice("Leader", team)
	var troop_choice := _unit_choice("Troop", team)
	_pick(leader_choice, leader)
	_pick(troop_choice, troop)
	var amount := SpinBox.new()
	amount.name = "Count"
	amount.max_value = Loader.TEST_BATTLE_MAX_TROOPS
	amount.step = 1
	amount.value = count
	amount.value_changed.connect(_number_changed)
	var entry := {"team": team, "leader": leader_choice, "troop": troop_choice, "count": amount, "row": row}
	row.add_child(_leader_controls(entry, ""))
	row.add_child(troop_choice)
	row.add_child(amount)
	var remove := Button.new()
	remove.name = "Remove"
	remove.text = "×"
	remove.tooltip_text = "この部隊を外します"
	remove.pressed.connect(func():
		_extras.erase(entry)
		row.queue_free()
		_refresh())
	row.add_child(remove)
	_extra_box.add_child(row)
	_extras.append(entry)
	_refresh()


func _pick(choice: OptionButton, id: String) -> void:
	for i in choice.item_count:
		if choice.get_item_metadata(i) == id:
			choice.select(i)
			return


func _remember(setup: Dictionary) -> void:
	var stored := ConfigFile.new()
	stored.set_value("last", "setup", setup)
	stored.save(REMEMBER)


# 前回の編成に戻す。使えない兵種が混ざっていたら、その部分は既定のままにする。
func _restore() -> void:
	var stored := ConfigFile.new()
	if stored.load(REMEMBER) != OK:
		return
	var last: Variant = stored.get_value("last", "setup", {})
	if not last is Dictionary:
		return
	_pick(_direction, String(last.get("attack_dir", "")))
	var teams: Variant = last.get("teams", [])
	if teams is Array:
		for i in mini(teams.size(), _teams.size()):
			var row: Variant = teams[i]
			if row is Dictionary:
				_pick(_teams[i].leader, String(row.get("leader", "")))
				_pick(_teams[i].troop, String(row.get("troop", "")))
				_teams[i].count.set_value_no_signal(clampi(int(row.get("count", 3)), 0, Loader.TEST_BATTLE_MAX_TROOPS))
	var extra: Variant = last.get("extra_squads", [])
	if extra is Array:
		for row: Variant in extra:
			if row is Dictionary and int(row.get("team", -1)) in [0, 1]:
				add_squad(int(row.team), String(row.get("leader", "")), String(row.get("troop", "")),
					clampi(int(row.get("count", 3)), 0, Loader.TEST_BATTLE_MAX_TROOPS))


func _choice_changed(_index: int) -> void:
	_refresh()


func _number_changed(_amount: float) -> void:
	_refresh()


func _refresh() -> void:
	var setup := _setup()
	var people := _people(setup)
	var attack: int = people[0]
	var defend: int = people[1]
	for button in _add_buttons:
		button.disabled = _extras.size() >= Loader.TEST_BATTLE_MAX_EXTRA
	_totals.text = "攻め %d人　守り %d人　合計 %d人（隊長込み）" % [attack, defend, attack + defend]
	_zone_note.text = zone_notice()
	_zone_note.visible = not _zone_note.text.is_empty()
	_edit_zone_button.visible = _zone_note.visible and edit_deployment.is_valid()
	var stage := Loader.test_battle_stage(setup, units, work)
	if stage.problem.is_empty():
		Deploy.place_stage(map, stage, units)
	_placement_preview.update_squads(stage.get("squads", []))
	var problem := _problem(setup, stage)
	get_ok_button().disabled = not problem.is_empty()
	_status.text = problem if not problem.is_empty() else "試験戦闘にだけ使う編成です（地図には保存されません）。地図の配置区域を使って開始します。"


# 陣営ごとの人数（隊長込み）。
func _people(setup: Dictionary) -> Array[int]:
	var people: Array[int] = [0, 0]
	for team in setup.teams.size():
		people[team] += int(setup.teams[team].count) + 1
	for row: Dictionary in setup.get("extra_squads", []):
		people[int(row.team)] += int(row.count) + 1
	return people


func _problem(setup: Dictionary, stage: Dictionary) -> String:
	if not stage.problem.is_empty():
		return stage.problem
	var people := _people(setup)
	# 追加の部隊があるときは、通常戦闘と同じ配置の計算で部隊の先頭の位置を出し、重ならないか確かめる。
	if not setup.get("extra_squads", []).is_empty():
		var crowded := _crowded_side(stage)
		if crowded >= 0:
			return "%sの配置区域が狭く、部隊の先頭の位置が重なります。配置区域を広げるか、部隊を減らしてください。" % (
				"攻め" if crowded == 0 else "守り")
	for team in setup.teams.size():
		var needs_ground := false
		for squad: Dictionary in stage.squads:
			if squad.team != team:
				continue
			needs_ground = needs_ground or units[squad.leader].get("move", "foot") != "fly"
			for troop: Dictionary in squad.troops:
				needs_ground = needs_ground or units[troop.type].get("move", "foot") != "fly"
		var capacity := _capacity(team, stage.sides[str(team)], needs_ground)
		var needed: int = people[team]
		if capacity < needed:
			var side := "攻め" if team == 0 else "守り"
			return "%sの配置先に空きが足りません（%d人に対して使えるマスは%d）。配置区域か兵数を調整してください。" % [
				side, needed, capacity]
	return ""


# 下見の配置で、先頭が重なる陣営があればその番号を返す。
func _crowded_side(stage: Dictionary) -> int:
	for team in 2:
		var spots: Array[Vector2] = []
		for squad: Dictionary in stage.squads:
			if int(squad.team) != team or not squad.has("x"):
				continue
			var at := Vector2(float(squad.x), float(squad.y))
			for other in spots:
				if other.distance_to(at) < 0.5:
					return team
			spots.append(at)
	return -1


# 通常戦闘と同じ配置区域を探す。指定数を置ける最低限の足場を数え、編成の上限で探索を打ち切る。
func _capacity(team: int, side: Dictionary, needs_ground: bool) -> int:
	var key := [team, side.get("dir", ""), needs_ground]
	if _capacities.has(key):
		return _capacities[key]
	var usable := {}
	var bounds := Rect2i(0, 0, map.width, map.height)
	var limit := (Loader.TEST_BATTLE_MAX_TROOPS + 1) * (Loader.TEST_BATTLE_MAX_EXTRA + 2)
	for rectangle: Rect2i in Deploy.areas_for(map, team, side):
		var area := bounds.intersection(rectangle)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var cell := Vector2i(x, y)
				if map.is_void(cell) or (needs_ground and not Deploy.walkable(map, cell)):
					continue
				usable[cell] = true
				if usable.size() >= limit:
					_capacities[key] = limit
					return limit
	_capacities[key] = usable.size()
	return usable.size()


func _start() -> void:
	for row in _teams:
		var count: SpinBox = row.count
		if count.get_line_edit().has_focus():
			count.apply()
	_refresh()
	if get_ok_button().disabled:
		return
	if launch.call(_setup()):
		_remember(_setup(false))
		hide()
		queue_free()
	else:
		_status.text = "試験戦闘を起動できませんでした。"
