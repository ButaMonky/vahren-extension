# テスト戦闘の編成画面。戦場のファイル（data/stage_*.json）の兵種から、味方と敵の部隊を自由に作って戦闘を始める。
#   ・部隊の数・部下の数に上限は付けない。隊長と部下の組み合わせも自由（作品の決まりは見ない）。
#   ・隊長の技（leader_skill など）は、戦場のファイルにある「同じ隊長の部隊」から写す（ひな形）。無ければ兵種のまま。
#   ・一覧で選んだ兵種は、右の情報パネル（unit_profile_panel.gd）に出す。
#   ・戦闘は Bridge.test_battle に渡して main.tscn を開く。戦闘中の [Backspace] でこの画面に戻る。
#   ・最後の編成は user://test_battle_picker.json に覚えておく（作品のデータには入れない）。
#   ・戦闘時間（秒）を上の帯で変えられる（戦闘の stage の time_limit_sec に書く。1〜3600、#2122）。
#   ・味方・敵の欄にも小さいユニット絵を出し、右クリックで「外す」（#2122）。
#   ・data/test_units.json の兵種（かかしなど）は、どの戦場でも一覧に足す。
#   ・速さ（#2116）：戦場のファイルは裏の処理で読み（test_battle_stage_cache.gd）、読み終わるまで画面は先に出す。
#     一覧の小さいユニット絵は、見えている行から少しずつ読む。戦闘の画面（main.tscn）も選んでいる間に裏で読んでおく。
#   起動：--path prototypes/09_strategy res://scenes/test_battle_picker.tscn -- stage=small（省略時は stage.json）
extends Control

