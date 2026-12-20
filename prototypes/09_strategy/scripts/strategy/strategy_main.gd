# 戦略画面（試作09）。左に戦略マップの1枚絵、右に拠点の情報と命令のボタン。
#   計算は core.gd（Bridge.core）。この画面は見せる・聞く・頼むだけ。
#   戦闘は「戦う」なら戦闘画面（main.tscn）へ移り、戻ってきたら結果を反映する。「おまかせ」は画面を出さずに計算する。
extends Control

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const GameCatalog := preload("res://scripts/strategy/game_catalog.gd")
const GameLauncher := "res://scenes/game_launcher.tscn"
const FactionArt := preload("res://scripts/motion_rig.gd")
var _faction_flags := {}
const StrategyCore := preload("res://scripts/strategy/core.gd")
const StrategyMapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const StoryView := preload("res://scripts/strategy/scenario_event_view.gd")
const HARBOR_CAMPAIGN := "res://data/strategy/harbor_field_and_siege.json"
const RETURNING_TIDE_CAMPAIGN := "res://data/strategy/returning_tide_campaign.json"
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const UnitChip := preload("res://scripts/formation_unit_chip.gd")
const FormationStrip := preload("res://scripts/strategy/formation_strip.gd")
const BaseFormationCompare := preload("res://scripts/strategy/base_formation_compare.gd")

const MAP_W := 1500
const MAP_SIZE := Vector2(MAP_W, 1080)
const PANEL_W := 420
const QUICK_SLOT := 0
const SLOTS := 6

# 試遊中の作品の引き継ぎ。戦闘で戦略画面が作り直されても残るよう、Bridge に置く（#1288）。
var _workshop_scenario: Dictionary:
	get: return Bridge.workshop_scenario
	set(value): Bridge.workshop_scenario = value
var _automatic_events_pending := false
var _workshop_portable_work: Dictionary:
	get: return Bridge.workshop_portable_work
	set(value): Bridge.workshop_portable_work = value
# 試遊前の保存先・未保存の印（#1183）。_workshop_scenario と一緒に捨てる
var _workshop_session: Dictionary:
	get: return Bridge.workshop_session
	set(value): Bridge.workshop_session = value
var _story_view: StoryView
var _save_notice_layer: CanvasLayer
var _save_notice_timer: Timer
var _game_title_backdrop: TextureRect

var core
var font := SystemFont.new()
var map_picture := TextureRect.new()
var _map_source := ""
var overlay: MapOverlay
var selected_base := ""
var mode := ""                   # "" / "attack" / "move"：人材を選んだあと、行き先の拠点を選ぶところ
var picked: Array = []           # 出撃・移動する人材の id
var cpu_timer := 0.0
var cpu_arrow := {}              # CPU の行動の矢印 {"from","to","color","t"}
var waiting_player := false      # CPU の出撃に、プレイヤーの返事（戦う・おまかせ）を待っている
var game_over_shown := false

# 画面の部品
var top_label := Label.new()
var _top_background := ColorRect.new()
var _chapter_objective := Label.new()
var log_panel := preload("strategy_log_panel.gd").new()
var base_title := Label.new()
var base_info := Label.new()
var person_list := ItemList.new()
var _unit_chips := UnitChip.new()
var _selected_formation: ScrollContainer
var _selected_formation_rows: VBoxContainer
var _base_compare := BaseFormationCompare.new()
var _compare_pin := Button.new()
var hint := Label.new()
var buttons := {}
var dialog_layer := Control.new()
var dialog: PanelContainer = null


# ---------- 戦略マップの上に描く物 ----------
class MapOverlay extends Control:
	var ui
	var t := 0.0
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			ui.on_map_click(e.position, e.button_index)
	func _draw() -> void:
		ui.draw_map(self, t)


func _ready() -> void:
	font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 20
	theme = th
	# 1920×1080 の決まった並び。広い画面では真ん中に置く
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = ScreenFit.BASE
	position = ScreenFit.center_offset(self)
	get_viewport().size_changed.connect(func(): position = ScreenFit.center_offset(self))
	_build_ui()
	if Bridge.core == null:
		_open_entry_title()
		if Bridge.open_strategy_author_requested:
			Bridge.open_strategy_author_requested = false
			_open_strategy_workshop(true)
	else:
		core = Bridge.core
		if _personal_campaign():
			_focus_player_person()
		if not Bridge.battle_result.is_empty():
			_apply_returned_battle()
	_refresh()
	_music()


# 場面の曲：戦略画面（冬は冬の曲）。同じ曲なら何もしない
func _music() -> void:
	if core == null and not Bridge.game_profile.is_empty():
		GameCatalog.play_menu(GameCatalog.game(Bridge.game_profile), Audio)
		return
	var winter: bool = core != null and String(core.season()["id"]) == "winter" and Audio.cues.has("strategy_winter")
	var gameplay := "strategy_winter" if winter else "strategy"
	if Audio.cues.has(gameplay):
		Audio.cue(gameplay, {"sync": "bar", "fade": 2.0})
	elif core != null and not Bridge.game_profile.is_empty() and not Audio.music.is_empty():
		var track := GameCatalog.menu_track(GameCatalog.game(Bridge.game_profile), Audio)
		if Audio.music.get("id", "") == track:
			Audio.stop_music({"fade": 0.35})


# ---------- 画面の組み立て ----------
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	map_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_picture.size = MAP_SIZE
	map_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map_picture)
	_update_map_picture("strategy/world.png")
	overlay = MapOverlay.new()
	overlay.ui = self
	overlay.size = MAP_SIZE
	add_child(overlay)
	# 上の帯
	_top_background.color = Color(0, 0, 0, 0.55)
	_top_background.size = Vector2(MAP_W, 70)
	_top_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_background)
	_outline(top_label, 22)
	top_label.position = Vector2(14, 6)
	top_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_label)
	_chapter_objective.name = &"ChapterObjective"
	_outline(_chapter_objective, 19)
	_chapter_objective.add_theme_color_override("font_color", Color("#ffdf9b"))
	_chapter_objective.position = Vector2(14, 65)
	_chapter_objective.size.x = MAP_W - 28
	_chapter_objective.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_chapter_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_objective.hide()
	add_child(_chapter_objective)
	# 下の記録
	# 出来事の記録の板（たたむ・薄くなる。後ろの地図はクリックできる）
	add_child(log_panel)
	log_panel.setup(1080, _outline)
	# 右の欄
	var panel := PanelContainer.new()
	panel.position = Vector2(MAP_W, 0)
	panel.size = Vector2(PANEL_W, 1080)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.12, 0.11)
	sb.border_color = Color(0.45, 0.38, 0.28)
	sb.border_width_left = 3
	sb.content_margin_left = 14
	sb.content_margin_right = 12
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	base_title.add_theme_font_size_override("font_size", 30)
	base_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(base_title)
	base_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	base_info.add_theme_font_size_override("font_size", 18)
	vb.add_child(base_info)
	_compare_pin.name = "CompareBaseToggle"
	_compare_pin.custom_minimum_size.y = 32
	_compare_pin.add_theme_font_size_override("font_size", 17)
	_compare_pin.pressed.connect(_toggle_compare_base)
	vb.add_child(_compare_pin)
	var pl := Label.new()
	pl.text = "この拠点の人材（クリックで選ぶ・複数可）"
	pl.add_theme_font_size_override("font_size", 16)
	pl.modulate = Color(0.8, 0.8, 0.75)
	vb.add_child(pl)
	var chip_key := Label.new()
	chip_key.text = "左から 顔（登録済みのみ）・隊長・兵"
	chip_key.add_theme_font_size_override("font_size", 15)
	chip_key.modulate = Color(0.8, 0.8, 0.75)
	vb.add_child(chip_key)
	person_list.select_mode = ItemList.SELECT_MULTI
	person_list.custom_minimum_size = Vector2(0, 165)
	person_list.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	person_list.add_theme_font_size_override("font_size", 18)
	person_list.multi_selected.connect(func(_i, _s): _refresh_formation_selection())
	person_list.item_selected.connect(func(_i): _refresh_formation_selection())
	vb.add_child(person_list)
	_selected_formation_rows = _formation_preview(vb, "SelectedFormation", 210)
	_selected_formation = _selected_formation_rows.get_parent() as ScrollContainer
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)
	for e in [["attack", "出撃"], ["move", "移動"], ["hire", "兵を補充"], ["recruit", "人材登用"], ["dom_person", "内政（人材）"], ["dom_base", "内政（拠点）"]]:
		var b := Button.new()
		b.text = e[1]
		b.custom_minimum_size = Vector2(190, 46)
		b.pressed.connect(func(): Audio.se("ui_decide"))
		b.pressed.connect(_on_button.bind(e[0]))
		grid.add_child(b)
		buttons[e[0]] = b
	var join := _button(grid, "仕官", _on_button.bind("join"))
	join.name = "PersonJoinFaction"
	join.custom_minimum_size = Vector2(190, 46)
	join.hide()
	buttons["join"] = join
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 17)
	hint.modulate = Color(1.0, 0.9, 0.6)
	hint.custom_minimum_size = Vector2(0, 70)
	vb.add_child(hint)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)
	for e in [["roster", "人材一覧"], ["system", "システム（セーブ・設定・ヘルプ）"], ["end", "ターン終了 [Enter]"]]:
		var b := Button.new()
		b.text = e[1]
		b.custom_minimum_size = Vector2(0, 50)
		b.pressed.connect(func(): Audio.se("ui_decide"))
		b.pressed.connect(_on_button.bind(e[0]))
		vb.add_child(b)
		buttons[e[0]] = b
	dialog_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dialog_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_base_compare)
	_base_compare.pins_changed.connect(_refresh_compare_pin)
	add_child(dialog_layer)


func _outline(l: Label, size: int) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)


# ---------- 毎フレーム：CPU の番を少しずつ進める ----------
func _process(delta: float) -> void:
	if core == null or is_instance_valid(_story_view):
		return
	if core.story.get("battle_won") is bool:
		if dialog == null:
			_resume_story_battle()
		return
	if not cpu_arrow.is_empty():
		cpu_arrow["t"] = float(cpu_arrow["t"]) - delta
		if float(cpu_arrow["t"]) <= 0.0:
			cpu_arrow = {}
	if core.game_over != "":
		if not game_over_shown:
			game_over_shown = true
			_open_game_over()
		return
	if _check_automatic_events():
		return
	if dialog != null or waiting_player or core.is_player_turn():
		return
	cpu_timer -= delta
	if cpu_timer > 0.0:
		return
	var skip: bool = bool(Bridge.setting("skip_effects", false))
	var wait := 0.0 if skip else float(Bridge.setting("cpu_wait", 250)) / 1000.0
	# 待ち時間 0 のときは、1フレームにいくつか進める
	for i in (12 if wait <= 0.0 else 1):
		if not _cpu_step():
			break
		if dialog != null or waiting_player or core.is_player_turn() or core.game_over != "":
			break
	cpu_timer = wait
	_refresh()


# 操作や世界の変化を表示に反映した後、次に操作できる時点でだけ条件を読む。
func _check_automatic_events() -> bool:
	if not _automatic_events_pending or dialog != null or waiting_player or not mode.is_empty() \
			or not core.is_player_turn() or not core.story.is_empty():
		return false
	_automatic_events_pending = false
	if not core.has_pending_automatic_events():
		return false
	var battle: Dictionary = core.last_battle_facts
	var facts := battle.merged({"faction": core.player_faction(), "world": _story_condition_world()}, true)
	var event_id: String = core.next_automatic_event(facts)
	if event_id.is_empty():
		return false
	_open_story(event_id, {}, null, battle)
	return true


# CPU の行動を1つ。戻り値：続けてよいか
func _cpu_step() -> bool:
	var fid: String = core.current_faction()
	var act: Dictionary = core.cpu_next(fid)
	match String(act["type"]):
		"end":
			core.end_faction_turn()
			if core.is_player_turn():
				_on_player_turn_start()
			return true
		"attack":
			var at: Dictionary = core.make_attack(act["persons"], String(act["to"]))
			cpu_arrow = {"from": at["from"], "to": at["to"], "color": core.faction_color(fid), "t": 1.2, "attack": true}
			if at["defenders"].is_empty():
				core.apply_battle(at, {"winner": "attack", "survivors": {}})
			elif _player_in_battle_side(at, false):
				# プレイヤーの拠点が攻められた：戦うか、おまかせか
				selected_base = at["to"]
				waiting_player = true
				_open_battle_dialog(at, "defend")
				return false
			else:
				core.apply_battle(at, core.quick_battle(at))
			return true
		"move":
			cpu_arrow = {"from": core.persons[act["persons"][0]]["base"], "to": act["to"], "color": core.faction_color(fid), "t": 0.6, "attack": false}
			core.cpu_exec(fid, act)
			return true
		_:
			core.cpu_exec(fid, act)
			return true


