# 編集中の地図で一時的な編成を試す。設定は地図にもセーブにも入れない。
extends ConfirmationDialog

const Loader := preload("res://scripts/data_loader.gd")
const Deploy := preload("res://scripts/deploy.gd")
const DIR_NAMES := {"west": "西", "east": "東", "north": "北", "south": "南"}

var map
var units: Dictionary
var launch: Callable

var _direction: OptionButton
var _teams: Array[Dictionary] = []
var _totals: Label
var _status: Label
var _capacities := {}


func _ready() -> void:
	title = "試験戦闘の編成"
	dialog_hide_on_ok = false
	ok_button_text = "試験戦闘を開始"
	cancel_button_text = "キャンセル"
	exclusive = true
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 590
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	heading.add_child(_label("攻めの方角"))
	_direction = OptionButton.new()
	_direction.name = "TrialAttackDirection"
	for id in Loader.TEST_BATTLE_DIRECTIONS:
		_direction.add_item(DIR_NAMES[id])
		_direction.set_item_metadata(_direction.item_count - 1, id)
	heading.add_child(_direction)
	_direction.item_selected.connect(_choice_changed)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for caption in ["陣営", "隊長の兵種", "兵の兵種", "兵数（隊長を除く）"]:
		grid.add_child(_label(caption))
	_add_team(grid, "攻め", "TrialAttack")
	_add_team(grid, "守り", "TrialDefend")
	_totals = _label("")
	_totals.name = "TrialRosterTotals"
	box.add_child(_totals)
	_status = _label("")
	_status.name = "TrialRosterStatus"
	_status.custom_minimum_size = Vector2(540, 42)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	confirmed.connect(_start)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	_refresh()


func _label(caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	return label


func _add_team(grid: GridContainer, side: String, prefix: String) -> void:
	grid.add_child(_label(side))
	var leader := _unit_choice(prefix + "Leader")
	var troop := _unit_choice(prefix + "Troop")
	grid.add_child(leader)
	grid.add_child(troop)
	var count := SpinBox.new()
	count.name = prefix + "Count"
	count.max_value = Loader.TEST_BATTLE_MAX_TROOPS
	count.step = 1
	count.value = 3
	grid.add_child(count)
	count.value_changed.connect(_number_changed)
	_teams.append({"leader": leader, "troop": troop, "count": count})


func _unit_choice(node_name: String) -> OptionButton:
	var choice := OptionButton.new()
	choice.name = node_name
	choice.fit_to_longest_item = false
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.custom_minimum_size.x = 135
	for id: String in units:
		var index := choice.item_count
		choice.add_item(String(units[id].get("name", id)))
		choice.set_item_metadata(index, id)
		if id == "soldier":
			choice.select(index)
	choice.item_selected.connect(_choice_changed)
	return choice


func _selected(choice: OptionButton) -> String:
	return String(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else ""


func _setup() -> Dictionary:
	var teams: Array[Dictionary] = []
	for row in _teams:
		teams.append({"leader": _selected(row.leader), "troop": _selected(row.troop), "count": int(row.count.value)})
	return {"attack_dir": _selected(_direction), "teams": teams}


func _choice_changed(_index: int) -> void:
	_refresh()


func _number_changed(_amount: float) -> void:
	_refresh()


func _refresh() -> void:
	var setup := _setup()
	var attack: int = setup.teams[0].count + 1
	var defend: int = setup.teams[1].count + 1
	_totals.text = "攻め %d人　守り %d人　合計 %d人（隊長込み）" % [attack, defend, attack + defend]
	var problem: String = _problem(setup)
	get_ok_button().disabled = not problem.is_empty()
	_status.text = problem if not problem.is_empty() else "試戦にだけ使う編成です。地図の配置区域を使って開始します。"


func _problem(setup: Dictionary) -> String:
	var stage := Loader.test_battle_stage(setup, units)
	if not stage.problem.is_empty():
		return stage.problem
	for team in setup.teams.size():
		var row: Dictionary = setup.teams[team]
		var needs_ground: bool = units[row.leader].get("move", "foot") != "fly" or (
			row.count > 0 and units[row.troop].get("move", "foot") != "fly")
		var capacity := _capacity(team, stage.sides[str(team)], needs_ground)
		var needed: int = row.count + 1
		if capacity < needed:
			var side := "攻め" if team == 0 else "守り"
			return "%sの配置先に空きが足りません（%d人に対して使えるマスは%d）。配置区域か兵数を調整してください。" % [
				side, needed, capacity]
	return ""


# 通常戦闘と同じ配置区域を探す。指定数を置ける最低限の足場を数え、編成の上限で探索を打ち切る。
func _capacity(team: int, side: Dictionary, needs_ground: bool) -> int:
	var key := [team, side.get("dir", ""), needs_ground]
	if _capacities.has(key):
		return _capacities[key]
	var usable := {}
	var bounds := Rect2i(0, 0, map.width, map.height)
	var limit := Loader.TEST_BATTLE_MAX_TROOPS + 1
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
		hide()
		queue_free()
	else:
		_status.text = "試験戦闘を起動できませんでした。"
