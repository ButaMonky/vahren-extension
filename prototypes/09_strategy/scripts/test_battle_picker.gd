# テスト戦闘の編成画面。戦場のファイル（data/stage_*.json）の兵種から、味方と敵の部隊を自由に作って戦闘を始める。
#   ・部隊の数・部下の数に上限は付けない。隊長と部下の組み合わせも自由（作品の決まりは見ない）。
#   ・隊長の技（leader_skill など）は、戦場のファイルにある「同じ隊長の部隊」から写す（ひな形）。無ければ兵種のまま。
#   ・一覧で選んだ兵種は、右の情報パネル（unit_profile_panel.gd）に出す。
#   ・戦闘は Bridge.test_battle に渡して main.tscn を開く。戦闘中の [Backspace] でこの画面に戻る。
#   ・最後の編成は user://test_battle_picker.json に覚えておく（作品のデータには入れない）。
#   ・data/test_units.json の兵種（かかしなど）は、どの戦場でも一覧に足す。
#   起動：--path prototypes/09_strategy res://scenes/test_battle_picker.tscn -- stage=small（省略時は stage.json）
extends Control

const Loader := preload("res://scripts/data_loader.gd")
const UnitProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const SquadBuilder := preload("res://scripts/test_battle_squads.gd")
const SELF_SCENE := "res://scenes/test_battle_picker.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const REMEMBER := "user://test_battle_picker.json"
const TEST_UNITS := "res://data/test_units.json"   # どの戦場でも一覧に足すテスト用の兵種（かかしなど）
const TEAM_TITLES := ["味方（青）", "敵（赤）"]

var stage_file := "stage.json"
var stage := {}            # 読み込んだ戦場（部隊はひな形として使う）
var units := {}            # 兵種の定義（unit_defs）
var attributes := {}
var rules := {}
# 編成：teams[陣営] = [{"leader": 兵種, "troops": [{"type": 兵種, "count": 人数}]}]
var teams: Array = [[], []]

# 読んだ戦場を覚えておく（#2084）。戦闘から [Backspace] で戻ったとき、大きな戦場のファイルを読み直さない。
#   ファイルの更新時刻が変わっていたら読み直す。static なので場面を替えても残る。
static var _cache := {}   # {"file", "time", "stage", "units", "attributes"}

var _font: Font
var _stage_pick := OptionButton.new()
var _search := LineEdit.new()
var _list := ItemList.new()
var _ids: Array[String] = []
var _profile := UnitProfilePanel.new()
var _trees: Array[Tree] = []
var _count := SpinBox.new()
var _status := Label.new()


func _ready() -> void:
	_font = SystemFont.new()
	(_font as SystemFont).font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	theme = Theme.new()
	theme.default_font = _font
	theme.default_font_size = 16
	for a in OS.get_cmdline_user_args():
		if a.begins_with("stage="):
			stage_file = "stage_%s.json" % a.substr(6)
	var saved := _load_remembered()
	if not Bridge.test_battle.get("setup", {}).is_empty():
		saved = Bridge.test_battle.setup
	if saved.get("stage_file") is String and FileAccess.file_exists("res://data/" + String(saved.stage_file)):
		stage_file = saved.stage_file
	_build()
	_load_stage(stage_file)
	if saved.get("teams") is Array and saved.get("stage_file") == stage_file:
		teams = SquadBuilder.clean_teams(saved.teams, units)
	_refresh_teams()


func _build() -> void:
	var base := ColorRect.new()
	base.color = Color("#111c25")
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(base)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var rows := VBoxContainer.new()
	margin.add_child(rows)
	# 上の帯：戦場のファイル・人数・戦闘開始
	var top := HBoxContainer.new()
	rows.add_child(top)
	top.add_child(_text("テスト戦闘の編成　戦場のファイル："))
	for file in _stage_files():
		_stage_pick.add_item(file)
	_stage_pick.item_selected.connect(func(i: int) -> void:
		_load_stage(_stage_pick.get_item_text(i))
		teams = [[], []]
		_refresh_teams())
	top.add_child(_stage_pick)
	top.add_child(_text("　足す人数："))
	_count.min_value = 1
	_count.max_value = 9999
	_count.value = 1
	top.add_child(_count)
	var start := Button.new()
	start.text = "戦闘開始"
	start.pressed.connect(_start_battle)
	top.add_child(start)
	top.add_child(_status)
	# 下：兵種の一覧 | 情報パネル | 味方 | 敵
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	cols.add_child(left)
	_search.placeholder_text = "名前・ID で絞り込む"
	_search.text_changed.connect(func(_t: String) -> void: _refresh_list())
	left.add_child(_search)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_show_selected)
	left.add_child(_list)
	_profile.set_font(_font)
	_profile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_child(_profile)
	for team in 2:
		cols.add_child(_team_column(team))


func _team_column(team: int) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_text(TEAM_TITLES[team]))
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	for row: Array in [["隊長で部隊を足す", _add_squad], ["部下を足す", _add_troop], ["外す", _remove_row]]:
		var b := Button.new()
		b.text = row[0]
		var action: Callable = row[1]
		b.pressed.connect(func() -> void: action.call(team))
		buttons.add_child(b)
	var tree := Tree.new()
	tree.hide_root = true
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.item_selected.connect(func() -> void: _show_tree_unit(team))
	box.add_child(tree)
	_trees.append(tree)
	return box


func _text(t: String) -> Label:
	var label := Label.new()
	label.text = t
	return label