func _personal_campaign() -> bool:
	return core != null and not core.player_person_id.is_empty()


# 本人が参戦する戦闘だけを、本人の戦いとして扱う。
func _player_in_battle_side(attack: Dictionary, attacking: bool) -> bool:
	if _personal_campaign():
		return core.player_person_id in attack["attackers" if attacking else "defenders"]
	return attack["attacker" if attacking else "defender"] == core.player_faction()


func _focus_player_person() -> void:
	var person: Dictionary = core.player_person()
	var location: String = person.get("base", "")
	selected_base = location if core.is_base_visible(location) else ""


func _on_player_turn_start() -> void:
	if _personal_campaign():
		_focus_player_person()
	else:
		var pf: String = core.player_faction()
		if not core.is_base_visible(selected_base) or core.bases[selected_base]["owner"] != pf:
			var own: Array = core.faction_bases(pf)
			selected_base = "" if own.is_empty() else own[0]
	mode = ""
	picked = []


# ---------- 表示を最新にする ----------
func _update_map_picture(source: String) -> void:
	if source != _map_source:
		_map_source = source
		map_picture.texture = StrategyData.map_texture(source)


func _refresh() -> void:
	_automatic_events_pending = core != null
	_refresh_chapter_objective()
	_base_compare.refresh(core, _add_person_formation)
	if core == null:
		top_label.text = ""
		return
	_update_map_picture(String(core.scenario.get("map_image", "strategy/world.png")))
	var pf: String = core.player_faction()
	var f: Dictionary = core.faction(pf)
	var cur: String = core.current_faction()
	var order: Array = []
	for i in core.turn_order.size():
		var nm: String = core.faction_name(core.turn_order[i])
		order.append(("【%s】" % nm) if i == core.turn_index else nm)
	if _personal_campaign():
		var person: Dictionary = core.player_person()
		var allegiance: String = "在野" if pf.is_empty() else core.faction_name(pf)
		var turn: String = "本人" if core.person_turn else (core.faction_name(cur) if not cur.is_empty() else "-")
		top_label.text = "%d年%d月（%s）　｜　いまの番：%s　｜　%s（%s）　所持金 %d　戦功 %d\n勢力の行動順：%s" % [
			core.year, core.month, core.season()["name"], turn, person.get("name", core.player_person_id),
			allegiance, int(person.get("money", 0)), int(person.get("merits", 0)), " → ".join(order)]
	else:
		var player_label := String(f.get("name", ""))
		var commander: String = core.faction_leader_name(pf)
		if not commander.is_empty():
			player_label += "（指揮 %s）" % commander
		top_label.text = "%d年%d月（%s）　｜　いまの番：%s　｜　%s　お金 %d（収入 +%d／月）\n行動順：%s" % [
			core.year, core.month, core.season()["name"], core.faction_name(cur) if cur != "" else "-", player_label, int(f.get("money", 0)), core.income_of(pf),
			" → ".join(order)]
	_music()
	var lines: Array = core.log_lines.slice(maxi(0, core.log_lines.size() - 8))
	log_panel.set_lines(lines)
	_refresh_panel()


# 出撃を待つ場面から作者の目標を引く。保存には元からある場面IDを使う。
func _refresh_chapter_objective() -> void:
	var objective := ""
	if core != null and core.story.get("waiting", false) and not core.story.has("battle_won"):
		for event: Dictionary in core.scenario.get("events", []):
			if event.id != core.story.get("event"):
				continue
			for node: Dictionary in event.nodes:
				if node.id == core.story.get("node") and node.kind == "battle":
					objective = String(node.get("objective", "")).strip_edges()
					break
			break
	_chapter_objective.visible = not objective.is_empty()
	_chapter_objective.text = "目標　" + objective if _chapter_objective.visible else ""
	_top_background.size.y = 100 if _chapter_objective.visible else 70


func _refresh_panel() -> void:
	var prev := _selected_ids()
	var personal := _personal_campaign()
	person_list.clear()
	person_list.select_mode = ItemList.SELECT_SINGLE if personal else ItemList.SELECT_MULTI
	if not core.is_base_visible(selected_base):
		selected_base = ""
		base_title.text = "拠点を選んでください"
		base_title.tooltip_text = ""
		base_info.text = "地図の拠点をクリックすると、ここに情報と命令が出ます。"
		_refresh_formation_selection()
		return
	var b: Dictionary = core.bases[selected_base]
	base_title.text = String(b["name"])
	base_title.tooltip_text = base_title.text
	var tags: Array = (b["tags"] as Array).map(func(t): return core._tag_name(String(t)))
	var w: String = core.weather_of_base(selected_base)
	base_info.text = "持ち主：%s　｜　%s\n収入 %d　｜　天気：%s（%s地方）\n施設：%s" % [
		core.faction_name(String(b["owner"])), {"castle": "城", "fort": "砦", "town": "町・村", "forest": "森", "ruin": "遺跡"}.get(String(b["kind"]), b["kind"]),
		int(b["income"]), core.weather_name(w), {"north": "北", "east": "東", "south": "南", "west": "西", "center": "中央"}.get(String(b["region"]), b["region"]),
		"、".join(tags) if not tags.is_empty() else "なし"]
	var blocked_names := PackedStringArray()
	for pair: Array in core.blocked_road_pairs():
		if selected_base in pair:
			var neighbor: String = pair[1] if pair[0] == selected_base else pair[0]
			if core.is_base_visible(neighbor):
				blocked_names.append(core.bases[neighbor].name)
	if not blocked_names.is_empty():
		base_info.text += "\n封鎖中の道　" + "、".join(blocked_names)
	var capacity: int = core.garrison_capacity(selected_base)
	if capacity > 0:
		var stationed: int = core.garrison_count(selected_base)
		var status := "（上限超過）" if stationed > capacity else ("（満員）" if stationed == capacity else "")
		base_info.text += "\n駐留 %d / %d 部隊%s" % [stationed, capacity, status]
	var fortification: int = int(b.get("fortification_percent", 100))
	if fortification != 100:
		base_info.text += "\n城壁・門の耐久 %d%%" % fortification
	var player: String = core.player_faction()
	var relation: String = core.faction_relation(player, b.owner)
	if relation in ["allied", "truce"]:
		base_info.text += "\n関係　" + StrategyCore.RELATION_NAMES[relation]
	var outgoing: int = core.truce_months_remaining(player, b.owner)
	var incoming: int = core.truce_months_remaining(b.owner, player)
	if outgoing > 0 and outgoing == incoming:
		base_info.text += "\n停戦　双方の出撃不可（残り%dか月）" % outgoing
	else:
		if outgoing > 0:
			base_info.text += "\n停戦　こちらの出撃不可（残り%dか月）" % outgoing
		if incoming > 0:
			base_info.text += "\n停戦　相手の出撃不可（残り%dか月）" % incoming
	var commander: String = core.faction_leader_name(String(b["owner"]))
	if not commander.is_empty():
		base_info.text += "\n指揮：%s" % commander
	var appearance: Variant = b.get("map_appearance")
	if StrategyCore.TOWN_APPEARANCES.has(appearance):
		base_info.text += "\n外観：%s" % StrategyCore.TOWN_APPEARANCES[appearance]
	for p in core.persons_in(selected_base):
		var fname: String = "在野" if p["faction"] == "" else core.faction_name(String(p["faction"]))
		var contract := _mercenary_contract_notice(p)
		var mine: bool = p["id"] == core.player_person_id if personal else p["faction"] == player
		var mark := "　済" if bool(p["acted"]) and mine else ""
		var txt := "%s%s  Lv%d  %s %d/%d  [%s]" % [p["name"], mark, int(p["level"]), core.troop_name(String(p["troop"])), int(p["troops"]), core.max_troops(p), fname]
		var team := 0 if mine else 1
		var troop_id := String(p["troop"]) if int(p["troops"]) > 0 else ""
		var portrait := String(p.get("portraits", {}).get("default", ""))
		var icon := _unit_chips.pair(core.unit_defs, String(p["leader"]), troop_id, team, portrait)
		var idx := person_list.add_item(txt, icon)
		person_list.set_item_tooltip(idx, txt if contract.is_empty() else txt + "\n" + contract)
		person_list.set_item_metadata(idx, p["id"])
		if p["faction"] != "":
			person_list.set_item_custom_fg_color(idx, core.faction_color(String(p["faction"])).lightened(0.35))
		if personal:
			person_list.set_item_selectable(idx, mine)
			if mine:
				person_list.select(idx)
		elif prev.has(p["id"]):
			person_list.select(idx, false)
	_refresh_formation_selection()


# 選んだ人材の部隊を見比べる。選ぶ前は、この拠点の先頭の部隊を表示する。
func _refresh_formation_selection() -> void:
	_clear_formation_preview(_selected_formation_rows)
	_selected_formation.visible = person_list.item_count > 0
	if person_list.item_count > 0:
		var ids := _selected_ids()
		if ids.is_empty():
			ids.append(person_list.get_item_metadata(0))
		for pid in ids:
			_add_person_formation(_selected_formation_rows, core.persons[pid])
	_refresh_buttons()