const Loader := preload("res://scripts/data_loader.gd")
const StageCache := preload("res://scripts/test_battle_stage_cache.gd")
const ListOrder := preload("res://scripts/test_battle_list_order.gd")
const Edits := preload("res://scripts/test_unit_edits.gd")
const UnitChip := preload("res://scripts/formation_unit_chip.gd")
const UnitProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const SquadBuilder := preload("res://scripts/test_battle_squads.gd")
const RetreatOptions := preload("res://scripts/test_battle_retreat.gd")
const AttackOptions := preload("res://scripts/test_battle_attack_ai.gd")
const AiScriptOptions := preload("res://scripts/test_battle_ai_script_option.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const ClassicShare := preload("res://scripts/classic_share.gd")
const SELF_SCENE := "res://scenes/test_battle_picker.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const REMEMBER := "user://test_battle_picker.json"
const ICON_KEY := "test_battle_picker_icons"   # 一覧の小さいユニット絵（場面を替えても同じウィンドウ内では共有）
const ICON_BUDGET_MSEC := 6                     # 1コマで絵を読む時間の目安（画面が止まらないように）
const TEAM_TITLES := ["味方（青）", "敵（赤）"]

var stage_file := "stage.json"
var stage := {}            # 読み込んだ戦場（部隊はひな形として使う）
var units := {}            # 兵種の定義（unit_defs）
var attributes := {}
var rules := {}
# 編成：teams[陣営] = [{"leader": 兵種, "troops": [{"type": 兵種, "count": 人数}]}]
var teams: Array = [[], []]

# 戦場を裏で読む処理（#2116）。_reading は読み終わりを待つ物、_writing は写しを書く物。
var _preloading_battle := false
var _reading: Thread
var _writing: Thread
var _pending_teams: Variant = null   # 読み終わったら使う覚えていた編成
var _icons: UnitChip
var _icon_cursor := 0
var _start_button := Button.new()

var _font: Font
var _environment := preload("res://scripts/field_environment_picker.gd").new()
var _stage_pick := OptionButton.new()
var _search := LineEdit.new()
var _sort_field := OptionButton.new()
var _sort_direction := OptionButton.new()
var _list_choice := ""   # 絞り込みで一時的に隠れても行番号ではなく兵種 ID を覚える。
var _list := ItemList.new()
var _ids: Array[String] = []
var _profile := UnitProfilePanel.new()
# 同名の兵も別々に編集するため、表示中の行を辞書の同一性で追跡する。
var _profile_slot: Dictionary = {}
var _profile_id := ""
var _trees: Array[Tree] = []
var _count := SpinBox.new()
var _seconds := SpinBox.new()   # 戦闘時間（秒）
var _saved_seconds := 0         # 前に自分で選んだ戦闘時間（同じ舞台で、舞台の既定と違うときだけ。#2133）
# 添字は部隊編成と同じく 0 が味方、1 が敵。舞台の既定値は読込後に確定する。
var _retreat_destinations: Array[CheckBox] = [CheckBox.new(), CheckBox.new()]
var _pending_options: Dictionary = {}   # 同じ舞台の読込完了まで、撤退条件と攻撃AIの選択を保留
var _attack_ai: Array[OptionButton] = [OptionButton.new(), OptionButton.new()]
var _ai_script: Array[OptionButton] = [OptionButton.new(), OptionButton.new()]
var _ai_script_options: Array = [[], []]   # 陣営ごとの選択肢（AiScriptOptions.options）
var _disable_unit_retreat := CheckBox.new()
var _status := Label.new()
var _edits := Edits.new()
var _events := OptionButton.new()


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
	# 画像を Engine に保持すると、描画の終了後まで残って終了時に落ちることがある。
	# root は戦闘への往復では残り、終了時は描画機能が有効なうちに解放される。
	var window := get_tree().root
	_icons = window.get_meta(ICON_KEY) if window.has_meta(ICON_KEY) else UnitChip.new()
	window.set_meta(ICON_KEY, _icons)
	if ResourceLoader.load_threaded_get_status(BATTLE_SCENE) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_preloading_battle = ResourceLoader.load_threaded_request(BATTLE_SCENE) == OK
	_build()
	if saved.get("environment") is Dictionary: _environment.restore(saved.environment)
	if saved.get("teams") is Array and saved.get("stage_file") == stage_file:
		_pending_teams = saved.teams
	if saved.get("stage_file") == stage_file:
		_pending_options = saved
	# 前の戦闘時間は、同じ舞台で、その時の舞台の既定から自分で変えていたときだけ使う（#2133）。
	#   そうでなければ、舞台を読み終えた所で舞台の time_limit_sec（無ければ既定の秒数）にする。
	var saved_seconds := BattleTime.authored_seconds(saved.get("seconds"))
	if saved_seconds > 0 and saved.get("stage_file") == stage_file and saved_seconds != int(saved.get("seconds_default", saved_seconds)):
		_saved_seconds = saved_seconds
	if BattleTime.authored_seconds(saved.get("seconds")) > 0:
		_seconds.value = BattleTime.authored_seconds(saved.get("seconds"))
	_load_stage(stage_file)
	_refresh_teams()


func _process(_delta: float) -> void:
	if _reading != null and not _reading.is_alive():
		var loaded: Dictionary = _reading.wait_to_finish()
		_reading = null
		_apply_loaded(loaded)
		if loaded.get("raw") is Dictionary:
			_join_writer()
			_writing = Thread.new()
			_writing.start(StageCache.write_copy.bind(String(loaded.file), int(loaded.time), int(loaded.size), loaded.raw))
	_load_icons()


func _exit_tree() -> void:
	if _reading != null:
		_reading.wait_to_finish()
		_reading = null
	_join_writer()
	# 戦闘開始前に窓を閉じると、シェーダーの読込と描画機能の終了が競合し得る。
	# 自分が開始した先読みだけ、戦闘で受け取らなかった場合もここで回収する。
	if _preloading_battle:
		_take_battle_scene()


func _take_battle_scene() -> Resource:
	_preloading_battle = false
	if ResourceLoader.load_threaded_get_status(BATTLE_SCENE) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return null
	return ResourceLoader.load_threaded_get(BATTLE_SCENE)


func _join_writer() -> void:
	if _writing != null:
		_writing.wait_to_finish()
		_writing = null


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
	rows.add_child(_environment)
	top.add_child(_text("テスト戦闘の編成　戦場のファイル："))
	for file in _stage_files():
		_stage_pick.add_item(file)
	_stage_pick.item_selected.connect(func(i: int) -> void:
		_profile.hide()
		_profile_slot = {}
		_load_stage(_stage_pick.get_item_text(i))
		teams = [[], []]
		_refresh_teams())
	top.add_child(_stage_pick)
	top.add_child(_text("　足す人数："))
	_count.min_value = 1
	_count.max_value = 9999
	_count.value = 1
	top.add_child(_count)
	top.add_child(_text("　戦闘時間（秒）："))
	_seconds.min_value = 1
	_seconds.max_value = BattleTime.MAX_AUTHORED_SECONDS
	_seconds.value = BattleTime.DEFAULT_SECONDS
	top.add_child(_seconds)
	_start_button.text = "戦闘開始"
	_start_button.pressed.connect(_start_battle)
	top.add_child(_start_button)
	top.add_child(_status)
	# 戦力差による全軍撤退は陣営ごと、HP低下による個人の逃走は両軍共通。
	var retreat_row := HBoxContainer.new()
	retreat_row.add_theme_constant_override("separation", 16)
	rows.add_child(retreat_row)
	retreat_row.add_child(_text("全軍撤退（戦力差）"))
	_retreat_destinations[0].text = "味方の退却先あり"
	_retreat_destinations[1].text = "敵の退却先あり"
	for box: CheckBox in _retreat_destinations:
		box.tooltip_text = "外すと、この陣営は戦力差で全軍撤退しません。"
		retreat_row.add_child(box)
	_disable_unit_retreat.text = "個人の逃走を無効化（HP低下・両軍共通）"
	retreat_row.add_child(_disable_unit_retreat)
	# 攻撃技の使用判断は隊列の移動や撤退の条件とは別に選ぶ。
	var attack_row := HBoxContainer.new()
	attack_row.add_theme_constant_override("separation", 12)
	rows.add_child(attack_row)
	attack_row.add_child(_text("攻撃AI"))
	for team in _attack_ai.size():
		attack_row.add_child(_text("味方" if team == 0 else "敵"))
		var choice := _attack_ai[team]
		for label: String in AttackOptions.LABELS:
			choice.add_item(label)
		choice.tooltip_text = "攻撃の必殺技を使う判断を選びます。慎重では使用者のHPが半分未満になるまで待ちます。\nCキーで切り替える青軍の部隊指揮や、撤退条件には影響しません。"
		attack_row.add_child(choice)
	# AI の台本（Lua）。選択肢は戦場を読み込んだあとに作る。
	var script_row := HBoxContainer.new()
	script_row.add_theme_constant_override("separation", 12)
	rows.add_child(script_row)
	script_row.add_child(_text("AIの台本"))
	for team in _ai_script.size():
		script_row.add_child(_text("味方" if team == 0 else "敵"))
		_ai_script[team].tooltip_text = "CPU の軍の動かし方を Lua の台本で上乗せします。人が動かす軍には効きません。"
		script_row.add_child(_ai_script[team])
	script_row.add_child(_text("CPU の軍の動かし方を Lua の台本で上乗せします。人が動かす軍には効きません"))
	_events.visible = false
	_events.tooltip_text = "戦闘イベントを選択します。通常は条件を満たした時に技が追加されます。"
	attack_row.add_child(_events)
	_events.item_selected.connect(func(index: int) -> void:
		_edits.select_events(index)
		_refresh_teams())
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
	var sort_bar := HBoxContainer.new()
	sort_bar.add_child(_text("並べ替え"))
	for label: String in ListOrder.labels():
		_sort_field.add_item(label)
	_sort_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sort_field.item_selected.connect(_change_list_order)
	sort_bar.add_child(_sort_field)
	_sort_direction.add_item("昇順")
	_sort_direction.add_item("降順")
	_sort_direction.item_selected.connect(func(_index: int) -> void: _refresh_list())
	sort_bar.add_child(_sort_direction)
	left.add_child(sort_bar)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.fixed_icon_size = Vector2i(UnitChip.CHIP_SIZE, UnitChip.CHIP_SIZE)
	_list.item_selected.connect(_show_selected)
	left.add_child(_list)
	_profile.set_font(_font)
	_profile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 初回選択や手動で閉じた時も、追加ボタンと部隊欄を横移動させない。
	var space := Control.new()
	space.custom_minimum_size = UnitProfilePanel.PANEL_SIZE
	cols.add_child(space)
	space.add_child(_profile)
	_profile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	tree.tooltip_text = "選んだ行のレベルと能力値は、詳細パネルの数字を押すと変更できます。"
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.item_selected.connect(func() -> void: _show_tree_unit(team))
	tree.gui_input.connect(_team_input.bind(team))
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


# 戦場のファイルを読む。覚えていればすぐ使い、無ければ裏で読む（wait なら読み終わるまで待つ。試験・道具用）。
func _load_stage(file: String, wait := false) -> void:
	# 前の舞台の読込が終わる前に切り替えた場合も、復元待ちの編成や条件を持ち越さない。
	if file != stage_file:
		_pending_teams = null
		_pending_options = {}
		_saved_seconds = 0
	for choice: OptionButton in _attack_ai:
		choice.disabled = true
		choice.select(0)
	for choice: OptionButton in _ai_script:
		choice.disabled = true
	for box: CheckBox in _retreat_destinations:
		box.disabled = true
		box.button_pressed = false
	_disable_unit_retreat.disabled = true
	_disable_unit_retreat.button_pressed = false
	stage_file = file
	_edits.load_for(stage_file)
	_events.clear()
	for mode: Dictionary in _edits.event_modes:
		_events.add_item("戦闘イベント　" + str(mode.label))
	_events.visible = not _edits.event_modes.is_empty()
	if _events.visible:
		_edits.select_events(int(_pending_options.get("event_mode", 0)))
		_events.select(_edits.event_mode)
	for i in _stage_pick.item_count:
		if _stage_pick.get_item_text(i) == file:
			_stage_pick.select(i)
	var r: Variant = Loader.load_json("res://data/rules.json")
	rules = r if r is Dictionary else {}
	if _reading != null:
		_reading.wait_to_finish()   # 前の読み込みは捨てる
		_reading = null
	var memo := StageCache.remembered(file, FileAccess.get_modified_time("res://data/" + file))
	if not memo.is_empty():
		_apply_loaded(memo)
		return
	stage = {}
	units = {}
	_refresh_list()
	_start_button.disabled = true
	_status.text = "　読み込み中…：" + file
	if wait:
		_apply_loaded(StageCache.read(file))
		return
	_reading = Thread.new()
	_reading.start(StageCache.read.bind(file))


func _apply_loaded(loaded: Dictionary) -> void:
	if String(loaded.get("file", "")) != stage_file:
		return
	stage = loaded.get("stage", {})
	units = loaded.get("units", {})
	attributes = loaded.get("attributes", {})
	StageCache.remember({"file": loaded.file, "time": loaded.time, "stage": stage, "units": units, "attributes": attributes})
	_profile.face_colorkey = stage.get("face_colorkey")
	# キャッシュから読んだ場合も、裏で読んだ場合もここで同じ舞台の選択を一度だけ戻す。
	var destinations := RetreatOptions.destinations(stage, _pending_options)
	var modes := AttackOptions.modes(_pending_options)
	for team in _attack_ai.size():
		_attack_ai[team].select(AttackOptions.MODES.find(modes[team]))
		_attack_ai[team].disabled = false
	var script_values := AiScriptOptions.values(_pending_options)
	for team in _ai_script.size():
		var list := AiScriptOptions.options(stage, team)
		_ai_script_options[team] = list
		_ai_script[team].clear()
		for option: Dictionary in list:
			_ai_script[team].add_item(String(option.label))
		_ai_script[team].select(AiScriptOptions.index_of(list, script_values[team]))
		_ai_script[team].disabled = false
	for team in _retreat_destinations.size():
		_retreat_destinations[team].button_pressed = destinations[team]
		_retreat_destinations[team].disabled = false
	_disable_unit_retreat.button_pressed = _pending_options.get("disable_unit_retreat", false) == true
	_disable_unit_retreat.disabled = false
	_pending_options = {}
	_seconds.value = _saved_seconds if _saved_seconds > 0 else stage_seconds(stage)
	_saved_seconds = 0
	_status.text = "　兵種 %d" % units.size() if not stage.is_empty() else "　読めませんでした：" + stage_file
	_start_button.disabled = false
	if _pending_teams is Array:
		teams = SquadBuilder.clean_teams(_pending_teams, units)
		_pending_teams = null
		_refresh_teams()
	_refresh_list()


# 舞台の戦闘時間の既定（秒）。舞台に time_limit_sec があればそれ（原作の作品は原作の上限に合わせる、#2133）。
static func stage_seconds(st: Dictionary) -> int:
	var authored := BattleTime.authored_seconds(st.get(BattleTime.RULE_FIELD))
	return authored if authored > 0 else BattleTime.DEFAULT_SECONDS


# 初期順を選んだら元の ID 昇順に戻す。
func _change_list_order(index: int) -> void:
	if index == 0:
		_sort_direction.select(0)
	_refresh_list()


# 絞り込んだ候補だけを並べ直す。表示されていない兵種は追加対象にしない。
func _refresh_list() -> void:
	var selected := _selected_unit()
	if not selected.is_empty():
		_list_choice = selected
	if not units.has(_list_choice):
		_list_choice = ""
	_list.clear()
	_ids.clear()
	for row: Dictionary in ListOrder.rows(units, _search.text, _sort_field.selected, _sort_direction.selected == 1):
		_list.add_item(row.text)
		_ids.append(row.id)
	var at := _ids.find(_list_choice)
	if at >= 0:
		_list.select(at)
		_list.ensure_current_is_visible()
	else:
		_list.get_v_scroll_bar().value = 0
	_icon_cursor = 0


# 一覧の小さいユニット絵（味方の色）を、見えている行から先に、1コマ ICON_BUDGET_MSEC ほどずつ付ける。
func _load_icons() -> void:
	if _icon_cursor >= _ids.size():
		return
	var start := Time.get_ticks_msec()
	var top := maxi(0, _list.get_item_at_position(Vector2(4, 4), true))
	for i in range(top, mini(top + 30, _ids.size())):
		if _list.get_item_icon(i) == null:
			_list.set_item_icon(i, _icons.texture(units, _ids[i], 0))
	while _icon_cursor < _ids.size() and Time.get_ticks_msec() - start < ICON_BUDGET_MSEC:
		if _list.get_item_icon(_icon_cursor) == null:
			_list.set_item_icon(_icon_cursor, _icons.texture(units, _ids[_icon_cursor], 0))
		_icon_cursor += 1


func _selected_unit() -> String:
	var picked := _list.get_selected_items()
	return _ids[picked[0]] if not picked.is_empty() and picked[0] < _ids.size() else ""


func _show_selected(_index: int) -> void:
	var id := _selected_unit()
	if units.has(id):
		_profile_slot = {}
		_profile_id = id
		_profile.show_unit(units[id], attributes, rules)


func _show_tree_unit(team: int) -> void:
	var item := _trees[team].get_selected()
	if item != null and units.has(String(item.get_metadata(0)[2])):
		var at: Array = item.get_metadata(0)
		# 部隊の中で付く技（隊長から・部下から、#2126）も、戦闘と同じ計算で出す。
		var squads: Array = teams[team]
		if int(at[0]) < 0 or int(at[0]) >= squads.size():
			return
		var squad: Dictionary = squads[int(at[0])]
		if int(at[1]) >= squad.troops.size():
			return
		var slot: Dictionary = squad if int(at[1]) < 0 else squad.troops[int(at[1])]
		var active: Dictionary = _edits.party_grants(units, teams)[team]
		var preview := _edits.preview(units, slot, active)
		var given := _given_for_preview(squad, int(at[1]), preview, active)
		var edited: Dictionary = slot.get("test_edit", {}).duplicate(true)
		edited["current_level"] = edited.get("level", preview.get("profile", {}).get("level", preview.get("level", 1)))
		_profile_slot = slot
		_profile_id = String(at[2])
		_profile.show_unit(preview, attributes, rules, {"given": given, "team_index": team,
			"edited": edited, "edit_number": _edit_number.bind(team, slot)})


# 編集済みのレベル・習得技・印で判定する。同じ兵種が異なるレベルで複数行に
# 入るので、表示対象の部隊だけを行番号で分ける。戦闘用の兵種表は書き換えない。
func _given_for_preview(squad: Dictionary, troop: int, selected: Dictionary, active: Dictionary = {}) -> Array:
	var local := {"leader": "-1", "troops": []}
	var defs := {}
	for index in range(-1, squad.troops.size()):
		var slot: Dictionary = squad if index == -1 else squad.troops[index]
		defs[str(index)] = selected if index == troop else _edits.preview(units, slot, active)
		if index >= 0:
			local.troops.append({"type": str(index)})
	var skills: Dictionary = stage.get("_battle_transform_skills", {})
	if not _edits.graphs.is_empty():
		skills = skills.merged(_edits.graphs)
	return ClassicShare.given_lines(local, defs, skills, troop)


# 日本語入力確定後と貼り付けに共通。混在した半角数字や数字以外はそのまま検査へ渡す。
static func _ascii_digits(text: String) -> String:
	var result := ""
	for i in text.length():
		var code := text.unicode_at(i)
		result += String.chr(code - 0xff10 + 48) if code >= 0xff10 and code <= 0xff19 else text[i]
	return result


# 変更は編成した一行にだけ保存する。同じ兵種が別の部隊や敵軍にいても値を共有しない。
func _edit_number(key: String, label: String, value: int, team: int, slot: Dictionary) -> void:
	if key.is_empty():
		slot.erase("test_edit")
		_update_edit(team)
		return
	var minimum := 1 if key in ["level", "hp", "summon_max"] else 0
	var maximum := 99 if key == "level" else (999 if key == "summon_max" else 999999)
	var dialog := ConfirmationDialog.new()
	dialog.title = "%s　%s を変更" % [TEAM_TITLES[team], label]
	dialog.ok_button_text = "適用"
	dialog.cancel_button_text = "取消"
	dialog.exclusive = true
	var body := VBoxContainer.new()
	body.add_child(_text("%s  （%d ～ %d）" % [_name_of(slot.get("leader", slot.get("type", ""))), minimum, maximum]))
	var input := LineEdit.new()
	input.text = str(value)
	input.select_all_on_focus = true
	input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	body.add_child(input)
	if slot.has("type"):
		body.add_child(_text("同じ行の部下 %d 人に適用" % int(slot.count)))
	dialog.add_child(body)
	var validate := func(text: String) -> void:
		var normalized := _ascii_digits(text)
		if normalized != text:
			var caret := input.caret_column
			input.text = normalized
			input.caret_column = caret
			text = normalized
		dialog.get_ok_button().disabled = not text.is_valid_int() or int(text) < minimum or int(text) > maximum
	input.text_changed.connect(validate)
	validate.call(input.text)
	dialog.register_text_enter(input)
	dialog.confirmed.connect(func() -> void:
		if not dialog.get_ok_button().disabled:
			_set_edit(slot, key, int(input.text), team))
	dialog.add_button("この値を戻す", true, "reset")
	dialog.custom_action.connect(func(_action: StringName) -> void:
		dialog.hide()
		_set_edit(slot, key, null, team))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	_profile.add_child(dialog)
	dialog.popup_centered(Vector2i(360, 130))
	input.grab_focus()
	input.select_all()


# null は個別の初期化。最後の項目を戻したら元の編成と同じ空の状態に戻す。
func _set_edit(slot: Dictionary, key: String, value: Variant, team: int) -> void:
	var edit: Dictionary = slot.get("test_edit", {}).duplicate(true)
	var stats: Dictionary = edit.get("stats", {})
	var target := edit if key == "level" else stats
	if value == null:
		target.erase(key)
	else:
		target[key] = value
	if stats.is_empty():
		edit.erase("stats")
	else:
		edit["stats"] = stats
	if edit.is_empty():
		slot.erase("test_edit")
	else:
		slot["test_edit"] = edit
	_update_edit(team)


# 選択やスクロール位置を保ち、選んだ行と詳細だけ更新する。
func _update_edit(team: int) -> void:
	var item := _trees[team].get_selected()
	if item != null:
		var at: Array = item.get_metadata(0)
		var squad: Dictionary = teams[team][int(at[0])]
		var slot: Dictionary = squad if int(at[1]) < 0 else squad.troops[int(at[1])]
		item.set_text(0, _slot_text(slot))
		_show_tree_unit(team)


# 編集した行に印を付け、編成に戻った後も見分けられるようにする。
func _slot_text(slot: Dictionary) -> String:
	var edit: Dictionary = slot.get("test_edit", {})
	var mark := "＊" if not edit.is_empty() else ""
	var label := _name_of(String(slot.get("leader", slot.get("type", ""))))
	if edit.has("level"):
		label = String(_edits.preview(units, slot).get("name", label))
	if slot.has("leader"):
		return mark + "隊長：" + label
	return mark + "%s ×%d" % [label, int(slot.count)]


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


# 選択済みの行でも右クリックを拾い、空白では何もしない。
# Tree の入力処理中に clear できないので、押した行を覚えて処理後に外す。
func _team_input(event: InputEvent, team: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var tree := _trees[team]
		var item := tree.get_item_at_position(event.position)
		if item != null:
			tree.accept_event()
			_remove_item.call_deferred(team, item)


# 「外す」ボタンは選択中の行を対象にする。
func _remove_row(team: int) -> void:
	_remove_item(team, _trees[team].get_selected())


# 更新済みの古い行は無視し、隊長なら部隊ごと、部下ならその行だけ外す。
func _remove_item(team: int, item: TreeItem) -> void:
	if not is_instance_valid(item):
		return
	var meta: Array = item.get_metadata(0)
	var squads: Array = teams[team]
	if int(meta[1]) < 0:
		squads.remove_at(int(meta[0]))
	else:
		(squads[int(meta[0])].troops as Array).remove_at(int(meta[1]))
	_refresh_teams()


func _refresh_teams() -> void:
	var keep := _profile.visible and not _profile_slot.is_empty()
	var restored := false
	for team in 2:
		var tree := _trees[team]
		tree.clear()
		var root := tree.create_item()
		var squads: Array = teams[team]
		for s in squads.size():
			var squad: Dictionary = squads[s]
			var row := tree.create_item(root)
			row.set_text(0, _slot_text(squad))
			_set_tree_icon(row, String(squad.leader), team)
			row.set_metadata(0, [s, -1, String(squad.leader)])
			if keep and is_same(squad, _profile_slot):
				row.select(0)
				restored = true
			var troops: Array = squad.troops
			for t in troops.size():
				var sub := tree.create_item(row)
				sub.set_text(0, _slot_text(troops[t]))
				_set_tree_icon(sub, String(troops[t].type), team)
				sub.set_metadata(0, [s, t, String(troops[t].type)])
				if keep and is_same(troops[t], _profile_slot):
					sub.select(0)
					restored = true
	# 削除した行の編集コールバックは破棄し、兵種の閲覧表示に戻す。
	if keep and not restored:
		_profile_slot = {}
		if units.has(_profile_id):
			_profile.show_unit(units[_profile_id], attributes, rules)
		else:
			_profile.hide()


# 味方・敵の欄の行に小さいユニット絵（その陣営の色）を付ける。
func _set_tree_icon(row: TreeItem, id: String, team: int) -> void:
	var icon := _icons.texture(units, id, team) if _icons != null else null
	if icon != null:
		row.set_icon(0, icon)
		row.set_icon_max_width(0, UnitChip.CHIP_SIZE)


func _name_of(id: String) -> String:
	return String((units.get(id, {}) as Dictionary).get("name", id))


func _start_battle() -> void:
	if (teams[0] as Array).is_empty() or (teams[1] as Array).is_empty():
		_status.text = "　味方と敵に1部隊ずつ以上足してください"
		return
	var battle := _edits.battle_stage(stage, teams)
	battle[BattleTime.RULE_FIELD] = int(_seconds.value)
	var setup := {"stage_file": stage_file, "teams": teams.duplicate(true), "seconds": int(_seconds.value),
		"seconds_default": stage_seconds(stage),
		"event_mode": _edits.event_mode,
		"attack_ai": [AttackOptions.MODES[_attack_ai[0].selected], AttackOptions.MODES[_attack_ai[1].selected]],
		"ai_script": [_ai_script_value(0), _ai_script_value(1)],
		"retreat_destinations": [_retreat_destinations[0].button_pressed, _retreat_destinations[1].button_pressed],
		"disable_unit_retreat": _disable_unit_retreat.button_pressed}
	# 再戦用の戦場と編成の保存に同じ選択を使い、読み込み済みのひな形は変更しない。
	_environment.apply_to(battle, setup)
	RetreatOptions.apply(battle, setup)
	AttackOptions.apply(battle, setup)
	AiScriptOptions.apply(battle, setup)
	var file := FileAccess.open(REMEMBER, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(setup))
		file.close()
	Bridge.test_battle = {"stage": battle, "picker": SELF_SCENE, "setup": setup}
	# 裏で読んでおいた戦闘の画面を使う（読み終わっていなければここで待つ）。読めていなければふつうに開く。
	var packed := _take_battle_scene()
	if packed is PackedScene:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(BATTLE_SCENE)


# 選んでいる AI の台本の保存値。選択肢が無ければ「戦場の設定どおり」。
func _ai_script_value(team: int) -> String:
	var list: Array = _ai_script_options[team]
	var index := _ai_script[team].selected
	return String(list[index].value) if index >= 0 and index < list.size() else AiScriptOptions.DEFAULT


func _load_remembered() -> Dictionary:
	if not FileAccess.file_exists(REMEMBER):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(REMEMBER))
	return data if data is Dictionary else {}