func _stage_files() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at("res://data"):
		if f.begins_with("stage") and f.ends_with(".json"):
			out.append(f)
	out.sort()
	return out


func _load_stage(file: String) -> void:
	stage_file = file
	for i in _stage_pick.item_count:
		if _stage_pick.get_item_text(i) == file:
			_stage_pick.select(i)
	var path := "res://data/" + file
	var time := FileAccess.get_modified_time(path)
	if _cache.get("file") == file and _cache.get("time") == time:
		stage = _cache.stage
		units = _cache.units
		attributes = _cache.attributes
	else:
		var loaded: Variant = Loader.load_json(path)
		stage = loaded if loaded is Dictionary else {}
		if not stage.is_empty():
			var extra: Variant = Loader.load_json(TEST_UNITS)
			stage = SquadBuilder.with_test_units(stage, extra.get("units", {}) if extra is Dictionary and extra.get("units") is Dictionary else {})
		units = Loader.units_for(stage) if not stage.is_empty() else {}
		var attrs: Variant = stage.get("_attributes")
		attributes = attrs if attrs is Dictionary else Loader.UnitStats.load_attributes()
		_cache = {"file": file, "time": time, "stage": stage, "units": units, "attributes": attributes} if not stage.is_empty() else {}
	var r: Variant = Loader.load_json("res://data/rules.json")
	rules = r if r is Dictionary else {}
	_profile.face_colorkey = stage.get("face_colorkey")
	_status.text = "　兵種 %d" % units.size() if not stage.is_empty() else "　読めませんでした：" + file
	_refresh_list()


func _refresh_list() -> void:
	_list.clear()
	_ids.clear()
	var needle := _search.text.strip_edges().to_lower()
	var ids: Array = units.keys()
	ids.sort()
	for id: String in ids:
		var name := String((units[id] as Dictionary).get("name", id))
		if not needle.is_empty() and not (needle in name.to_lower() or needle in id.to_lower()):
			continue
		_list.add_item("%s　（%s）" % [name, id])
		_ids.append(id)


func _selected_unit() -> String:
	var picked := _list.get_selected_items()
	return _ids[picked[0]] if not picked.is_empty() and picked[0] < _ids.size() else ""


func _show_selected(_index: int) -> void:
	var id := _selected_unit()
	if units.has(id):
		_profile.show_unit(units[id], attributes, rules)


func _show_tree_unit(team: int) -> void:
	var item := _trees[team].get_selected()
	if item != null and units.has(String(item.get_metadata(0)[2])):
		_profile.show_unit(units[String(item.get_metadata(0)[2])], attributes, rules)


func _add_squad(team: int) -> void:
	var id := _selected_unit()
	if id.is_empty():
		_status.text = "　左の一覧で兵種を選んでください"
		return
	(teams[team] as Array).append({"leader": id, "troops": []})
	_refresh_teams()


# 選んでいる部隊（無ければ最後の部隊）に、一覧で選んだ兵種を足す人数だけ足す。
func _add_troop(team: int) -> void:
	var id := _selected_unit()
	var squads: Array = teams[team]
	if id.is_empty() or squads.is_empty():
		_status.text = "　先に部隊を足し、左の一覧で部下の兵種を選んでください"
		return
	var at := squads.size() - 1
	var item := _trees[team].get_selected()
	if item != null:
		at = int(item.get_metadata(0)[0])
	SquadBuilder.add_troop(squads[at], id, int(_count.value))
	_refresh_teams()


func _remove_row(team: int) -> void:
	var item := _trees[team].get_selected()
	if item == null:
		return
	var meta: Array = item.get_metadata(0)
	var squads: Array = teams[team]
	if int(meta[1]) < 0:
		squads.remove_at(int(meta[0]))
	else:
		(squads[int(meta[0])].troops as Array).remove_at(int(meta[1]))
	_refresh_teams()


func _refresh_teams() -> void:
	for team in 2:
		var tree := _trees[team]
		tree.clear()
		var root := tree.create_item()
		var squads: Array = teams[team]
		for s in squads.size():
			var squad: Dictionary = squads[s]
			var row := tree.create_item(root)
			row.set_text(0, "隊長：" + _name_of(String(squad.leader)))
			row.set_metadata(0, [s, -1, String(squad.leader)])
			var troops: Array = squad.troops
			for t in troops.size():
				var sub := tree.create_item(row)
				sub.set_text(0, "%s ×%d" % [_name_of(String(troops[t].type)), int(troops[t].count)])
				sub.set_metadata(0, [s, t, String(troops[t].type)])


func _name_of(id: String) -> String:
	return String((units.get(id, {}) as Dictionary).get("name", id))


func _start_battle() -> void:
	if (teams[0] as Array).is_empty() or (teams[1] as Array).is_empty():
		_status.text = "　味方と敵に1部隊ずつ以上足してください"
		return
	var battle := SquadBuilder.battle_stage(stage, teams)
	var setup := {"stage_file": stage_file, "teams": teams.duplicate(true)}
	var file := FileAccess.open(REMEMBER, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(setup))
		file.close()
	Bridge.test_battle = {"stage": battle, "picker": SELF_SCENE, "setup": setup}
	get_tree().change_scene_to_file(BATTLE_SCENE)


func _load_remembered() -> Dictionary:
	if not FileAccess.file_exists(REMEMBER):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(REMEMBER))
	return data if data is Dictionary else {}