# 部隊が大きいときも、一覧の操作ボタンを押せる高さに収める。
func _formation_preview(parent: Container, preview_name: String, height: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = preview_name
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows


# 選択一覧を描き直す前に、前の部隊の画面部品を外す。
func _clear_formation_preview(rows: VBoxContainer) -> void:
	for old in rows.get_children():
		rows.remove_child(old)
		old.queue_free()


# 戦略画面の選択では人材の現在の兵種と兵数を表示する。
func _add_person_formation(parent: VBoxContainer, person: Dictionary) -> void:
	var team := 0 if person["faction"] == core.player_faction() else 1
	_add_formation(parent, person, String(person["leader"]), String(person["troop"]), int(person["troops"]), team)
	if person.has("money"):
		var wallet := _label(parent, "個人の所持金 %d 金" % int(person.money), 16, Color(1, 0.9, 0.6))
		wallet.name = &"PersonMoneyBalance"
	var contract := _mercenary_contract_notice(person)
	if not contract.is_empty():
		_label(parent, contract, 16, Color(0.60, 0.86, 0.80))


# 残り期間を、一覧の説明と選んだ部隊の両方に表示する。
func _mercenary_contract_notice(person: Dictionary) -> String:
	var contract: Dictionary = person.get("mercenary_contract", {})
	var remaining := int(contract.get("expires_round", core.round_no)) - int(core.round_no)
	return "傭兵契約 残り%dか月" % remaining if remaining > 0 else ""


func _selected_ids() -> Array:
	var out: Array = []
	for i in person_list.get_selected_items():
		out.append(String(person_list.get_item_metadata(i)))
	return out


func _my_selected() -> Array:
	if _personal_campaign():
		return _selected_ids().filter(func(id): return id == core.player_person_id)
	var pf: String = core.player_faction()
	return _selected_ids().filter(func(id): return core.persons[id]["faction"] == pf)


func _refresh_buttons() -> void:
	var my: bool = core != null and core.is_player_turn() and dialog == null
	var own: bool = my and selected_base != "" and core.bases[selected_base]["owner"] == core.player_faction()
	var sel: Array = _my_selected() if core != null else []
	var personal := _personal_campaign()
	var person: Dictionary = core.player_person() if personal else {}
	var at_person: bool = personal and selected_base != "" and selected_base == person.get("base", "")
	var unaffiliated: bool = personal and person.get("faction", "") == ""
	var can_order := my and (at_person if personal else own) and not sel.is_empty()
	buttons["attack"].disabled = not can_order or unaffiliated
	buttons["move"].disabled = not can_order
	buttons["hire"].disabled = personal or not own or sel.size() != 1
	buttons["recruit"].disabled = personal or not own or core.recruit_candidates(selected_base, core.player_faction()).is_empty()
	buttons["dom_person"].disabled = personal or not own or sel.size() != 1
	buttons["dom_base"].disabled = personal or not own
	buttons["join"].visible = unaffiliated
	buttons["join"].disabled = not my or not at_person
	buttons["end"].disabled = not my
	buttons["roster"].disabled = core == null
	for cid: String in ["attack", "move", "hire"]:
		buttons[cid].tooltip_text = _command_reason(cid) if not personal else ""
	buttons["dom_base"].tooltip_text = _domestic_base_reason() if not personal else ""
	_refresh_compare_pin()
	if core == null:
		hint.text = ""
	elif core.game_over != "":
		hint.text = "ゲーム終了"
	elif not core.is_player_turn():
		hint.text = "%s が考えています……" % core.faction_name(core.current_faction())
	elif mode == "attack":
		hint.text = "出撃先の拠点をクリック（光っている所）。[Esc] やめる"
	elif mode == "move":
		hint.text = "移動先の拠点をクリック（光っている所）。[Esc] やめる"
	elif personal:
		hint.text = "本人のいる拠点で仕官するか、移動先を選べます。" if unaffiliated else "本人のいる拠点で、自分の部隊に命令できます。"
	elif sel.is_empty() and selected_base != "" and core.bases[selected_base]["owner"] == core.player_faction():
		hint.text = "あなたの番です。拠点の人材一覧から人材を選ぶと、出撃・移動・補充ができます。"
	else:
		hint.text = "あなたの番です。人材を選んで命令しましょう。"


# 出撃・移動・兵を補充が使えない（または押すと断られる）理由。使えるなら空文字。
# 規則は変えず、いまの選び方から画面で分かる理由だけを返す。
func _command_reason(id: String) -> String:
	if core == null or not core.is_player_turn() or dialog != null:
		return ""
	var own: bool = selected_base != "" and core.bases[selected_base]["owner"] == core.player_faction()
	if not own:
		return "自勢力の拠点を選んでください"
	var sel: Array = _my_selected()
	if id == "hire":
		if sel.is_empty():
			return "兵を補充する人材を一覧から選んでください"
		return "兵を補充できるのは1人ずつです。人材を1人だけ選んでください" if sel.size() > 1 else ""
	if sel.is_empty():
		return "%sする人材を一覧から選んでください" % ("出撃" if id == "attack" else "移動")
	for pid: String in sel:
		if bool(core.persons[pid]["acted"]):
			return "%s は今月はもう行動しました" % core.persons[pid]["name"]
	return ""


# 内政（拠点）が使えない理由。人材は選ばなくても使えるので、拠点の持ち主だけを見る。
# 出撃・移動・補充の文言とは分ける（#1339）。使えるなら空文字。
func _domestic_base_reason() -> String:
	if core == null or not core.is_player_turn() or dialog != null:
		return ""
	var own: bool = selected_base != "" and core.bases[selected_base]["owner"] == core.player_faction()
	return "" if own else "自勢力の拠点を選ぶと使えます"


# 比較は自軍・他勢力を問わず、いま選んだ拠点を固定する。
func _toggle_compare_base() -> void:
	if _base_compare.has_base(selected_base):
		_base_compare.remove_base(selected_base)
	else:
		_base_compare.add_base(selected_base)


# 枠が満員でも、すでに固定した拠点はここから外せる。
func _refresh_compare_pin() -> void:
	var blocked := core == null or mode != "" or dialog != null
	var selected: bool = core != null and core.bases.has(selected_base)
	var pinned := _base_compare.has_base(selected_base)
	_compare_pin.text = "比較から外す" if pinned else "比較に追加"
	_compare_pin.disabled = blocked or not selected or (_base_compare.is_full() and not pinned)
	_compare_pin.tooltip_text = "比較できる拠点は4つまでです。比較欄で拠点を外せます。" if _base_compare.is_full() and not pinned else "地図を見ながら、選んだ拠点の編成を比較します。"
	_base_compare.set_targeting(blocked)


# ---------- 戦略マップを描く ----------
# 制作画面と同じ座標範囲を使い、描画とクリックで背景上の同じ位置を指す。
func base_pos(bid: String) -> Vector2:
	var b: Dictionary = core.bases[bid]
	var world_extent := MAP_SIZE if map_picture.texture == null else MAP_SIZE.max(map_picture.texture.get_size())
	return Vector2(float(b["x"]), float(b["y"])) * overlay.size / world_extent


func _targets() -> Array:
	if mode == "" or picked.is_empty():
		return []
	var out: Array = []
	for nb in core.roads[selected_base]:
		var err: String = core.can_attack(picked, nb) if mode == "attack" else core.can_move(picked, nb)
		if err == "":
			out.append(nb)
	return out


func draw_map(c: CanvasItem, t: float) -> void:
	if core == null:
		return
	# 封鎖された道は破線と通行止めの印で示す。
	for pair: Array in core.blocked_road_pairs():
		if not core.is_base_visible(pair[0]) or not core.is_base_visible(pair[1]):
			continue
		var start := base_pos(pair[0])
		var end := base_pos(pair[1])
		var center := (start + end) * 0.5
		var warning := Color("#e49a87")
		c.draw_dashed_line(start, end, warning, 3.0, 8.0, false)
		c.draw_circle(center, 10.0, Color("#3d2823"))
		c.draw_line(center + Vector2(-5, 0), center + Vector2(5, 0), warning, 3.0)
	# 道
	for r in core.active_road_pairs:
		var a := base_pos(r[0])
		var b := base_pos(r[1])
		c.draw_line(a, b, Color(0.25, 0.18, 0.1, 0.9), 7.0)
		c.draw_line(a, b, Color(0.86, 0.74, 0.5), 3.0)
		if core.fortress_approach(r[0], r[1]):
			var direction := (b - a).normalized()
			var tip := a.lerp(b, 0.58)
			var side := direction.orthogonal() * 8.0
			c.draw_colored_polygon(PackedVector2Array([tip, tip - direction * 16 + side,
				tip - direction * 16 - side]), Color(0.25, 0.18, 0.1))
	var targets := _targets()
	# CPU の行動の矢印
	if not cpu_arrow.is_empty():
		var a := base_pos(cpu_arrow["from"])
		var b := base_pos(cpu_arrow["to"])
		var col: Color = cpu_arrow["color"]
		var k := clampf(1.0 - float(cpu_arrow["t"]) / 1.2, 0.0, 1.0)
		var tip := a.lerp(b, 0.25 + 0.6 * k)
		c.draw_line(a, tip, Color.BLACK, 10.0)
		c.draw_line(a, tip, col.lightened(0.2), 6.0)
		var dirv := (b - a).normalized()
		var side := Vector2(-dirv.y, dirv.x)
		c.draw_colored_polygon(PackedVector2Array([tip + dirv * 16, tip - dirv * 6 + side * 12, tip - dirv * 6 - side * 12]), col.lightened(0.2))
	# 拠点
	for bid in core.base_order:
		if not core.is_base_visible(bid):
			continue
		var p := base_pos(bid)
		var b: Dictionary = core.bases[bid]
		var col: Color = core.faction_color(String(b["owner"]))
		if bid == selected_base:
			c.draw_circle(p, 34, Color(1, 1, 0.6, 0.35 + 0.15 * sin(t * 5.0)))
		if targets.has(bid):
			c.draw_arc(p, 30, 0, TAU, 32, Color(1, 0.4, 0.2) if mode == "attack" else Color(0.4, 1, 0.5), 5.0 + 2.0 * sin(t * 8.0))
		_draw_base_icon(c, p, StrategyCore.base_appearance(b), col)
		var flag := _faction_flag(String(b["owner"]))
		if flag != null:
			var bounds := flag.get_size()
			bounds *= minf(27.0 / bounds.x, 18.0 / bounds.y)
			var area := Rect2(p + Vector2(-bounds.x * 0.5, -21.0 - bounds.y), bounds)
			c.draw_rect(area.grow(2.0), Color("#18202a"))
			c.draw_texture_rect(flag, area, false)
		# 名前
		var name := String(b["name"])
		var fs := 18
		var tw := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string_outline(font, p + Vector2(-tw / 2, 36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color.BLACK)
		c.draw_string(font, p + Vector2(-tw / 2, 36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		# 人材の数
		var n: int = core.persons_in(bid, String(b["owner"])).size() if b["owner"] != "" else 0
		if n > 0:
			var s := "%d" % n
			c.draw_circle(p + Vector2(22, -18), 11, Color.BLACK)
			c.draw_circle(p + Vector2(22, -18), 9, col)
			c.draw_string(font, p + Vector2(22 - 5 * s.length(), -11), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		var free: int = core.persons_in(bid, "").size()
		if free > 0:
			c.draw_string_outline(font, p + Vector2(-34, -16), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color.BLACK)
			c.draw_string(font, p + Vector2(-34, -16), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.9, 0.3))
		_draw_weather(c, p + Vector2(-26, 14), core.weather_of_base(bid), t)


# 所属が変わったときも、現在の持ち主の旗を返す。
func _faction_flag(id: String) -> Texture2D:
	if not _faction_flags.has(id):
		var path := String(core.faction(id).get("flag", ""))
		_faction_flags[id] = FactionArt.read_image("res://data/strategy/scenario.json", path)
	return _faction_flags[id]


# 拠点の印（ドット絵を3倍で描く。色は持ち主）
const ICONS := {
	"castle": ["..#.#.#..", "..#####..", "#.#####.#", "#########", "##.###.##", "#########", "####.####", "####.####"],
	"fort": [".#.#.#.", ".#####.", ".#####.", ".##.##.", ".#####.", ".##.##."],
	"town": ["...##...", "..####..", ".######.", "########", ".#....#.", ".#.##.#.", ".######."],
	"city": ["...###....", "...###.##.", ".#####.##.", ".#.#.####.", ".#####.##.", ".#.##.###.", "#######.##", "##########"],
	"forest": ["...#...", "..###..", ".#####.", "..###..", ".#####.", "#######", "...#..."],
	"ruin": ["#...#..", "#.#.#.#", "#.#.###", "###.###", "#######"],
}
func _draw_base_icon(c: CanvasItem, p: Vector2, kind: String, col: Color) -> void:
	var rows: Array = ICONS.get(kind, ICONS["town"])
	var h := rows.size()
	var w := String(rows[0]).length()
	var px := 3.0
	var o := p - Vector2(w * px / 2.0, h * px / 2.0)
	for y in h:
		for x in w:
			if String(rows[y])[x] == "#":
				c.draw_rect(Rect2(o + Vector2(x * px - 2, y * px - 2), Vector2(px + 4, px + 4)), Color.BLACK)
	for y in h:
		for x in w:
			if String(rows[y])[x] == "#":
				var shade := 1.0 - 0.18 * float(y) / h
				c.draw_rect(Rect2(o + Vector2(x * px, y * px), Vector2(px, px)), Color(col.r * shade, col.g * shade, col.b * shade))


func _draw_weather(c: CanvasItem, p: Vector2, w: String, t: float) -> void:
	match w:
		"clear":
			c.draw_circle(p, 5, Color(1, 0.85, 0.25))
		"rain":
			for i in 3:
				var x := p.x - 5 + i * 5
				var yy := fmod(t * 18.0 + i * 4.0, 10.0)
				c.draw_line(Vector2(x, p.y - 5 + yy), Vector2(x - 2, p.y + yy), Color(0.5, 0.7, 1.0), 2.0)
		"storm":
			c.draw_circle(p, 6, Color(0.3, 0.32, 0.45))
			if fmod(t, 1.6) < 0.15:
				c.draw_line(p + Vector2(-2, -4), p + Vector2(2, 6), Color(1, 1, 0.4), 2.0)
		"snow":
			for i in 3:
				c.draw_rect(Rect2(p + Vector2(-5 + i * 4, -4 + fmod(t * 6.0 + i * 3.0, 8.0)), Vector2(2, 2)), Color.WHITE)


# ---------- クリック ----------
func on_map_click(pos: Vector2, button: int) -> void:
	if core == null or dialog != null:
		return
	if button == MOUSE_BUTTON_RIGHT:
		_cancel_mode()
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	var hit := ""
	for bid in core.base_order:
		if core.is_base_visible(bid) and base_pos(bid).distance_to(pos) < 30:
			hit = bid
	if hit == "":
		return
	if mode != "":
		if _targets().has(hit):
			if mode == "move":
				var err: String = core.move(picked, hit)
				_say(err)
				selected_base = hit
			else:
				var at: Dictionary = core.make_attack(picked, hit)
				if at["defenders"].is_empty():
					core.apply_battle(at, {"winner": "attack", "survivors": {}})
					selected_base = hit
					_record_story_battle(hit, true)
				else:
					_open_battle_dialog(at, "attack")
			mode = ""
			picked = []
			_refresh()
		return
	selected_base = hit
	person_list.deselect_all()
	_refresh()


func _cancel_mode() -> void:
	mode = ""
	picked = []
	_refresh()


# #1264：保存に失敗したことを、イベント表示より前の層に数秒だけ出す（入力は受け取らない）。
func _show_save_failure() -> void:
	var text := "保存できませんでした。これまでのセーブは残っています。"
	if not Bridge.save_problem.is_empty():
		text += "\n" + Bridge.save_problem
	if not is_instance_valid(_save_notice_layer):
		_save_notice_layer = CanvasLayer.new()
		_save_notice_layer.name = "SaveFailureLayer"
		_save_notice_layer.layer = 128
		add_child(_save_notice_layer)
		var panel := PanelContainer.new()
		panel.name = "SaveFailurePanel"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
		panel.custom_minimum_size = Vector2(760, 0)
		_save_notice_layer.add_child(panel)
		var label := Label.new()
		label.name = "Message"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		panel.add_child(label)
		_save_notice_timer = Timer.new()
		_save_notice_timer.one_shot = true
		_save_notice_timer.timeout.connect(_hide_save_failure)
		_save_notice_layer.add_child(_save_notice_timer)
	_save_notice_layer.visible = true
	var message: Label = _save_notice_layer.get_node("SaveFailurePanel/Message")
	message.text = text
	_save_notice_timer.start(5.0)


func _hide_save_failure() -> void:
	if is_instance_valid(_save_notice_layer):
		_save_notice_layer.visible = false


func _say(err: String) -> void:
	if err != "":
		hint.text = err


func _on_button(id: String) -> void:
	if core == null:
		return
	if _personal_campaign() and id in ["hire", "recruit", "dom_person", "dom_base"]:
		return
	match id:
		"attack", "move":
			picked = _my_selected()
			var err := ""
			for pid in picked:
				if bool(core.persons[pid]["acted"]):
					err = "%s はもう行動した" % core.persons[pid]["name"]
			if err.is_empty() and id == "attack":
				err = core.main_sortie_problem(picked.size())
			if err != "":
				_say(err)
				return
			mode = id
			_refresh_buttons()
			if _targets().is_empty():
				mode = ""
				_refresh_compare_pin()
				_say("道でつながった行き先がありません")
		"join":
			if not _personal_campaign() or buttons["join"].disabled:
				return
			var problem: String = core.join_as_player()
			_refresh()
			_say(problem)
		"hire":
			_open_hire(_my_selected()[0])
		"recruit":
			_open_recruit()
		"dom_person":
			_open_domestic("person", _my_selected()[0])
		"dom_base":
			_open_domestic("base", "")
		"roster":
			_open_roster()
		"system":
			_open_system()
		"end":
			if core.is_player_turn() and dialog == null:
				mode = ""
				picked = []
				core.end_player_turn()
				cpu_timer = 0.2
				_refresh()


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.keycode:
		KEY_ESCAPE:
			if dialog != null and dialog.has_meta("closable"):
				_close_dialog()
			else:
				_cancel_mode()
		KEY_ENTER, KEY_KP_ENTER:
			if dialog == null:
				_on_button("end")
		KEY_F5:
			if core != null:
				if Bridge.save_game(QUICK_SLOT):
					_hide_save_failure()
					core.add_log(("（試遊用の枠にすばやくセーブしました：スロット %d。通常プレイのセーブは変わりません）" if Bridge.trial_play
						else "（すばやくセーブしました：スロット %d）") % QUICK_SLOT)
					_refresh()
				else:
					_show_save_failure()
		KEY_F9:
			if core != null and FileAccess.file_exists(Bridge.save_path(QUICK_SLOT)):
				_load_slot(QUICK_SLOT)


# ---------- 小さな画面（ダイアログ） ----------
func _open_dialog(title: String, w := 760, closable := true) -> VBoxContainer:
	_remove_dialog()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dialog_layer.add_child(dim)
	dialog = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.14, 0.12, 0.98)
	sb.border_color = Color(0.75, 0.62, 0.4)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	dialog.add_theme_stylebox_override("panel", sb)
	dialog.custom_minimum_size = Vector2(w, 0)
	dialog.set_meta("dim", dim)
	if closable:
		dialog.set_meta("closable", true)
	dialog_layer.add_child(dialog)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	dialog.add_child(vb)
	var tl := Label.new()
	tl.text = title
	tl.add_theme_font_size_override("font_size", 28)
	tl.add_theme_color_override("font_color", Color(1, 0.9, 0.65))
	vb.add_child(tl)
	vb.add_child(HSeparator.new())
	if closable:
		vb.set_meta("close_row", true)
	_refresh_buttons()
	return vb


func _finish_dialog(vb: VBoxContainer) -> void:
	if vb.has_meta("close_row"):
		var b := Button.new()
		b.text = "閉じる [Esc]"
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(_close_dialog)
		vb.add_child(b)
	# 真ん中に置く（中身の大きさが決まってから）
	await get_tree().process_frame
	if dialog != null and is_instance_valid(dialog):
		dialog.reset_size()
		dialog.position = (Vector2(1920, 1080) - dialog.size) / 2.0


# 閉じる（タイトルの前なら、タイトルに戻る）
func _close_dialog() -> void:
	Audio.se("ui_cancel")
	_remove_dialog()
	if core == null:
		_open_entry_title()


func _remove_dialog() -> void:
	if dialog != null:
		var dim = dialog.get_meta("dim")
		if is_instance_valid(dim):
			dim.queue_free()
		dialog.queue_free()
		dialog = null
	_refresh()


func _label(vb: Container, text: String, size := 19, col := Color(0.92, 0.9, 0.85)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	vb.add_child(l)
	return l


func _button(vb: Container, text: String, cb: Callable, disabled := false, tip := "") -> Button:
	var b := Button.new()
	b.pressed.connect(func(): Audio.se("ui_decide"))
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.disabled = disabled
	b.tooltip_text = tip
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	vb.add_child(b)
	return b


# ---------- タイトル（勢力を選んで始める・続きから） ----------
func _open_entry_title() -> void:
	var game := GameCatalog.game(Bridge.game_profile)
	if game.is_empty() or not _workshop_scenario.is_empty():
		_open_title()
		return
	_show_game_title_background(game)
	_music()
	var vb := _open_dialog(String(game.name), 650, false)
	_button(vb, "はじめから", _open_game_factions.bind(game)).name = "GameMenuNew"
	_button(vb, "続きから", _open_slots.bind(false, true)).name = "GameMenuContinue"
	_button(vb, "設定", _open_settings)
	_button(vb, "ヘルプ", _open_help)
	_button(vb, "ゲーム選択へ戻る", func(): get_tree().change_scene_to_file(GameLauncher)).name = "GameMenuSelect"
	_finish_dialog(vb)
	_focus_game_menu(vb)


# 作品のタイトルでは、戦略画面の上にそのゲームの絵を敷く。
func _show_game_title_background(game: Dictionary) -> void:
	if _game_title_backdrop == null:
		_game_title_backdrop = TextureRect.new()
		_game_title_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_game_title_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_game_title_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_game_title_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_game_title_backdrop)
		move_child(_game_title_backdrop, dialog_layer.get_index())
	var path: String = game.background
	_game_title_backdrop.texture = GameCatalog.picture(path)
	_game_title_backdrop.visible = _game_title_backdrop.texture != null



func _open_game_factions(game: Dictionary) -> void:
	var has_people: bool = game.factions.any(func(role: Dictionary): return role.get("kind") == "person")
	var vb := _open_dialog("勢力・人材を選ぶ" if has_people else "勢力を選ぶ", 710, false)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var game_id: String = game.id
	for faction: Dictionary in game.factions:
		var choices := GameCatalog.choices(game_id, faction.id)
		if choices.is_empty():
			continue
		var caption := String(faction.name) + ("（人材）" if faction.get("kind") == "person" else "")
		var button := _button(list, caption, _open_game_scenarios.bind(game, faction, choices))
		button.name = "GameFaction_" + String(faction.id)
		var color: String = faction.get("color", "")
		if Color.html_is_valid(color):
			button.add_theme_color_override("font_color", Color.html(color).lightened(0.3))
	scroll.custom_minimum_size.y = minf(565.0, list.get_combined_minimum_size().y)
	_button(vb, "戻る", _open_entry_title)
	_finish_dialog(vb)
	_focus_game_menu(vb)


func _open_game_scenarios(game: Dictionary, faction: Dictionary, choices: Array[Dictionary]) -> void:
	if choices.size() == 1:
		_start_catalog_scenario(game.id, choices[0])
		return
	var vb := _open_dialog("%sのシナリオを選ぶ" % faction.name, 710, false)
	for choice: Dictionary in choices:
		var button := _button(vb, String(choice.name), _start_catalog_scenario.bind(game.id, choice))
		button.name = "GameScenario_" + String(choice.id)
	_button(vb, "勢力選びへ戻る", _open_game_factions.bind(game))
	_finish_dialog(vb)
	_focus_game_menu(vb)


# タイトルの背後にある戦略画面へキーボードの選択を移さない。
func _focus_game_menu(menu: Container) -> void:
	var choices: Array[Node] = menu.find_children("*", "Button", true, false)
	for index: int in choices.size():
		var button := choices[index] as Button
		button.focus_next = button.get_path_to(choices[(index + 1) % choices.size()])
		button.focus_previous = button.get_path_to(choices[posmod(index - 1, choices.size())])
		button.focus_neighbor_top = button.focus_previous
		button.focus_neighbor_bottom = button.focus_next
	if choices.is_empty():
		return
	var first := choices[0] as Button
	await get_tree().process_frame
	if is_instance_valid(first) and first.is_inside_tree() and first.is_visible_in_tree():
		first.grab_focus()


func _start_catalog_scenario(game_id: String, choice: Dictionary) -> void:
	_guard_discard(_start_catalog_scenario_now.bind(game_id, choice))


func _start_catalog_scenario_now(game_id: String, choice: Dictionary) -> void:
	var scenario := GameCatalog.load_scenario(game_id, choice.id)
	var registered := GameCatalog.Portable.valid_game_id(game_id)
	var portable := GameCatalog.work_identity(game_id, choice.id)
	if scenario.is_empty() or (registered and portable.is_empty()):
		var vb := _open_dialog("シナリオを読み込めません", 640, false)
		_label(vb, String(choice.name))
		_button(vb, "タイトルへ戻る", _open_entry_title)
		_finish_dialog(vb)
		return
	# 標準のセーブは元の形式で、標準のシナリオを埋め込まない。ゲームの一覧から選んだ作品は試遊ではない。
	Bridge.trial_play = false
	_workshop_scenario = {} if game_id == "standard" and choice.id == "standard" else scenario
	_workshop_portable_work = portable
	_workshop_session = {}
	Bridge.game_scenario_id = choice.id if registered else ""
	_start_new(String(choice.faction), String(choice.get("person", "")))


func _open_title() -> void:
	if is_instance_valid(_game_title_backdrop):
		_game_title_backdrop.hide()
	var vb := _open_dialog("試作09　戦略画面の雛形", 820, false)
	var tmp = StrategyData.make_core(_workshop_scenario)
	var person_starts: Array = tmp.scenario.get("person_starts", [])
	var prompt := "どの勢力で遊びますか？（行動順の値が大きいほど、毎月早く動けます）" if person_starts.is_empty() else "遊ぶ勢力または人材を選んでください。"
	_label(vb, "%s\n%s" % [tmp.scenario["name"], prompt])
	var scroll := ScrollContainer.new()
	scroll.name = &"FactionStartScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	vb.add_child(scroll)
	var choices := VBoxContainer.new()
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_theme_constant_override("separation", 10)
	scroll.add_child(choices)
	for f in tmp.scenario["factions"]:
		if bool(f.get("neutral", false)) or bool(f.get("dormant", false)):
			continue
		var bases: int = 0
		for b in tmp.scenario["bases"]:
			if b["owner"] == f["id"]:
				bases += 1
		var b := _button(choices, "%s　（拠点 %d・お金 %d・行動順の値 %d）" % [f["name"], bases, int(f["money"]), int(f["initiative"])], _start_new.bind(String(f["id"])))
		b.name = "FactionStart_" + String(f["id"])
		b.add_theme_color_override("font_color", Color(String(f["color"])).lightened(0.4))
		var icon_path := String(f.get("crest", f.get("flag", "")))
		if not icon_path.is_empty():
			b.icon = FactionArt.read_image("res://data/strategy/scenario.json", icon_path)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 44)
		var description := String(f.get("description", ""))
		if not description.is_empty():
			var details := _label(choices, description, 17)
			details.name = "FactionDescription_" + String(f["id"])
			details.max_lines_visible = 3
			details.mouse_filter = Control.MOUSE_FILTER_PASS
			details.tooltip_text = description
	if not person_starts.is_empty():
		choices.add_child(HSeparator.new())
		_label(choices, "人材本人で遊ぶ", 19)
		var people := {}
		for person: Dictionary in tmp.scenario["persons"]:
			people[person.id] = person
		var factions := {}
		for f: Dictionary in tmp.scenario["factions"]:
			factions[f.id] = f.name
		for id: String in person_starts:
			var person: Dictionary = people.get(id, {})
			if person.is_empty():
				continue
			var allegiance: String = factions.get(person.get("faction", ""), "在野")
			var start_button := _button(choices, "%s　（%s）" % [person.name, allegiance], _start_new.bind("", id))
			start_button.name = "PersonStart_" + id
	scroll.visible = choices.get_child_count() > 0
	scroll.custom_minimum_size.y = minf(240.0, choices.get_combined_minimum_size().y)
	vb.add_child(HSeparator.new())
	_button(vb, "続きから（ロード）", func(): _open_slots(false, true))
	_button(vb, "戦略地図を作る", _open_strategy_workshop)
	_button(vb, "水路の街の見本を遊ぶ", _open_city_workshop)
	_button(vb, "木橋の戦いの見本を遊ぶ", _open_city_workshop.bind(true))
	_button(vb, "水門の夜の見本を遊ぶ", _open_city_workshop.bind(false, true))
	_button(vb, "「潮を越えて、石の砦へ」を遊ぶ", _open_builtin_story_file.bind(HARBOR_CAMPAIGN))
	_button(vb, "「返し潮の灯台」を遊ぶ", _open_builtin_story_file.bind(RETURNING_TIDE_CAMPAIGN))
	if not _workshop_scenario.is_empty():
		_button(vb, "標準のシナリオへ", _request_standard_scenario).name = "ToStandardScenario"
	_button(vb, "設定", _open_settings)
	_button(vb, "サウンドテスト", func(): get_tree().change_scene_to_file("res://scenes/sound_test.tscn"))
	_button(vb, "ヘルプ", _open_help)
	_finish_dialog(vb)


# 未保存の作品を試遊中に持っているときは、捨てる前に確かめる。
func _request_standard_scenario() -> void:
	_guard_discard(_discard_workshop_scenario)


# 引き継ぎ（試遊中の作品）を捨てる処理の共通の入口。未保存なら確認し、そうでなければそのまま続ける。
func _guard_discard(next: Callable) -> void:
	if not bool(_workshop_session.get("dirty", false)):
		next.call()
		return
	var vb := _open_dialog("保存していない変更", 640, false)
	var message := _label(vb, "保存していない変更があります。捨てて進みますか？")
	message.name = "DiscardMessage"
	_button(vb, "捨てて進む", next).name = "DiscardConfirm"
	_button(vb, "このまま残す", _cancel_discard).name = "DiscardCancel"
	_finish_dialog(vb)


# 取り消し：何も変えず、確認の前の画面へ戻る。
func _cancel_discard() -> void:
	if core == null:
		_open_entry_title()
	else:
		_remove_dialog()


func _discard_workshop_scenario() -> void:
	Bridge.trial_play = false
	_workshop_scenario = {}
	_workshop_portable_work = {}
	_workshop_session = {}
	_open_title()


func _open_city_workshop(with_bridge := false, with_watergate := false) -> void:
	_guard_discard(_open_city_workshop_now.bind(with_bridge, with_watergate))


func _open_city_workshop_now(with_bridge: bool, with_watergate: bool) -> void:
	var id := "watergate" if with_watergate else ("bridge" if with_bridge else "city")
	var scenario := GameCatalog.load_scenario("examples", id)
	if not scenario.is_empty():
		_open_builtin_story_now(scenario)


# 新作と見本は同じ勢力選択へ渡す。
func _open_builtin_story_file(path: String) -> void:
	_guard_discard(_open_builtin_story_file_now.bind(path))


func _open_builtin_story_file_now(path: String) -> void:
	var scenario = DataLoader.load_json(path)
	if scenario is Dictionary:
		_open_builtin_story_now(scenario)


# ゲームに入っている作品に、直前に開いた持ち運び情報を引き継がない。
func _open_builtin_story(scenario: Dictionary) -> void:
	_guard_discard(_open_builtin_story_now.bind(scenario))


func _open_builtin_story_now(scenario: Dictionary) -> void:
	Bridge.trial_play = false
	_workshop_scenario = scenario
	_workshop_portable_work = {}
	_workshop_session = {}
	_open_title()


func _open_strategy_workshop(from_launcher := false) -> void:
	var workshop := StrategyMapEditor.new()
	workshop.initial_data = _workshop_scenario
	workshop.initial_portable_work = _workshop_portable_work
	workshop.initial_session = _workshop_session
	workshop.close_requested.connect(_on_workshop_closed.bind(workshop, from_launcher))
	workshop.play_requested.connect(func(data: Dictionary):
		_workshop_scenario = data
		_workshop_portable_work = workshop.portable_work
		_workshop_session = workshop.work_session()
		Bridge.trial_play = true  # #1275：試遊の保存は試遊用の枠へ
		workshop.queue_free()
		_open_title())
	add_child(workshop)


# 制作画面を閉じる。保存済みで閉じたときは、引き継ぎを最新の保存内容へ更新する（古い未保存の印を残さない）。
func _on_workshop_closed(workshop: Control, from_launcher: bool) -> void:
	if not _workshop_session.is_empty() and not bool(workshop.work_session().get("dirty", true)):
		_workshop_scenario = workshop.doc.data.duplicate(true)
		_workshop_portable_work = workshop.portable_work.duplicate(true)
		_workshop_session = workshop.work_session()
	workshop.queue_free()
	if from_launcher:
		get_tree().change_scene_to_file(GameLauncher)


func _start_new(fid: String, person_id := "") -> void:
	if is_instance_valid(_game_title_backdrop):
		_game_title_backdrop.hide()
	_base_compare.reset()
	_unit_chips.reset_portraits()
	core = StrategyData.make_core(_workshop_scenario)
	_faction_flags.clear()
	core.portable_work = _workshop_portable_work
	for f in core.scenario["factions"]:
		f["player"] = person_id.is_empty() and f["id"] == fid
	core.new_game(int(Time.get_unix_time_from_system()) % 1000000, person_id)
	Bridge.core = core
	if _personal_campaign():
		_focus_player_person()
	else:
		selected_base = String(core.faction(fid).get("capital", ""))
	game_over_shown = false
	_close_dialog()
	if core.is_player_turn():
		_on_player_turn_start()
	var intro: String
	if person_id.is_empty():
		intro = core.scenario.get("intro_events", {}).get(fid, "")
	else:
		intro = core.scenario.get("person_intro_events", {}).get(person_id, "")
	if not intro.is_empty():
		_open_story(intro)


func _after_load() -> void:
	if is_instance_valid(_game_title_backdrop):
		_game_title_backdrop.hide()
	_base_compare.reset()
	_unit_chips.reset_portraits()
	core = Bridge.core
	_faction_flags.clear()
	mode = ""
	picked = []
	waiting_player = false
	game_over_shown = false
	if _personal_campaign():
		_focus_player_person()
	elif not core.is_base_visible(selected_base):
		selected_base = ""
	_close_story()
	_close_dialog()
	if core.is_player_turn():
		_on_player_turn_start()
	_refresh()
	if core.story.get("battle_won") is bool:
		_resume_story_battle()
	elif not core.story.is_empty() and not core.story.get("waiting", false):
		_open_story(String(core.story.event), core.story)


# 記録した勝敗を物語に一度渡す。領地や経験値は戦闘を終えた時点で反映済み。
func _resume_story_battle() -> void:
	var won: bool = core.story["battle_won"]
	core.story.erase("battle_won")
	var withdrew := bool(core.story.get("battle_withdrew", false))
	core.story.erase("battle_withdrew")
	var timed_out := bool(core.story.get("battle_timed_out", false))
	core.story.erase("battle_timed_out")
	var signals: Variant = core.story.get("battle_signals", [])
	core.story.erase("battle_signals")
	var people: Variant = core.story.get("battle_people", {})
	core.story.erase("battle_people")
	_open_story(String(core.story.get("event", "")), core.story, won, {}, withdrew, timed_out,
		signals if signals is Array else [], people if people is Dictionary else {})


func _open_story(id: String, previous := {}, outcome: Variant = null, carried := {}, withdrew := false,
		timed_out := false, signals: Array = [], people: Dictionary = {}) -> void:
	var event: Dictionary = {}
	for candidate: Dictionary in core.scenario.get("events", []):
		if candidate.id == id:
			event = candidate
			break
	if event.is_empty():
		core.story = {}
		return
	if previous.is_empty():
		core.mark_automatic_event_started(event)
	_story_view = StoryView.new()
	_story_view.apply_player_audio_settings = true
	_story_view.flow.world_state = _story_condition_world
	_story_view.flow.apply_world_changes = _apply_story_world_changes
	_story_view.project = core.scenario
	var portable_id: String = core.portable_work.get("id", "")
	if not portable_id.is_empty():
		_story_view.dialogue_work_id = "portable:" + portable_id
	elif not String(core.portable_work.get("sha256", "")).is_empty():
		_story_view.dialogue_work_id = "package:" + String(core.portable_work.sha256)
	add_child(_story_view)
	_story_view.changed.connect(func(state: Dictionary): core.story = state)
	_story_view.battle_requested.connect(func(target: String):
		if not core.is_base_visible(target):
			# #1270：閉じるだけで物語が消えないよう、原因と戻り先を示す。勝敗は記録しない。
			_story_view.show_blocked_battle(_blocked_battle_reason(target))
			return
		core.story["waiting"] = true
		core.story["base"] = target
		_close_story()
		hint.text = "出撃先：%s" % core.bases.get(target, {}).get("name", target))
	_story_view.abandoned.connect(_abandon_story.bind(String(event.get("name", id))))
	_story_view.finished.connect(func():
		var exit := _story_view.flow.chapter_exit(event)
		var next: String = exit.get("event", "")
		core.story = {}
		_close_story()
		if not next.is_empty():
			_open_story(next, {}, null, exit.get("facts", {})))
	var facts := carried.merged({"faction": core.player_faction()}, true)
	_story_view.begin(event, facts, previous)
	if outcome is bool:
		_story_view.resolve_battle(outcome, withdrew, timed_out, signals, people)


# 勢力・所属、街、道の表示を台本を閉じる前から最新にそろえる。
func _apply_story_world_changes(changes: Dictionary) -> String:
	var problem: String = core.apply_world_changes(changes)
	if problem.is_empty():
		_refresh()
	return problem


# 分岐の時点で読むため、出撃前の拠点や人材を再開データに持ち越さない。
func _story_condition_world() -> Dictionary:
	return StoryView.Flow.world_facts(core.bases.values(), core.persons.values(),
		{"year": core.year, "month": core.month, "season": core.season().get("id"), "round": core.round_no},
		core.factions, core.faction_relations, core.timed_truces,
		StoryView.Flow.road_facts(core.road_pairs(), core.roads), core.chapter_values, core.retreat_route_status())


# #1270：出撃できない理由を、拠点の名前と次にできることで伝える。
func _blocked_battle_reason(target: String) -> String:
	var place: String = "出撃先の拠点「%s」" % core.bases[target].get("name", target) if core.bases.has(target) \
		else "出撃先の拠点「%s」" % target
	var cause := "はまだ公開されていないため、出撃できません。" if core.bases.has(target) else "が見つからないため、出撃できません。"
	return place + cause + "\n作品の設定で、この場面より前に拠点を公開する処理が抜けている可能性があります。" \
		+ "\n［戦闘の場面に戻る］は何も変えずに戻ります。［物語を中断して戦略地図へ］は勝敗を記録せず、この物語の続きは進みません。"


# #1270：出撃できない戦闘場面から、勝ち負けを偽らずに物語だけを終える。次章へは進まない。
# #1249：選べる選択肢がない場面からも同じ道で終える。
func _abandon_story(title: String) -> void:
	var scene: Dictionary = _story_view.flow.current() if is_instance_valid(_story_view) else {}
	if scene.get("kind") == "choice":
		# #1249：選べる選択肢が1つもない場面から中断したとき。
		var scene_name := str(scene.get("title", ""))
		if scene_name.is_empty():
			scene_name = str(scene.get("id", ""))
		core.add_log("物語「%s」を中断した（選択肢の場面「%s」に選べる選択肢がないため）" % [title, scene_name])
	else:
		var target: String = String(scene.get("base", ""))
		core.add_log("物語「%s」を中断した（出撃先の拠点「%s」に出撃できないため）" % [title,
			core.bases.get(target, {}).get("name", target)])
	core.story = {}
	_close_story()
	hint.text = "物語を中断しました。戦略地図の操作に戻ります。"


func _close_story() -> void:
	if is_instance_valid(_story_view):
		_story_view.queue_free()
		_story_view = null
	_refresh()


# ---------- 戦闘 ----------
func _open_battle_dialog(at: Dictionary, side: String, auto_on_open := true) -> void:
	var vb := _open_dialog("戦闘：%s" % core.bases[at["to"]]["name"], 860, false)
	var stage := StrategyBattle.build_stage(core, at, side)
	var att: Array = at["attackers"].map(func(id): return core.persons[id])
	var dfn: Array = at["defenders"].map(func(id): return core.persons[id])
	_label(vb, "%s が %s から攻めてきた" % [core.faction_name(at["attacker"]), core.bases[at["from"]]["name"]] if side == "defend" else "%s へ出撃する" % core.bases[at["to"]]["name"], 22)
	_label(vb, "季節：%s　天気：%s　地図：%s" % [core.season()["name"], core.weather_name(core.weather_of_base(at["to"])), stage["map"].get_file()], 18, Color(0.8, 0.85, 1))
	var scroll := ScrollContainer.new()
	scroll.name = "SortieSquads"
	var tallies := [0, 0]
	var people := [0, 0]
	for squad: Dictionary in stage.squads:
		var team := int(squad["team"])
		var troops: Array = squad["troops"]
		var count := int(troops[0]["count"]) if not troops.is_empty() else 0
		tallies[team] += 58 + int(FormationStrip.CELL.y) * ceili(float(count + 1) / FormationStrip.COLUMNS)
		people[team] += 1
		for troop: Dictionary in troops:
			people[team] += int(troop.count)
	scroll.custom_minimum_size.y = minf(460, 76 + maxi(tallies[0], tallies[1]))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var hb := HBoxContainer.new()
	hb.name = "SortieSquadColumns"
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 24)
	scroll.add_child(hb)
	var slot := 0
	var support: Dictionary = at.get("reinforcements", {})
	for e in [["攻め：" + core.faction_name(at["attacker"]), att], ["守り：" + core.faction_name(at["defender"]), dfn]]:
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 380
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(col)
		_label(col, e[0], 20, Color(1, 0.9, 0.6))
		if not e[1].is_empty():
			var team: int = stage.squads[slot].team
			var total := _label(col, "%d 部隊・%d 人" % [e[1].size(), people[team]], 17)
			total.name = "SortieSideTotal" + str(team)
		_label(col, "強さの見積もり %.0f" % core.power_of(e[1]), 16, Color(0.7, 0.7, 0.7))
		for p: Dictionary in e[1]:
			var origin: String = support.get(p.id, "")
			if not origin.is_empty():
				_label(col, "援軍　" + String(core.bases[origin].name), 16, Color(0.60, 0.86, 0.80))
			_add_sortie_squad(col, p, stage.squads[slot])
			slot += 1
	vb.add_child(HSeparator.new())
	if not _personal_campaign():
		var options: Dictionary = core.reinforcement_options(at, side)
		if not options.is_empty():
			var can_select := options.values().any(func(option: Dictionary) -> bool: return option.problem.is_empty())
			var caption := "援軍を選ぶ…" if can_select else "援軍を出せない理由を見る…"
			var select := _button(vb, caption, _open_reinforcements.bind(at, side, options))
			select.name = "SortieChooseReinforcements"
		else:
			_label(vb, "戦場につながる自勢力・同盟の別拠点に部隊がいません。").name = "SortieNoReinforcements"
	_button(vb, "戦う（戦闘画面へ）", _fight.bind(at, stage))
	_button(vb, "おまかせ（画面を出さずに計算で決着）", _auto_battle.bind(at, stage))
	if side == "attack":
		_button(vb, "やめる", func():
			_close_dialog())
	_finish_dialog(vb)
	if auto_on_open and bool(Bridge.setting("auto_battle_default", false)):
		_auto_battle(at, stage)


func _open_reinforcements(at: Dictionary, side: String, options: Dictionary) -> void:
	var selected := {}
	var ids_by_origin := {}
	var available_by_origin := {}
	var previous: Dictionary = at.get("reinforcements", {})
	for id: String in options:
		var option: Dictionary = options[id]
		var origin: String = option.origin
		ids_by_origin.get_or_add(origin, []).append(id)
		if not option.problem.is_empty():
			continue
		available_by_origin[origin] = int(available_by_origin.get(origin, 0)) + 1
		if previous.has(id):
			selected[id] = origin
	var can_select := not available_by_origin.is_empty()
	var vb := _open_dialog("援軍を選ぶ" if can_select else "援軍を出せない理由", 840, false)
	_label(vb, "戦場につながる自勢力・同盟の拠点から選びます。戦闘後は出発地へ戻ります。" if can_select
		else "この出撃に参加できる援軍はいません。各部隊の理由を確認できます。")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 470
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var summary := _label(vb, "")
	summary.name = "SortieReinforcementSummary"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.visible = can_select
	var confirm := _button(vb, "選んだ援軍で戻る", func() -> void:
		var revised: Dictionary = core.with_reinforcements(at, side, selected.keys())
		if not revised.is_empty():
			_open_battle_dialog(revised, side, false))
	confirm.name = "SortieApplyReinforcements"
	confirm.visible = can_select
	_button(vb, "変更せずに戻る" if can_select else "戻る", _open_battle_dialog.bind(at, side, false))
	var origin_limit: int = core.sortie_limit(true)
	var origin_headings := {}
	var update_summary := func() -> void:
		var count := {}
		for base: String in selected.values():
			count[base] = int(count.get(base, 0)) + 1
		var problem: String = core.reinforcement_limit_problem(selected)
		confirm.disabled = not problem.is_empty()
		summary.text = "%d 部隊・%d / %d 拠点" % [selected.size(), count.size(), core.REINFORCEMENT_BASE_LIMIT]
		if confirm.disabled:
			summary.text += "　" + problem
		for base: String in origin_headings:
			var heading: Label = origin_headings[base][0]
			heading.text = "%s\n選択 %d / %d 部隊" % [origin_headings[base][1], count.get(base, 0), origin_limit]
	for base: String in core.base_order:
		var ids: Array = ids_by_origin.get(base, [])
		if ids.is_empty():
			continue
		var available: int = available_by_origin.get(base, 0)
		var row := HBoxContainer.new()
		list.add_child(row)
		var heading_text := "%s ／ %s　" % [core.faction_name(core.bases[base].owner), core.bases[base].name]
		heading_text += "%d 部隊" % available if available == ids.size() else "参加できる %d / %d 部隊" % [available, ids.size()]
		var heading := _label(row, heading_text, 20, Color(1, 0.9, 0.6))
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if origin_limit > 0:
			heading.name = "ReinforcementOriginLimit_" + base
			heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			origin_headings[base] = [heading, heading_text]
		var checks := {}
		if available > 0:
			var select_label := "拠点の全隊を選ぶ" if available == ids.size() else "参加できる全隊を選ぶ"
			var select_all := _button(row, select_label,
				_select_reinforcement_base.bind(base, checks, selected, update_summary, true))
			select_all.name = "ReinforcementSelectBase_" + base
			var clear_all := _button(row, "拠点の選択を解除",
				_select_reinforcement_base.bind(base, checks, selected, update_summary, false))
			clear_all.name = "ReinforcementClearBase_" + base
		for id: String in ids:
			var person: Dictionary = core.persons[id]
			var problem: String = options[id].problem
			var pick := CheckBox.new()
			pick.name = "Reinforcement_" + id
			pick.disabled = not problem.is_empty()
			pick.tooltip_text = problem if pick.disabled else "この部隊を援軍にする"
			if not pick.disabled:
				pick.button_pressed = selected.has(id)
				checks[id] = pick
				pick.toggled.connect(func(enabled: bool) -> void:
					if enabled:
						selected[id] = base
					else:
						selected.erase(id)
					update_summary.call())
			_add_formation(list, person, person.leader, person.troop, int(person.troops), 0, pick, problem)
	update_summary.call()
	_finish_dialog(vb)


# 拠点一括は各ボタンの見た目と選択を揃え、集計を一回だけ更新する。
func _select_reinforcement_base(base: String, checks: Dictionary, selected: Dictionary,
		update: Callable, enabled: bool) -> void:
	for id: String in checks:
		var pick: CheckBox = checks[id]
		pick.set_pressed_no_signal(enabled)
		if enabled:
			selected[id] = base
		else:
			selected.erase(id)
	update.call()


# 出撃確認は戦闘へ実際に渡す隊長・兵種・兵数・陣営を使う。
func _add_sortie_squad(col: VBoxContainer, person: Dictionary, squad: Dictionary) -> void:
	col.add_child(HSeparator.new())
	var troops: Array = squad["troops"]
	var troop: Dictionary = troops[0] if not troops.is_empty() else {}
	_add_formation(col, person, String(squad["leader"]), String(troop.get("type", "")),
		int(troop.get("count", 0)), int(squad["team"]))


# 名前と兵数の下に1人ずつ並べる。チップを指すと誰の絵か分かる。
func _add_formation(parent: VBoxContainer, person: Dictionary, leader: String, troop: String,
		troops: int, team: int, pick: CheckBox = null, problem := "") -> void:
	var troop_name: String = core.troop_name(troop) if troops > 0 else ""
	var summary := "%s ×%d" % [troop_name, troops] if troops > 0 else "兵 0人"
	var title := "%s　%s" % [person["name"], summary]
	if pick == null:
		_label(parent, title, 17)
	else:
		pick.text = title
		if problem.is_empty():
			parent.add_child(pick)
		else:
			var row := HBoxContainer.new()
			parent.add_child(row)
			row.add_child(pick)
			var reason := _label(row, problem, 16, Color(1, 0.78, 0.47))
			reason.name = "ReinforcementReason_" + String(person.id)
			reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var strip := FormationStrip.new()
	strip.name = "FormationStrip"
	strip.setup(_unit_chips.texture(core.unit_defs, leader, team),
		_unit_chips.texture(core.unit_defs, troop, team) if troops > 0 else null,
		String(person["name"]), core.troop_name(leader), troop_name, int(person["level"]), troops)
	parent.add_child(strip, true)


func _fight(at: Dictionary, stage: Dictionary) -> void:
	Audio.se("army")
	Bridge.battle_request = {"attack": at, "stage": stage}
	Bridge.battle_result = {}
	Bridge.battle_save_id = ""
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _auto_battle(at: Dictionary, stage: Dictionary) -> void:
	var vb := _open_dialog("おまかせで戦っています……", 600, false)
	_label(vb, "しばらくお待ちください")
	_finish_dialog(vb)
	await get_tree().process_frame
	await get_tree().process_frame
	var res := StrategyBattle.run_auto(stage)
	_show_result(at, res)


func _apply_returned_battle() -> void:
	var at: Dictionary = Bridge.battle_request["attack"]
	var res: Dictionary = Bridge.battle_result
	var saved_id: String = Bridge.battle_save_id
	Bridge.battle_request = {}
	Bridge.battle_result = {}
	Bridge.battle_save_id = ""
	_show_result(at, res)
	if not Bridge.finish_battle_slot(saved_id):
		core.add_log("（戦闘を終えた状態を保存枠に書けませんでした）")


func _show_result(at: Dictionary, res: Dictionary) -> void:
	var before := {}
	for id in at["attackers"] + at["defenders"]:
		before[id] = int(core.persons[id]["troops"])
	core.apply_battle(at, res)
	waiting_player = false
	var pf: String = core.player_faction()
	var player_att := _player_in_battle_side(at, true)
	var won: bool = (String(res["winner"]) == "attack") == player_att
	var timed_out := bool(res.get("timeout", false))
	if player_att or _player_in_battle_side(at, false):
		var withdrew := bool(res.get("retreat", false)) and not timed_out
		var signals: Array = res.get("battle_signals", [])
		var people: Dictionary = res.get("battle_people", {})
		core.last_battle_facts = {"battle": "win" if won and not withdrew else "lose",
			"battle_withdrawn": withdrew, "battle_timed_out": timed_out,
			"battle_signals": signals.duplicate(), "battle_people": people.duplicate()}
		var choices: Dictionary = res.get("choice_results", {})
		if not choices.is_empty():
			core.last_battle_facts["choice_results"] = choices.duplicate()
		_record_story_battle(at["to"], won, withdrew, timed_out, signals, people, choices)
	if won:
		Audio.stinger("fanfare", {"sync": "beat"})
	# 相打ち（両軍が同じ刻みに全滅、#1791）は時間切れと同じく守り側の勝ち。文言だけ分ける。
	var mutual := timed_out and bool(res.get("mutual", false))
	var verdict := "勝利！" if won else "敗北……"
	if mutual:
		verdict = "相打ち　防衛成功" if won else "相打ち　攻め側は拠点を取れず"
	elif timed_out:
		verdict = "時間切れ　防衛成功" if won else "時間切れ　攻め側は引き上げ"
	var vb := _open_dialog(verdict + "　%s の戦い" % core.bases[at["to"]]["name"], 760)
	if mutual:
		_label(vb, "両軍が同時に全滅しました。守り側の勝ちとなり、攻め側は拠点を取れません。", 20, Color(1, 0.85, 0.65))
	elif timed_out:
		_label(vb, "守り側が拠点を維持し、攻め側の生存兵は出撃元へ戻りました。", 20, Color(1, 0.85, 0.65))
	elif res.get("retreat", false):
		_label(vb, "退却しました", 20, Color(1, 0.7, 0.6))
	var participants: Array = at["attackers"] + at["defenders"]
	var displaced: Array = at["defenders"] if res["winner"] == "attack" else []
	var reserves: Dictionary = at.get("reinforcements", {})
	var rows := vb
	if participants.size() > 12:
		var scroll := ScrollContainer.new()
		scroll.name = "BattleResultUnits"
		scroll.custom_minimum_size.y = 450
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		vb.add_child(scroll)
		rows = VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(rows)
	for id in participants:
		var p: Dictionary = core.persons[id]
		if id in res.get("undeployed_reserves", []):
			_label(rows, "%s　未到着" % p.name, 18)
			continue
		var s: Dictionary = res["survivors"].get(id, {"leader": true, "troops": before[id]})
		var outcome := ""
		if s.get("withdrawn", false):
			outcome = "　部隊が撤退" if s["leader"] else "　隊長が倒れ、生存兵が撤退"
		elif not s["leader"]:
			outcome = "　隊長が倒れ、生き残った兵は帰還" if int(s["troops"]) > 0 else "　隊長が倒れた"
		if id in displaced and not reserves.has(id):
			if p.base == at["to"] and p.faction.is_empty():
				outcome += "　退却先なし"
			elif p.base != at["to"] and core.bases.has(p.base):
				outcome += "　退却先：%s" % core.bases[p.base].name
		_label(rows, "%s（%s）　兵 %d → %d%s" % [p["name"], core.faction_name(String(p["faction"])) if p["faction"] != "" else "在野", before[id], int(s["troops"]), outcome], 18)
		var form: Dictionary = res.get("awakenings", {}).get(id, {})
		if not form.is_empty() and p.leader == form.get("unit") and p.get("battle_skill", "") == form.get("skill"):
			_label(rows, "　%sの変身を引き継ぐ　%s" % [p.name, core.troop_name(p.leader)], 18, Color(0.65, 0.9, 1.0))
		if res.get("skill_changes", {}).has(id):
			_label(rows, "　%sの技が変わる（戦闘の後も残る）" % p.name, 18, Color(0.65, 0.9, 1.0))
		_add_class_change_rows(rows, String(id), res, pf)
	_label(vb, "%s の持ち主：%s" % [core.bases[at["to"]]["name"], core.faction_name(String(core.bases[at["to"]]["owner"]))], 20, Color(1, 0.9, 0.6))
	if _personal_campaign():
		_focus_player_person()
	else:
		selected_base = at["to"] if String(core.bases[at["to"]]["owner"]) == pf else at["from"] if core.bases[at["from"]]["owner"] == pf else selected_base
	_finish_dialog(vb)


# 戦果の画面の転職の行（成長③ #1361）。兵の自動転職と CPU の隊長の転職は結果を出すだけ。
#   プレイヤーの勢力の隊長が転職できるなら「転職する」（転職先が複数なら転職先ごと）と「しない」を出す。
#   しない・選ばずに閉じたときは何もしない（次の戦果でまた聞く）。
func _add_class_change_rows(rows: Container, pid: String, res: Dictionary, pf: String) -> void:
	var p: Dictionary = core.persons[pid]
	for moved: Array in res.get("troop_changes", {}).get(pid, []):
		_label(rows, "　%sの兵：%s%d人が%sになった" % [p.name, core.troop_name(moved[0]), int(moved[2]),
			core.troop_name(moved[1])], 18, Color(0.75, 1.0, 0.75))
	var done: Variant = res.get("class_changes", {}).get(pid)
	if done is Array:
		_label(rows, "　%sが%sから%sに転職した" % [p.name, core.troop_name(done[0]), core.troop_name(done[1])],
			18, Color(0.75, 1.0, 0.75))
	if pf.is_empty() or String(p.get("faction", "")) != pf:
		return
	var options: Array = core.class_change_options(pid)
	if options.is_empty():
		return
	var box := VBoxContainer.new()
	box.name = "ClassChange_" + pid
	rows.add_child(box)
	var names: Array = options.map(func(u: String) -> String: return core.troop_name(u))
	_label(box, "　%sは転職できます：%s→%s" % [p.name, core.troop_name(String(p.leader)), "／".join(names)],
		18, Color(1.0, 0.9, 0.55))
	var line := HBoxContainer.new()
	box.add_child(line)
	for unit: String in options:
		var text := "転職する" if options.size() == 1 else "%sに転職" % core.troop_name(unit)
		_button(line, text, _choose_class_change.bind(box, pid, unit)).name = "ClassChangeTo_" + unit
	_button(line, "しない", _choose_class_change.bind(box, pid, "")).name = "ClassChangeSkip"


func _choose_class_change(box: VBoxContainer, pid: String, unit: String) -> void:
	var p: Dictionary = core.persons[pid]
	var old := String(p.leader)
	var text := "　%sは転職しなかった" % p.name
	if not unit.is_empty():
		var err: String = core.change_person_class(pid, unit)
		text = ("　" + err) if not err.is_empty() else "　%sが%sから%sに転職した" % [p.name, core.troop_name(old), core.troop_name(unit)]
	# 押したボタンの合図の途中なので、すぐには外さず後で消す（表示は隠す）。
	for child: Node in box.get_children():
		child.hide()
		child.queue_free()
	_label(box, text, 18, Color(0.75, 1.0, 0.75))


# 出撃待ちの物語へ渡す勝敗を保存に残す。戦闘画面を開かない占領も同じように進める。
func _record_story_battle(target: String, won: bool, withdrew := false, timed_out := false,
		signals: Array = [], people: Dictionary = {}, choices: Dictionary = {}) -> void:
	if core.story.get("waiting", false) and core.story.get("base") == target:
		# 戦果保存より前に、出撃元の物語の回答へ今回の決定だけを重ねる。
		if not choices.is_empty():
			var context: Dictionary = core.story.get("context", {})
			var previous: Variant = context.get("choice_results")
			context["choice_results"] = previous.merged(choices, true) if previous is Dictionary else choices.duplicate()
			core.story["context"] = context
		core.story["battle_won"] = won
		if signals.is_empty():
			core.story.erase("battle_signals")
		else:
			core.story["battle_signals"] = signals.duplicate()
		if people.is_empty():
			core.story.erase("battle_people")
		else:
			core.story["battle_people"] = people.duplicate()
		if withdrew and not timed_out:
			core.story["battle_withdrew"] = true
		else:
			core.story.erase("battle_withdrew")
		if timed_out:
			core.story["battle_timed_out"] = true
		else:
			core.story.erase("battle_timed_out")
		_refresh_chapter_objective()


func _open_game_over() -> void:
	var vb := _open_dialog("天下統一！" if core.game_over == "win" else "あなたの勢力は滅びました", 700, false)
	_label(vb, "%d年%d月" % [core.year, core.month])
	_button(vb, "タイトルへ", _system_item.bind("title"))
	_finish_dialog(vb)


# ---------- 兵の補充・人材登用 ----------
func _open_hire(pid: String) -> void:
	var p: Dictionary = core.persons[pid]
	var vb := _open_dialog("兵を補充：%s" % p["name"])
	_label(vb, "いまの兵：%s %d / %d　｜　お金 %d" % [core.troop_name(String(p["troop"])), int(p["troops"]), core.max_troops(p), int(core.faction(core.player_faction())["money"])])
	for ty: String in core.hire_types_for(pid):
		var err: String = core.can_hire_type(p, ty)
		var n: int = core.max_troops(p) - (int(p["troops"]) if ty == p["troop"] else 0)
		var cost: int = core.troop_cost(ty)
		var txt := "%s　1人 %d 金　（満員まで %d 人・%d 金）%s" % [core.troop_name(ty), cost, n, n * cost, "" if ty == p["troop"] else "　※いまの兵は解散"]
		_button(vb, txt + ("　― " + err if err != "" else ""), func():
			var e := String(core.hire_troops(pid, ty))
			_say(e)
			if e == "":
				Audio.se("coin")
			_close_dialog(), err != "")
	_label(vb, "グリフォンなどの特別な傭兵は「内政（人材）」から雇います。", 16, Color(0.7, 0.7, 0.7))
	_finish_dialog(vb)


func _open_recruit() -> void:
	var vb := _open_dialog("人材登用：%s" % core.bases[selected_base]["name"])
	if not core.garrison_room(selected_base):
		_label(vb, "駐留上限に達しているため、人材を登用できません。")
		_finish_dialog(vb)
		return
	for p in core.recruit_candidates(selected_base, core.player_faction()):
		var sk: Array = (p["skills"] as Array).map(func(s): return core.skills.get(s, {}).get("name", s))
		var pid := String(p["id"])
		_button(vb, "%s  Lv%d  得意：%s  技：%s　― %d 金" % [p["name"], int(p["level"]), core.troop_name(String(p["troop"])), "、".join(sk) if not sk.is_empty() else "なし", int(p["cost"])], func():
			_say(core.recruit(pid, core.player_faction()))
			_close_dialog())
	_finish_dialog(vb)


# ---------- 内政（domestic.json のコマンドを並べる） ----------
func _open_domestic(target: String, pid: String) -> void:
	var p: Dictionary = core.persons[pid] if pid != "" else {}
	var vb := _open_dialog("内政：%s" % (p["name"] if pid != "" else core.bases[selected_base]["name"]), 860)
	_label(vb, "お金 %d　｜　コマンドは data/strategy/domestic.json に書かれています（足すとここに出ます）" % int(core.faction(core.player_faction())["money"]), 16, Color(0.75, 0.75, 0.7))
	for c in core.domestic_for(target):
		var err: String = core.domestic_check(c, p, selected_base, core.player_faction())
		var cost: int = core.domestic_cost(c, p)
		var cid := String(c["id"])
		var b := _button(vb, "%s　（%d 金）%s" % [c["name"], cost, "　― " + err if err != "" else ""], func():
			_say(core.run_domestic(cid, pid, selected_base, core.player_faction()))
			_close_dialog(), err != "", String(c.get("help", "")))
		_label(vb, "　　" + String(c.get("help", "")), 15, Color(0.7, 0.7, 0.68))
	_finish_dialog(vb)


# ---------- 人材一覧 ----------
const ROSTER_COLUMNS := ["名前", "勢力", "いる拠点", "Lv", "兵", "兵の数", "技", "状態", "ID"]
const ROSTER_SESSION := &"roster_display"
var _roster_display := {}


func _open_roster(filter := "", sort_column := -1, ascending := true) -> void:
	if not core.has_meta(ROSTER_SESSION):
		core.set_meta(ROSTER_SESSION, {"faction": "mine", "query": "", "unit": "", "level": 0,
			"status": "all", "column": -1, "ascending": true, "person": ""})
	_roster_display = core.get_meta(ROSTER_SESSION)
	if not filter.is_empty():
		_roster_display.faction = filter
		_roster_display.column = sort_column
		_roster_display.ascending = ascending
	var vb := _open_dialog("人材一覧", 1300)
	var filters := HBoxContainer.new()
	filters.name = &"RosterFilters"
	vb.add_child(filters)
	var tree := Tree.new()
	tree.name = &"RosterTable"
	tree.custom_minimum_size = Vector2(1260, 505)
	tree.columns = ROSTER_COLUMNS.size()
	tree.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tree.column_titles_visible = true
	tree.hide_root = true
	var widths := [225, 158, 160, 54, 102, 97, 175, 102, 175]
	for i in ROSTER_COLUMNS.size():
		tree.set_column_custom_minimum_width(i, widths[i])
		tree.set_column_expand(i, i == 6)
	vb.add_child(tree)
	var preview := _formation_preview(vb, "RosterFormation", 115)
	var count := Label.new()
	count.name = &"RosterCount"
	var refresh := _refresh_roster_table.bind(tree, preview, count)
	_build_roster_filters(filters, refresh)
	filters.add_child(count)
	tree.column_title_clicked.connect(func(column: int, button: int):
		if button == MOUSE_BUTTON_LEFT:
			_roster_display.ascending = not _roster_display.ascending if column == _roster_display.column else true
			_roster_display.column = column
			refresh.call())
	tree.item_selected.connect(func():
		var item := tree.get_selected()
		if item != null:
			_roster_display.person = String(item.get_metadata(0))
		_refresh_roster_formation(tree, preview))
	tree.item_activated.connect(func():
		var it := tree.get_selected()
		if it == null:
			return
		var pid := String(it.get_metadata(0))
		selected_base = String(core.persons[pid]["base"])
		_close_dialog()
		person_list.deselect_all()
		for i in person_list.item_count:
			if person_list.get_item_metadata(i) == pid:
				person_list.select(i, false)
				person_list.ensure_current_is_visible()
				break
		_refresh_formation_selection())
	refresh.call()
	_label(vb, "列名をクリックして並べ替え。行をダブルクリックして、その人材を選びます。", 16, Color(0.7, 0.7, 0.7))
	_finish_dialog(vb)


# 絞り込みと並べ替えは、選び直すたびに一覧の中身だけに反映する。
func _build_roster_filters(parent: HBoxContainer, refresh: Callable) -> void:
	var query := LineEdit.new()
	query.name = &"RosterSearch"
	query.placeholder_text = "人材名・IDで検索"
	query.text = _roster_display.query
	query.clear_button_enabled = true
	query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	query.custom_minimum_size.x = 195
	query.text_changed.connect(func(value: String):
		_roster_display.query = value
		refresh.call())
	parent.add_child(query)
	var factions := {"mine": "自分の勢力", "all": "すべて", "free": "在野"}
	for faction: Dictionary in core.factions:
		if faction.get("dormant", false):
			continue
		factions["faction:" + String(faction.id)] = String(faction.get("name", faction.id))
	_roster_picker(parent, "勢力", &"RosterFaction", "faction", factions, refresh)
	var units := {"": "すべて"}
	for id: String in core.unit_defs:
		units[id] = core.troop_name(id)
	var unit := _roster_picker(parent, "兵種", &"RosterUnit", "unit", units, refresh)
	unit.tooltip_text = "隊長または配下に指定した兵種で探します。"
	_label(parent, "Lv以上", 16).autowrap_mode = TextServer.AUTOWRAP_OFF
	var level := SpinBox.new()
	level.name = &"RosterMinLevel"
	level.min_value = 0
	level.max_value = 999
	level.step = 1
	level.allow_greater = true
	level.value = int(_roster_display.level)
	level.custom_minimum_size.x = 85
	level.tooltip_text = "指定したレベル以上を表示します。0なら指定なしです。"
	level.value_changed.connect(func(value: float):
		_roster_display.level = int(value)
		refresh.call())
	parent.add_child(level)
	_roster_picker(parent, "状態", &"RosterStatus", "status",
		{"all": "すべて", "ready": "行動前", "acted": "行動済み"}, refresh)


# 選択肢の表示名が変わっても、作品のIDを絞り込みに使う。
func _roster_picker(parent: Container, caption: String, node_name: StringName, key: String,
		options: Dictionary, refresh: Callable) -> OptionButton:
	_label(parent, caption, 16).autowrap_mode = TextServer.AUTOWRAP_OFF
	var picker := OptionButton.new()
	picker.name = node_name
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size.x = 143
	for id: String in options:
		picker.add_item(options[id])
		var index := picker.item_count - 1
		picker.set_item_metadata(index, id)
		if id == _roster_display[key]:
			picker.select(index)
	picker.item_selected.connect(func(index: int):
		_roster_display[key] = picker.get_item_metadata(index)
		refresh.call())
	parent.add_child(picker)
	return picker


# 一覧の再表示後も、人材IDで選択を見つけ直す。
func _refresh_roster_table(tree: Tree, preview: VBoxContainer, count: Label) -> void:
	tree.clear()
	var root := tree.create_item()
	var column: int = _roster_display.column
	var ascending: bool = _roster_display.ascending
	for i in ROSTER_COLUMNS.size():
		var mark := (" ▲" if ascending else " ▼") if column == i else ""
		tree.set_column_title(i, ROSTER_COLUMNS[i] + mark)
	var rows := _roster_rows(_roster_display.faction, column, ascending, _roster_display)
	count.text = "%d人" % rows.size()
	for row: Dictionary in rows:
		var p: Dictionary = row.person
		var it := tree.create_item(root)
		for i in row.cells.size():
			it.set_text(i, String(row.cells[i]))
		it.set_tooltip_text(0, "%s（%s）" % [p.name, p.id])
		it.set_tooltip_text(8, p.id)
		var team := 0 if p["faction"] == core.player_faction() else 1
		var portrait := String(p.get("portraits", {}).get("default", ""))
		it.set_icon(0, _unit_chips.leader_icon(core.unit_defs, String(p["leader"]), team, portrait))
		if int(p["troops"]) > 0:
			it.set_icon(4, _unit_chips.texture(core.unit_defs, String(p["troop"]), team))
		if p["faction"] != "":
			it.set_custom_color(0, core.faction_color(String(p["faction"])).lightened(0.4))
		it.set_metadata(0, p["id"])
		if p.id == _roster_display.person:
			it.select(0)
	if tree.get_selected() != null:
		tree.ensure_cursor_is_visible.call_deferred()
	_refresh_roster_formation(tree, preview)


# 人材一覧では、選択中の行の部隊を下に展開する。
func _refresh_roster_formation(tree: Tree, preview: VBoxContainer) -> void:
	_clear_formation_preview(preview)
	var item := tree.get_selected()
	if item == null and _roster_display.person.is_empty():
		item = tree.get_root().get_first_child()
	if item != null:
		_add_person_formation(preview, core.persons[item.get_metadata(0)])


func _roster_rows(filter: String, column: int, ascending: bool, criteria := {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var pf: String = core.player_faction()
	var query: String = String(criteria.get("query", "")).strip_edges()
	for id in core.person_order:
		var p: Dictionary = core.persons[id]
		if core.faction(p.faction).get("dormant", false):
			continue
		if not core.is_base_visible(p["base"]) or (filter == "mine" and p["faction"] != pf) or (filter == "free" and p["faction"] != ""):
			continue
		if filter.begins_with("faction:") and p.faction != filter.trim_prefix("faction:"):
			continue
		if not _roster_matches(p, query, criteria):
			continue
		var sk: Array = (p["skills"] as Array).map(func(s): return core.skills.get(s, {}).get("name", s))
		var cells := [p["name"], "在野" if p["faction"] == "" else core.faction_name(String(p["faction"])), core.bases[p["base"]]["name"],
			str(int(p["level"])), core.troop_name(String(p["troop"])), "%d / %d" % [int(p["troops"]), core.max_troops(p)],
			"、".join(sk), "行動済み" if bool(p["acted"]) else "", p.id]
		rows.append({"person": p, "cells": cells, "sequence": rows.size()})
	if column >= 0 and column < ROSTER_COLUMNS.size():
		rows.sort_custom(func(a: Dictionary, b: Dictionary):
			var cmp: int
			if column == 3 or column == 5:
				var key := "level" if column == 3 else "troops"
				cmp = signi(int(a.person[key]) - int(b.person[key]))
			else:
				cmp = String(a.cells[column]).naturalnocasecmp_to(String(b.cells[column]))
			if cmp == 0:
				return a.sequence < b.sequence
			return cmp < 0 if ascending else cmp > 0)
	return rows


# 入力された条件をすべて満たす人材だけを表示する。
func _roster_matches(person: Dictionary, query: String, criteria: Dictionary) -> bool:
	if not query.is_empty() and not String(person.name).containsn(query) and not String(person.id).containsn(query):
		return false
	var unit: String = criteria.get("unit", "")
	if not unit.is_empty() and unit not in [person.leader, person.troop]:
		return false
	if int(person.level) < int(criteria.get("level", 0)):
		return false
	var status: String = criteria.get("status", "all")
	return status == "all" or bool(person.acted) == (status == "acted")


# ---------- システム（セーブ・ロード・設定・ヘルプ）。項目は SYSTEM_ITEMS に足せる ----------
const SYSTEM_ITEMS := [
	["save", "セーブ"], ["load", "ロード"], ["settings", "設定"], ["sound_test", "サウンドテスト"], ["help", "ヘルプ"], ["title", "タイトルへ戻る"],
]
func _open_system() -> void:
	var vb := _open_dialog("システム", 560)
	for e in SYSTEM_ITEMS:
		_button(vb, e[1], _system_item.bind(String(e[0])))
	_finish_dialog(vb)


func _system_item(id: String) -> void:
	match id:
		"save": _open_slots(true)
		"load": _open_slots(false)
		"settings": _open_settings()
		"help": _open_help()
		"sound_test": get_tree().change_scene_to_file("res://scenes/sound_test.tscn")
		"title":
			if Bridge.game_profile.is_empty():
				_back_to_title(false)
			else:
				_guard_discard(_back_to_title.bind(true))


# システムメニューからタイトルへ。ゲームの作品では試遊の引き継ぎも捨てる。
func _back_to_title(discard: bool) -> void:
	_base_compare.reset()
	Bridge.core = null
	core = null
	if discard:
		_workshop_scenario = {}
		_workshop_portable_work = {}
		_workshop_session = {}
	_open_entry_title()


func _open_slots(saving: bool, from_title := false) -> void:
	var vb := _open_dialog("セーブ" if saving else "ロード", 900, true)
	if Bridge.trial_play:
		_label(vb, "試遊用の保存枠です。通常プレイのセーブとは別に置かれます。", 16, Color(0.95, 0.8, 0.45)).name = "TrialSaveNote"
	for i in SLOTS:
		var slot := i
		var info: String = Bridge.save_info(i)
		var empty := info.begins_with("（")
		_button(vb, "%s %d：%s" % ["すばやく" if i == QUICK_SLOT else "スロット", i, info], func():
			if saving:
				if Bridge.save_game(slot):
					_hide_save_failure()
					core.add_log("（スロット %d にセーブしました）" % slot)
					_close_dialog()
				else:
					_show_save_failure()
			else:
				_load_slot(slot, from_title), not saving and empty)
	if from_title:
		_button(vb, "戻る", _open_entry_title)
	_finish_dialog(vb)
	_focus_game_menu(vb)


func _load_slot(slot: int, from_title := false, portable_file := "") -> void:
	if Bridge.load_game(slot, portable_file):
		if Bridge.restored_battle.is_empty():
			_after_load()
			if not Bridge.load_notice.is_empty():
				_say(Bridge.load_notice)  # #1130：新しい版で続けた／前の版のまま続けた
		else:
			get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	if not Bridge.load_can_choose_work:
		var problem: String = "セーブを読み込めませんでした。" if Bridge.load_problem.is_empty() else Bridge.load_problem
		if from_title:
			var failure := _open_dialog("ロードできません", 760, false)
			_label(failure, problem).name = "LoadSlotProblem"
			_button(failure, "ロード一覧へ戻る", _open_slots.bind(false, true))
			_finish_dialog(failure)
		else:
			_say(problem)
		return
	var vb := _open_dialog("セーブの作品を探す", 760, false)
	_label(vb, Bridge.load_problem)
	_button(vb, "作品ファイルを選ぶ…", _choose_load_work.bind(slot, from_title))
	_button(vb, "ロード一覧へ戻る", _open_slots.bind(false, from_title))
	_finish_dialog(vb)


func _choose_load_work(slot: int, from_title: bool) -> void:
	var picker := FileDialog.new()
	picker.name = "PortableSaveProject"
	picker.title = "同じ作品のシナリオJSONを選ぶ"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.json ; 戦略シナリオ"])
	picker.file_selected.connect(func(path: String):
		picker.hide()
		picker.queue_free()
		_load_slot(slot, from_title, path))
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered_ratio(0.65)


func _open_settings() -> void:
	var back_to_title := core == null
	var vb := _open_dialog("設定", 860)
	_label(vb, "項目は data/system/settings.json に書かれています（足すとここに出ます）", 16, Color(0.7, 0.7, 0.7))
	for it in Bridge.setting_items:
		var key := String(it["key"])
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 16)
		vb.add_child(hb)
		var l := Label.new()
		l.text = String(it["name"])
		l.custom_minimum_size = Vector2(440, 0)
		hb.add_child(l)
		if String(it["type"]) == "slider":
			var s := HSlider.new()
			s.min_value = float(it["min"])
			s.max_value = float(it["max"])
			s.step = float(it.get("step", 1))
			s.value = float(Bridge.setting(key, it["default"]))
			s.custom_minimum_size = Vector2(260, 30)
			var v := Label.new()
			var decimals := int(it.get("decimals", 0))
			v.text = String.num(s.value, decimals)
			s.value_changed.connect(func(x):
				v.text = String.num(x, decimals)
				Bridge.set_setting(key, x))
			hb.add_child(s)
			hb.add_child(v)
		else:
			var cb := CheckButton.new()
			cb.button_pressed = bool(Bridge.setting(key, it["default"]))
			cb.toggled.connect(func(on): Bridge.set_setting(key, on))
			hb.add_child(cb)
	if back_to_title:
		_button(vb, "戻る", _open_entry_title)
	_finish_dialog(vb)
	_focus_game_menu(vb)


func _open_help(page := 0) -> void:
	var back_to_title := core == null
	var d = DataLoader.load_json("res://data/system/help.json")
	var pages: Array = d["pages"] if d != null else []
	var vb := _open_dialog("ヘルプ", 1100)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	vb.add_child(hb)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	hb.add_child(left)
	for i in pages.size():
		var b := Button.new()
		b.text = String(pages[i]["title"])
		b.toggle_mode = true
		b.button_pressed = i == page
		b.pressed.connect(_open_help.bind(i))
		left.add_child(b)
	var text := Label.new()
	text.custom_minimum_size = Vector2(780, 360)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.text = String(pages[page]["text"]) if page < pages.size() else ""
	hb.add_child(text)
	if back_to_title:
		_button(vb, "戻る", _open_entry_title)
	_finish_dialog(vb)
	_focus_game_menu(vb)
