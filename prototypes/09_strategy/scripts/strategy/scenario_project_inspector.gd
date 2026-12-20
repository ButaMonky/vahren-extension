# 戦略作品の困っている場所を調べ、既存の編集画面へ案内する。
extends AcceptDialog

signal fix_requested(issue: Dictionary)

const Author := preload("scenario_authoring.gd")
const Composition := preload("cutscene_composition.gd")
const Cuts := preload("cutscene_sample.gd")
const Timing := preload("cutscene_timeline_diagnostics.gd")
const Equipment := preload("scenario_equipment.gd")
const Flow := preload("scenario_event.gd")
const Routes := preload("scenario_routes.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Core := preload("core.gd")
const BattleObjectives := preload("res://scripts/battle_objectives.gd")
# 拠点を公開できる Lua の命令と、拠点IDを文字で書いた呼び出し（#1270）。
const REVEAL_CALLS := r"""\b(set_base_visible|reveal_fortress)\b"""
const REVEAL_NAMED := r"""\b(set_base_visible|reveal_fortress)\s*\(\s*(["'])([^"'\\\n]*)\2\s*(?:,\s*(true|false)\s*\))?"""
const ANY_BASE := "*"
# クリックを待たずに次へ進む場面の種類。本編（scenario_event.gd の _go）と同じにする（#1274）。
const AUTOMATIC_KINDS := ["branch", "lua_effect"]
# 「常に真／常に偽」と文字だけで分かる Lua条件（例：return true）。
const CONSTANT_CONDITION := r"""^return\s*\(?\s*(true|false)\s*\)?\s*;?$"""

var issues: Array[Dictionary] = []
var repair_title := ""

# 遊べなくなる「誤り」と、直した方がよい「注意」を分けて見せる（VS Code の問題欄と同じ考え方）。
const SEVERITY_NAMES := {"error": "誤り", "warning": "注意"}
const SEVERITY_COLORS := {"error": Color("#ff7b72"), "warning": Color("#e3b341")}
const ROUTE_NAMES := {"base": "拠点", "new_base": "拠点", "faction": "勢力", "person": "人材",
	"person_equipment": "人材", "roster": "兵種", "equipment_definition": "装備", "skill": "技",
	"skill_definition": "技", "event": "イベント", "repair_battle_switch": "地図",
	"repair_event": "イベント", "repair_rig": "イベント"}


static func severity_of(issue: Dictionary) -> String:
	return IssuePanel.severity_of(issue)


static func category_of(issue: Dictionary) -> String:
	return IssuePanel.category_of(issue)


static func summary(found: Array[Dictionary]) -> String:
	return IssuePanel.summary(found)


# 欠落素材の修復は専用の窓から一件ずつ開く。
func _ready() -> void:
	title = "作品の検査" if repair_title.is_empty() else "欠落素材を修復"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var panel := IssuePanel.new()
	panel.repair_title = repair_title
	panel.issues = issues
	panel.custom_minimum_size = Vector2(690, 260)
	panel.fix_requested.connect(func(issue: Dictionary):
		hide()
		fix_requested.emit(issue)
		queue_free())
	add_child(panel)


# 通常の検査では同じ一覧を下欄で使い、編集から戻った後も絞り込みを保つ。
class IssuePanel extends VBoxContainer:
	signal fix_requested(issue: Dictionary)
	signal refresh_requested
	const CATEGORIES := ["すべての種類", "拠点", "勢力", "人材", "兵種", "装備", "技", "イベント", "演出", "地図", "作品"]

	var issues: Array[Dictionary] = []
	var repair_title := ""
	var docked := false
	var _list: ItemList
	var _note: Label
	var _jump: Button
	var _filter: OptionButton
	var _category: OptionButton

	static func severity_of(issue: Dictionary) -> String:
		if issue.has("severity"):
			return String(issue.severity)
		return "warning" if issue.has("track") else "error"


	static func category_of(issue: Dictionary) -> String:
		if issue.has("project_category"):
			return issue.project_category
		if issue.has("track_path") or issue.has("track"):
			return "演出"
		return String(ROUTE_NAMES.get(String(issue.get("route", "")), "作品"))


	static func summary(found: Array[Dictionary]) -> String:
		var errors := found.filter(func(issue: Dictionary) -> bool: return severity_of(issue) == "error").size()
		return "誤り %d・注意 %d" % [errors, found.size() - errors]

	func _ready() -> void:
		var top := HBoxContainer.new()
		add_child(top)
		_note = Label.new()
		_note.name = "StrategyProjectSummary"
		_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(_note)
		_filter = _options(top, &"StrategyProjectFilter", ["すべて", "誤りだけ", "注意だけ"])
		_filter.tooltip_text = "誤り＝遊べなくなる所。注意＝遊べるが直した方がよい所。"
		_category = _options(top, &"StrategyProjectCategory", CATEGORIES)
		_category.visible = docked
		_jump = Button.new()
		_jump.text = "問題の場所へ"
		_jump.pressed.connect(_open_selected)
		if docked:
			top.add_child(_jump)
			var refresh := Button.new()
			refresh.name = &"StrategyProjectRefresh"
			refresh.text = "もう一度検査"
			refresh.pressed.connect(refresh_requested.emit)
			top.add_child(refresh)
			var close := Button.new()
			close.name = &"StrategyProjectClose"
			close.text = "閉じる"
			close.pressed.connect(hide)
			top.add_child(close)
		_list = ItemList.new()
		_list.name = "StrategyProjectIssues"
		_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_list.custom_minimum_size.y = 165
		_list.item_activated.connect(_follow)
		_list.item_selected.connect(_select_issue)
		add_child(_list)
		if not docked:
			add_child(_jump)
		_fill()

	func _options(parent: Container, control_name: StringName, captions: Array) -> OptionButton:
		var options := OptionButton.new()
		options.name = control_name
		for caption: String in captions:
			options.add_item(caption)
		options.item_selected.connect(func(_index: int): _fill())
		parent.add_child(options)
		return options

	func replace_issues(found: Array[Dictionary]) -> void:
		issues = found
		_fill()

	func reset() -> void:
		_filter.select(0)
		_category.select(0)
		replace_issues([])
		hide()

	func _fill() -> void:
		var selection := _list.get_selected_items()
		var previous: Dictionary = {} if selection.is_empty() else _list.get_item_metadata(selection[0])
		_list.clear()
		_filter.visible = repair_title.is_empty() and (docked or not issues.is_empty())
		_note.text = "確認する項目はありません。" if issues.is_empty() else "確認する項目 %d 件（%s）" % [issues.size(), summary(issues)]
		if not repair_title.is_empty():
			_note.text = "作品「%s」　欠落素材の使用箇所 %d 件" % [repair_title, issues.size()]
		var wanted: String = ["", "error", "warning"][maxi(0, _filter.selected)]
		var category_index := maxi(0, _category.selected)
		# 同名・同時刻・同じ欠落音源の行だけ、表に使用箇所を出して選び分けられるようにする。
		var duplicates := {}
		var by_parent := {}
		for candidate: Dictionary in issues:
			if candidate.get("route") == "repair_event" and candidate.get("kind") == "audio" \
					and candidate.get("track_path", []).size() > 1:
				var label := String(candidate.message)
				duplicates[label] = int(duplicates.get(label, 0)) + 1
				var parent_key := [label, candidate.get("track", -1)]
				by_parent[parent_key] = int(by_parent.get(parent_key, 0)) + 1
		var selected_index := 0
		for issue: Dictionary in issues:
			var severity := severity_of(issue)
			var category := category_of(issue)
			if not wanted.is_empty() and severity != wanted:
				continue
			if category_index > 0 and category != CATEGORIES[category_index]:
				continue
			var message := String(issue.message)
			var text := message
			if repair_title.is_empty():
				var subject := message if message.begins_with(category) else "%s：%s" % [category, message]
				text = "%s ［%s］%s" % ["●" if severity == "error" else "▲", SEVERITY_NAMES[severity], subject]
			if issue.get("route") == "repair_event" and issue.get("kind") == "audio" \
					and issue.get("track_path", []).size() > 1 and int(duplicates.get(message, 0)) > 1:
				var parent := int(issue.get("track", -1))
				var hint := "親の帯%d" % (parent + 1) if parent >= 0 else ""
				if hint.is_empty() or int(by_parent.get([message, parent], 0)) > 1:
					var track_ids := " ／ ".join(issue.track_path)
					hint = track_ids if hint.is_empty() else "%s・%s" % [hint, track_ids]
				text = "［%s］%s" % [hint, text]
			_list.add_item(text)
			var index := _list.item_count - 1
			_list.set_item_metadata(index, issue)
			var can_jump := not String(issue.get("route", "")).is_empty()
			var tooltip := message
			if issue.has("track_path"):
				var ids := [issue.id, issue.node]
				ids.append_array(issue.track_path)
				tooltip += "\n使用箇所のID　" + " ／ ".join(ids)
			_list.set_item_tooltip(index, tooltip + ("\nダブルクリックで問題の場所へ" if can_jump else ""))
			if repair_title.is_empty():
				_list.set_item_custom_fg_color(index, SEVERITY_COLORS[severity])
			if _same_issue(issue, previous):
				selected_index = index
		if _list.item_count > 0:
			_list.select(selected_index)
			_list.ensure_current_is_visible()
			_select_issue(selected_index)
		else:
			_jump.disabled = true
		if not issues.is_empty() and _list.item_count != issues.size():
			_note.text += "　表示 %d 件" % _list.item_count

	func _select_issue(index: int) -> void:
		var issue: Dictionary = _list.get_item_metadata(index)
		_jump.disabled = String(issue.route).is_empty()

	func _open_selected() -> void:
		var selection := _list.get_selected_items()
		if not selection.is_empty():
			_follow(selection[0])

	func _follow(index: int) -> void:
		var issue: Dictionary = _list.get_item_metadata(index)
		if not String(issue.route).is_empty():
			fix_requested.emit(issue)


	# 変更前の行を、表示文や並び順ではなく現在の使用箇所と照合する。
	static func _same_issue(a: Dictionary, b: Dictionary) -> bool:
		if a.has("choice_option") or b.has("choice_option"):
			return a.has("choice_option") and b.has("choice_option") and a.id == b.id \
				and a.node == b.node and a.choice_target == b.choice_target \
				and is_same(a.choice_option, b.choice_option)
		if a.has("original_path") or b.has("original_path"):
			return Author.Assets.same_use(a, b)
		if a.get("route") == "event_particle_image" or b.get("route") == "event_particle_image":
			for key: String in ["route", "id", "node", "track_path", "field", "sprite_key"]:
				if a.get(key) != b.get(key):
					return false
			return Composition.same_identity(a.get("track_identity"), b.get("track_identity"))
		if a.has("shot_ref") and b.has("shot_ref"):
			return a.id == b.id and a.node == b.node and a.track_path == b.track_path \
				and a.field == b.field and a.shot_ref == b.shot_ref \
				and Composition.same_identity(a.get("track_identity"), b.get("track_identity"))
		if not String(a.get("track_id", "")).is_empty() and a.get("track_id") == b.get("track_id"):
			for key: String in ["route", "id", "node", "time", "message"]:
				if a.get(key) != b.get(key):
					return false
			return true
		return a == b


# 検査から選ばれた行を、ボタンを押した時点の一覧から探す。
static func current_issue(rows: Array[Dictionary], selected: Dictionary) -> Dictionary:
	for issue: Dictionary in rows:
		if IssuePanel._same_issue(issue, selected):
			return issue
	return {}


# 作品の状態だけを調べ、変更はそれぞれの編集画面に任せる。
static func inspect(data: Dictionary, asset_root := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var bases := _by_id(_records(data.get("bases")))
	var factions := _by_id(_records(data.get("factions")))
	var events := _by_id(_records(data.get("events")))
	_inspect_bases(result, bases, factions)
	result.append_array(Author.Assets.embedded_issues(data, asset_root))
	result.append_array(Author.Assets.project_issues(data, asset_root))
	_inspect_factions(result, factions, bases)
	_inspect_people(result, _records(data.get("persons")), factions, bases, data)
	_inspect_skill_effects(result, data)
	result.append_array(Author.skill_particle_image_issues(data))
	result.append_array(Author.event_particle_image_issues(data))
	_inspect_equipment(result, data)
	var intro: Variant = data.get("intro_events", {})
	var timing_warnings: Array[Dictionary] = []
	var audio_checks := {}
	var audio_repairs := _inspect_event_assets(result, data, asset_root, audio_checks)
	var valid_events := _inspect_events(result, events, bases, intro, timing_warnings, audio_repairs, audio_checks)
	for issue: Dictionary in Composition.issues(data):
		_add(result, "event", issue.event, "%s　%s" % [issue.label, issue.problem], issue.node)
		if issue.has("track_path"):
			result[-1].merge({"track_path": issue.track_path, "track_identity": issue.track_identity,
				"field": issue.field, "shot_ref": issue.shot_ref})
	# #1179：一度も映らない入れ子の帯は、保存は止めずに注意として示し、帯と読み始めの欄を開けるようにする。
	for issue: Dictionary in Composition.empty_windows(data):
		_add(result, "event", issue.event, "%s　%s" % [issue.label, issue.problem], issue.node, "warning")
		result[-1].merge({"track_path": issue.track_path, "field": issue.field, "time": issue.time})
	# 詳しい誤りがまだなければ、保存・試遊の検査にも進む（注意だけなら試遊側の誤りを見落とさない）。
	if not result.any(func(issue: Dictionary) -> bool: return severity_of(issue) == "error"):
		var first := Author.validate(data)
		if not first.is_empty():
			_add(result, "", "", "保存・試遊の検査　" + first)
	_inspect_event_routes(result, valid_events, intro)
	_inspect_automatic_loops(result, valid_events)
	_inspect_hidden_battle_bases(result, valid_events, bases, data)
	result.append_array(timing_warnings)
	return result


# 別の検査で問題が見つかっても、効果を指定し直す先は技の名前で開けるようにする。
static func _inspect_skill_effects(out: Array[Dictionary], data: Dictionary) -> void:
	var skills: Variant = data.get("battle_skills", {})
	if not skills is Dictionary or skills.is_empty():
		return
	var effects := Loader.effects_for(data)
	for id: Variant in skills:
		var skill: Variant = skills[id]
		if not id is String or not skill is Dictionary:
			continue
		var effect: Variant = skill.get("on_hit_effect", "")
		if not effect is String or effect.is_empty():
			continue
		var legacy := Skill.ON_HIT_EFFECTS.has(effect)
		if not effects.has(effect) or (not legacy and float(effects[effect].get("duration_sec", 0.0)) <= 0.0):
			_add(out, "skill_definition", id, "技「%s」で使う効果「%s」を選び直してください。" % [skill.get("name", id), effect])


# 装備と初期装備の問題から、それぞれ装備または人材を選択した状態で開く。
static func _inspect_equipment(out: Array[Dictionary], data: Dictionary) -> void:
	var definitions: Variant = data.get("equipment_defs", {})
	if not definitions is Dictionary:
		_add(out, "", "", "装備の一覧を確認してください。")
		return
	for id: Variant in definitions:
		var problem := Equipment.definition_problem(str(id), definitions[id])
		if not problem.is_empty():
			_add(out, "equipment_definition", str(id), problem)
	for person: Dictionary in _records(data.get("persons")):
		var problem := Equipment.loadout_problem(person.get("equipment", {}), definitions)
		if not problem.is_empty():
			var id := String(person.get("id", ""))
			_add(out, "person_equipment", id, "人材「%s」の初期装備　%s" % [person.get("name", id), problem])


static func _inspect_bases(out: Array[Dictionary], bases: Dictionary, factions: Dictionary) -> void:
	if bases.is_empty():
		_add(out, "new_base", "", "試遊の準備　戦略地図に拠点を作ってください。")
	var files := {}
	for id: String in bases:
		var entry: Dictionary = bases[id]
		var label := "拠点「%s」" % entry.get("name", id)
		var owner: Variant = entry.get("owner", "")
		if owner != "" and not factions.has(owner):
			_add(out, "base", id, label + "の持ち主が見つかりません。")
		var switch_problem := Author.battle_switch_problem(entry, true)
		if not switch_problem.is_empty():
			_add(out, "repair_battle_switch", id, switch_problem)
		_inspect_objective_marks(out, id, label, entry)
		var maps: Variant = entry.get("maps", {})
		if not maps is Dictionary:
			_add(out, "base", id, label + "の戦う地図を指定し直してください。")
			continue
		for when: Variant in maps:
			var path: Variant = maps[when]
			var problem := "戦場ファイルが見つかりません。"
			if path is String and not path.strip_edges().is_empty():
				var resolved := Loader.battle_map_path(path)
				if not files.has(resolved):
					files[resolved] = Author.Assets.exported_battle_map_problem(resolved)
				problem = files[resolved]
			if not problem.is_empty():
				var season := "標準" if when == "default" else str(when)
				_add(out, "base", id, "%sで戦う地図（%s）　%s" % [label, season, problem])
				out[-1]["map_slot"] = str(when)


# #1350：拠点の「目印の部隊を倒す」で、通常の出撃の戦場にその目印の部隊がいなければ注意で知らせる。
# 条件そのものは消さず、保存・配布も止めない。目印が空の条件は保存の検査（Author.validate）が誤りにする。
static func _inspect_objective_marks(out: Array[Dictionary], id: String, label: String, base: Dictionary) -> void:
	var objectives: Variant = base.get(BattleObjectives.BASE_FIELD, [])
	if not objectives is Array:
		return
	var marks := BattleObjectives.sortie_marks(base)
	for i in objectives.size():
		var objective: Variant = objectives[i]
		if not objective is Dictionary or objective.get("kind") != "defeat" or not objective.get("mark") is String:
			continue
		var mark: String = objective.mark
		if mark.strip_edges().is_empty() or marks.has(mark):
			continue
		_add(out, "base", id, ("%sの戦闘の勝ち条件 %d 番目（目印「%s」の部隊を倒す）は成立しません。通常の出撃で戦場に出る部隊には目印が付かないため、" +
			"目印「%s」の部隊がいません。この条件では決着しない（全滅・時間切れでは決着する）ので、「人材を倒す」に変えるか、この条件を外してください。") % [
			label, i + 1, mark, mark], "", "warning")
		out[-1]["objective_index"] = i


static func _inspect_factions(out: Array[Dictionary], factions: Dictionary, bases: Dictionary) -> void:
	var owned := {}
	for base: Dictionary in bases.values():
		owned[base.get("owner", "")] = true
	var playable := false
	for id: String in factions:
		var entry: Dictionary = factions[id]
		var capital: Variant = entry.get("capital", "")
		var label := "勢力「%s」" % entry.get("name", id)
		var human_start: bool = not entry.get("neutral", false) and not entry.get("dormant", false)
		if human_start and owned.has(id):
			playable = true
		if capital != "" and (not bases.has(capital) or bases[capital].get("owner", "") != id):
			_add(out, "faction", id, label + "の本拠地が見つからないか、別の勢力の持ち物です。")
		elif human_start and owned.has(id) and capital == "":
			# 本拠地は任意。指定がなくても遊べるので「注意」にする（見つからない本拠地は「誤り」）。
			_add(out, "faction", id, label + "の本拠地が指定されていません。", "", "warning")
		elif human_start and not owned.has(id) and not bases.is_empty():
			# 拠点を持つ勢力がほかにあれば遊べる。遊べない場合は下の検査で「誤り」になる。
			_add(out, "faction", id, label + "の拠点を指定してください。", "", "warning")
	if not playable:
		var id := ""
		for candidate: String in factions:
			if not factions[candidate].get("neutral", false) and not factions[candidate].get("dormant", false):
				id = candidate
				break
		_add(out, "faction", id, "試遊の準備　拠点を持つ、遊べる勢力を一つ以上作ってください。")


static func _inspect_people(out: Array[Dictionary], people: Array[Dictionary], factions: Dictionary,
		bases: Dictionary, data: Dictionary) -> void:
	if people.is_empty():
		return
	var units := Loader.units_for(data)
	var skills: Variant = data.get("battle_skills", {})
	for person: Dictionary in people:
		var id: String = str(person.get("id", ""))
		var label := "人材「%s」" % person.get("name", id)
		var base: Variant = person.get("base", "")
		var faction: Variant = person.get("faction", "")
		if faction != "" and not factions.has(faction):
			_add(out, "person", id, label + "の所属勢力が見つかりません。")
		if not bases.has(base):
			_add(out, "person", id, label + "の初期配置拠点を確認してください。")
		elif faction != "" and bases[base].get("owner", "") != faction:
			# #1399：ほかの勢力の拠点にいる所属人材は、遊ぶ画面でも扱える（見本「潮路の盟約」の併合など）ので注意にとどめる。
			_add(out, "person", id, label + "の初期配置拠点が、所属勢力ではない勢力の拠点です。意図した配置か確認してください。", "", "warning")
		for role in ["leader", "troop"]:
			if not units.has(person.get(role)):
				_add(out, "roster", id, label + "の%sの兵種が見つかりません。" % ("隊長" if role == "leader" else "配下"))
		if person.has("battle_skill") and skills is Dictionary and not skills.has(person.battle_skill):
			_add(out, "skill", id, label + "に割り当てた技が見つかりません。")


# 素材の使用箇所を一覧へ入れ、音源の時刻診断を同じ帯の行へ結び付ける。
static func _inspect_event_assets(out: Array[Dictionary], data: Dictionary, asset_root: String,
		audio_checks: Dictionary) -> Dictionary:
	var audio_repairs := {}
	for issue: Dictionary in Author.Assets.event_issues(data, asset_root, audio_checks):
		issue.severity = "error"
		# 通常の編集からの差し替えは、帯の鍵に従う。
		issue.respect_track_lock = true
		if issue.has("audio_state"):
			audio_repairs[[issue.id, issue.node, issue.track_path]] = issue
		elif not issue.get("image_unreadable", false):
			issue.message = "%sが見つかりません。　%s" % [issue.label, issue.original_path]
		if issue.field == "mask":
			# マスクの一覧は以前と同じイベントへの行から、素材の差し替えも開く。
			issue.asset_route = issue.route
			issue.route = "event"
		out.append(issue)
	return audio_repairs


static func _inspect_events(out: Array[Dictionary], events: Dictionary, bases: Dictionary, intro: Variant,
		timing_warnings: Array[Dictionary], audio_repairs: Dictionary, audio_checks: Dictionary) -> Dictionary:
	var valid := {}
	for id: String in events:
		var event: Dictionary = events[id]
		var label := "イベント「%s」" % event.get("name", id)
		var nodes := _by_id(_records(event.get("nodes")))
		var count := out.size()
		for node_id: String in nodes:
			var node: Dictionary = nodes[node_id]
			var scene := label + "の「%s」" % node.get("title", node_id)
			if node.get("kind") == "shot" and node.get("shot") is Dictionary:
				var ordered := Cuts.upgrade_layer_order(node.shot)
				for warning in Timing.inspect(ordered, audio_checks):
					var message := "%s　%.2f秒　%s" % [scene, warning.time, warning.message]
					var repair: Dictionary = audio_repairs.get([id, node_id, warning.get("audio_track_path")], {})
					if not repair.is_empty():
						repair.track = warning.track
						repair.time = warning.time
						repair.message = message
						continue
					var tracks: Array = ordered.get("tracks", [])
					var index: int = warning.track
					var track_id := String(tracks[index].get("id", "")) if index >= 0 and index < tracks.size() else ""
					# 見つからない・読めない音源（#1227）だけは配布でも止まるので「誤り」になる。
					timing_warnings.append({"route": "event", "severity": warning.get("severity", "warning"), "id": id, "node": node_id, "track": index,
						"track_id": track_id, "time": warning.time, "message": message})
			if node.get("kind") == "battle":
				_inspect_battle_links(out, id, scene, node, bases, nodes)
				continue
			if node.get("kind") == "choice":
				_inspect_choosable(out, id, label, node_id, node)
				_inspect_same_text_choices(out, id, label, node_id, node)
				_inspect_choice_destinations(out, id, scene, node_id, node, nodes)
				continue
			if node.get("kind") == "end" and (not _chapter_exists(node.get("next_event", ""), events)
					or node.get("next_event") == id):
				_add(out, "event", id, scene + "の次章が見つからないか、同じイベントを指しています。", node_id)
			for link: Variant in Routes.local_targets(node):
				if not nodes.has(link):
					_add(out, "event", id, scene + "からつながる場面が見つかりません。", node_id)
					break
		if not _chapter_exists(event.get("next_event", ""), events):
			_add(out, "event", id, label + "の次章が見つかりません。")
		if out.size() == count:
			var invalid := Flow.validate(event, false, true)
			if not invalid.is_empty():
				_add(out, "event", id, label + "　" + invalid)
			else:
				valid[id] = event
		for row: Array in Flow.empty_choice_rows(event):
			# #1399：空の行は遊ぶ画面で出さない（#1223）ので、ほかに選べる行があれば遊べる。注意にとどめ、
			# 選べる行が1つもない場面は _inspect_choosable の誤りで止める。
			_add(out, "event", id, "%s　選択肢の場面「%s」の %d 行目の文字が空です。プレイヤーに見せる文字を入力するか、その行を外してください。" % [label, row[0], row[1]], row[0], "warning")
	if intro is Dictionary:
		var first := String(events.keys()[0]) if not events.is_empty() else ""
		for event: Variant in intro.values():
			if not events.has(event):
				_add(out, "event", first, "勢力の開始イベントが見つかりません。正しいイベントを開始に指定してください。")
	return valid


# 同名の選択肢でも、診断時の行き先と編集中の行を照合できるようにする。
static func _inspect_choice_destinations(out: Array[Dictionary], event_id: String, scene: String,
		node_id: String, node: Dictionary, nodes: Dictionary) -> void:
	var options: Variant = node.get("options")
	if not options is Array:
		return
	for index in options.size():
		var option: Variant = options[index]
		if not option is Dictionary or nodes.has(option.get("next")):
			continue
		_add(out, "event", event_id, "%sの選択肢 %d 行目「%s」からつながる場面が見つかりません。" % [
			scene, index + 1, option.get("label", "")], node_id)
		out[-1].merge({"choice_index": index, "choice_option": option, "choice_target": option.get("next")})


# #1399：配布の書き出し（制作の［作品を書き出す…］とゲーム登録の［書き出して登録］）を止める理由。
# 作品の検査で誤り（error）が1つでもあれば、最初の誤りの文と、ほかの誤りの件数を返す。注意（warning）だけなら空文字。
# 検査は scenario_authoring.gd を読むので、書き出し本体（Document.export_portable）ではなく呼び出す側で使う。
static func export_problem(data: Dictionary, asset_root := "") -> String:
	var errors := inspect(data, asset_root).filter(func(issue: Dictionary) -> bool: return severity_of(issue) == "error")
	if errors.is_empty():
		return ""
	var text := String(errors[0].get("message", ""))
	if errors.size() > 1:
		text += "　ほかにも%d件。［作品の検査…］で一覧を見られます。" % (errors.size() - 1)
	return text


# #1249：選べる選択肢（文字が空白だけでないもの）が1つもない場面は、遊ぶ画面で先へ進めないので誤りにする。
# 選択肢の欄が配列でない・行の形が壊れているときは保存形式の検査（Flow.validate）に任せ、確実なときだけ出す。
static func _inspect_choosable(out: Array[Dictionary], event: String, label: String, node_id: String, node: Dictionary) -> void:
	var options: Variant = node.get("options")
	if not options is Array:
		return
	for option: Variant in options:
		if not option is Dictionary or not option.get("label") is String:
			return
		if not Flow.is_blank_label(option.label):
			return
	var title := str(node.get("title", ""))
	var scene := "「%s」（ID：%s）" % [title, node_id] if not title.is_empty() and title != node_id else "「%s」" % node_id
	var cause := "選択肢が1つもありません" if options.is_empty() else "選択肢の文字がすべて空です"
	_add(out, "event", event, "%s　選択肢の場面%sに選べる選択肢がありません（%s）。このままでは物語がこの場面で止まります。" % [label, scene, cause]
		+ "選択肢に文字を入れるか、選択肢を追加するか、場面の種類を変えてください。", node_id)


# #1224：同じ場面で、プレイヤーに見える文が同じ（前後の空白を除く）なのに行き先が違う選択肢を「注意」で知らせる。
# 意図した仕掛けもあり得るので警告どまり。空欄は別の指摘に任せ、行き先が同じもの（Lua の値だけ違う重複も）は対象外。
static func _inspect_same_text_choices(out: Array[Dictionary], event: String, label: String, node_id: String, node: Dictionary) -> void:
	var options: Variant = node.get("options")
	if not options is Array:
		return
	var groups := {}
	var order: Array[String] = []
	for i in options.size():
		var option: Variant = options[i]
		if not option is Dictionary or not option.get("label") is String or Flow.is_blank_label(option.label):
			continue
		var text: String = _strip_spaces(option.label)
		if not groups.has(text):
			groups[text] = []
			order.append(text)
		groups[text].append([i + 1, str(option.get("next", "")), str(option.get("value", ""))])
	var title := str(node.get("title", ""))
	var scene := "「%s」（ID：%s）" % [title, node_id] if not title.is_empty() and title != node_id else "「%s」" % node_id
	for text: String in order:
		var rows: Array = groups[text]
		var differs := false
		for row: Array in rows:
			if row[1] != rows[0][1]:
				differs = true
		if rows.size() < 2 or not differs:
			continue
		var lines: Array[String] = []
		var numbers: Array[String] = []
		for row: Array in rows:
			numbers.append("%d 行目" % row[0])
			var detail := "行き先「%s」" % row[1]
			if not String(row[2]).is_empty():
				detail += "・値「%s」" % row[2]
			lines.append("%d 行目は%s" % [row[0], detail])
		_add(out, "event", event, "%s　選択肢の場面%sの%sは、どれも同じ文「%s」ですが、行き先が違います（%s）。プレイヤーには見分けられません。意図した仕掛けでなければ、文を変えて見分けられるようにしてください。" % [
			label, scene, "と ".join(numbers), text, "、".join(lines)], node_id, "warning")


# 前後の半角・全角の空白を、なくなるまで取り除く。
static func _strip_spaces(text: String) -> String:
	var result := text.strip_edges()
	while result.begins_with("　") or result.ends_with("　"):
		result = result.trim_prefix("　").trim_suffix("　").strip_edges()
	return result


# 戦闘の各欄を分けて案内し、一覧からその選択欄を開けるようにする。
static func _inspect_battle_links(out: Array[Dictionary], event: String, scene: String,
		node: Dictionary, bases: Dictionary, nodes: Dictionary) -> void:
	var fields := {"base": "出撃先", "win": "勝った後", "lose": "負けた後",
		"retreat": "撤退した後", "timeout": "時間切れの後"}
	for field: String in fields:
		if field in ["retreat", "timeout"] and not node.has(field):
			continue
		var value: Variant = node.get(field, "")
		var choices := bases if field == "base" else nodes
		if value is String and choices.has(value):
			continue
		var detail := "が未指定です。" if value == null or value == "" else "「%s」が見つかりません。" % str(value)
		_add(out, "event", event, scene + "の" + fields[field] + detail, node.id)
		out[-1]["field"] = field


# 共通の経路から、作品の検査に表示する場面を取り出す。
static func _inspect_event_routes(out: Array[Dictionary], events: Dictionary, intro: Variant) -> void:
	var graph := Routes.analyze(events, intro)
	for at: Array in graph.blocked_entries:
		var event: Dictionary = events[at[0]]
		var scene: Dictionary = graph.nodes[at]
		_add(out, "event", at[0], "イベント「%s」の「%s」から結末へ進む道がありません。" %
			[event.get("name", at[0]), scene.title], at[1])

# #1274：クリックを待たない場面（Lua条件・Lua変更）だけでできた輪を調べる。
# 本編は自動で進む途中で同じ場面へ戻った時点で止まる（「クリックを待たない場面どうしが輪になっています」）。
# 入ったら必ず抜けられない輪（条件が常に同じ向きと文字で分かる）は「誤り」、条件次第の輪は「注意」にする。
# 会話・選択肢・演出・戦闘をはさむ輪はクリックや結果を待つので対象にしない。
static func _inspect_automatic_loops(out: Array[Dictionary], events: Dictionary) -> void:
	for id: String in events:
		var event: Dictionary = events[id]
		var scenes := {}
		var links := {}  # 場面ID → 実際に進みうる行き先（常に真・偽と分かる条件は片方だけ）
		for scene: Dictionary in event.nodes:
			scenes[scene.id] = scene
			links[scene.id] = _effective_links(scene)
		var reachable := _walk_scenes([event.start], links)
		# 開始から入れる自動の場面と、その中どうしの行き先。並びは台本の場面の順で固定する。
		var order: Array = []
		var automatic := {}
		for scene: Dictionary in event.nodes:
			if scene.kind in AUTOMATIC_KINDS and reachable.has(scene.id):
				order.append(scene.id)
		for scene_id: String in order:
			automatic[scene_id] = (links[scene_id] as Array).filter(func(next: Variant) -> bool: return order.has(next))
		# 抜けられない場面：行き先がすべて自動で、しかも同じく抜けられない場面だけ。
		var trapped := {}
		for scene_id: String in order:
			trapped[scene_id] = true
		var changed := true
		while changed:
			changed = false
			for scene_id: String in order:
				if trapped.has(scene_id) and (links[scene_id] as Array).any(func(next: Variant) -> bool: return not trapped.has(next)):
					trapped.erase(scene_id)
					changed = true
		# 輪をなす場面のまとまり（互いに行き来できる場面）ごとに一度だけ知らせる。
		var ahead := {}
		for scene_id: String in order:
			ahead[scene_id] = _walk_scenes(automatic[scene_id], automatic)
		var reported := {}
		for scene_id: String in order:
			if reported.has(scene_id) or not ahead[scene_id].has(scene_id):
				continue
			var group := {}
			for other: String in order:
				if ahead[scene_id].has(other) and ahead[other].has(scene_id):
					group[other] = true
					reported[other] = true
			var path := _loop_path(scene_id, group, automatic)
			var names := []
			for step: String in path:
				var scene: Dictionary = scenes[step]
				names.append("「%s」（%s）" % [scene.get("title", step), Flow.NODE_KINDS[scene.kind]])
			var where := "イベント「%s」の%s" % [event.get("name", id), "→".join(names)]
			if trapped.has(scene_id):
				_add(out, "event", id, "%sは、クリックを待たない場面（Lua条件・Lua変更）だけで輪になっています。条件の向きが常に同じなので、ここに入ると先へ進めず物語が止まります（途中の変更も反映されません）。どれかの行き先を輪の外（会話・選択肢・結末など）へつないでください。" % where, scene_id)
			else:
				_add(out, "event", id, "%sは、クリックを待たない場面だけの輪です。Lua条件の結果によってはこの輪に入り、同じ場面へ戻った時点で物語が止まります（2周目で抜ける条件にしても進めません）。条件の向きを確かめてください。" % where, scene_id, "warning")


# 本編で実際に進みうる行き先。Lua条件は、常に真・偽と分かるときと、両方が同じ行き先のときは一つにする。
static func _effective_links(scene: Dictionary) -> Array:
	if scene.get("kind") != "branch":
		return Routes.local_targets(scene)
	if scene.get("yes") == scene.get("no"):
		return [scene.get("yes")]
	var fixed: Variant = _constant_condition(scene.get("lua"))
	if fixed is bool:
		return [scene.get("yes") if fixed else scene.get("no")]
	return [scene.get("yes"), scene.get("no")]


# 「return true」「return false」のように文字だけで結果が決まる条件なら真偽を、それ以外は null を返す。
# 文字列や長い注釈を含む Lua は読み違えないよう、決まらないものとして扱う。
static func _constant_condition(source: Variant) -> Variant:
	if not source is String or "\"" in source or "'" in source or "[[" in source:
		return null
	var lines := []
	for line: String in (source as String).split("\n"):
		lines.append(line.get_slice("--", 0))
	var found := RegEx.create_from_string(CONSTANT_CONDITION).search(" ".join(lines).strip_edges())
	if found == null:
		return null
	return found.get_string(1) == "true"


# まとまりの最初の場面から出て、同じ場面へ戻る最短の道（例：A→B→A）を返す。
static func _loop_path(first: String, group: Dictionary, links: Dictionary) -> Array:
	var parent := {}
	var pending: Array = [first]
	var index := 0
	while index < pending.size():
		var at: String = pending[index]
		index += 1
		for next: String in links[at]:
			if not group.has(next):
				continue
			if next == first:
				var path: Array = [first]
				var step := at
				while step != first:
					path.push_front(step)
					step = parent[step]
				path.push_front(first)
				return path
			if not parent.has(next) and next != first:
				parent[next] = at
				pending.append(next)
	return [first, first]


# #1270：初めは非公開の拠点へ出撃する戦闘場面を、着いた時点で確実に非公開と分かるときだけ知らせる。
# 拠点を公開できるのは Lua変更の set_base_visible と reveal_fortress だけなので、その呼び出しを文字で読む。
# 拠点IDを読み取れない呼び出しは「どの拠点も公開するかもしれない」として扱い、誤った指摘を避ける。
static func _inspect_hidden_battle_bases(out: Array[Dictionary], events: Dictionary, bases: Dictionary,
		data: Dictionary) -> void:
	var hidden := {}
	for id: String in bases:
		if not Core._base_is_visible(bases[id]):
			hidden[id] = true
	if hidden.is_empty():
		return
	# 誤りのある別のイベントの Lua変更も、公開しうるものとして数える（誤った指摘を避ける）。
	var reveals := {}  # [イベントID, 場面ID] → 公開しうる拠点（読み取れなければ ANY_BASE）
	for event: Dictionary in _records(data.get("events")):
		for node: Dictionary in _records(event.get("nodes")):
			if node.get("kind") == "lua_effect":
				var lua: Variant = node.get("lua", "")
				var found := _lua_revealed_bases(lua if lua is String else "")
				if not found.is_empty():
					reveals[[event.get("id"), node.get("id")]] = found
	var fresh := _fresh_events(data)
	for id: String in events:
		var event: Dictionary = events[id]
		var links := {}
		for node: Dictionary in event.nodes:
			links[node.id] = Routes.local_targets(node)
		var from_start := _walk_scenes([event.start], links)
		# 同じイベントの Lua変更ごとに、その後に進める場面を集める。
		var after_effect := {}
		for at: Array in reveals:
			if at[0] == id and from_start.has(at[1]):
				after_effect[at[1]] = _walk_scenes(links.get(at[1], []), links)
		for node: Dictionary in event.nodes:
			if node.kind != "battle" or not hidden.has(node.base) or not from_start.has(node.id):
				continue
			var base: String = node.base
			var named := false
			var unclear := false
			for effect_id: Variant in after_effect:
				if after_effect[effect_id].has(node.id):
					var found: Dictionary = reveals[[id, effect_id]]
					named = named or found.has(base)
					unclear = unclear or found.has(ANY_BASE)
			if named:
				continue
			# 前の章・自動で始まる別のイベントなどで公開される可能性があれば、到達時の状態は決められない。
			if not fresh.has(id) and _revealed_elsewhere(reveals, after_effect, id, node.id, base):
				continue
			var scene := "イベント「%s」の「%s」" % [event.get("name", id), node.get("title", node.id)]
			var place := "拠点「%s」" % bases[base].get("name", base)
			if unclear:
				_add(out, "event", id, "%sの出撃先の%sは初めは非公開です。前の Lua変更で公開されるか読み取れません。公開されないまま着くと出撃できないので、確認してください。" % [scene, place], node.id, "warning")
			else:
				_add(out, "event", id, "%sの出撃先の%sは、この場面に着いた時点でまだ公開されていないため出撃できません。この場面より前の Lua変更で公開する（set_base_visible・reveal_fortress）か、公開済みの拠点を選んでください。" % [scene, place], node.id)
			out[-1]["field"] = "base"


# Lua変更の文から、公開しうる拠点IDを集める。拠点を読み取れない呼び出しは ANY_BASE にする。
static func _lua_revealed_bases(source: String) -> Dictionary:
	var found := {}
	var calls := RegEx.create_from_string(REVEAL_CALLS).search_all(source)
	var named := RegEx.create_from_string(REVEAL_NAMED).search_all(source)
	for match_result: RegExMatch in named:
		# set_base_visible(…, false) は隠す命令なので公開には数えない。
		if match_result.get_string(1) == "set_base_visible" and match_result.get_string(4) == "false":
			continue
		found[match_result.get_string(3)] = true
	if calls.size() > named.size() or source.contains("_ENV"):
		found[ANY_BASE] = true
	return found


# 対象の場面より前で読んだ Lua変更以外に、その拠点を公開しうる Lua変更があるか調べる。
static func _revealed_elsewhere(reveals: Dictionary, after_effect: Dictionary, event_id: String,
		node_id: String, base: String) -> bool:
	for at: Array in reveals:
		if at[0] == event_id and (not after_effect.has(at[1]) or after_effect[at[1]].has(node_id)):
			continue
		if reveals[at].has(base) or reveals[at].has(ANY_BASE):
			return true
	return false


# 勢力・人材の導入としてゲーム開始時だけに始まるイベント（作品の初期状態から始まる）を返す。
# 次章として他から入れるもの・自動で始まるものは、前に何が起きたか決められないので除く。
static func _fresh_events(data: Dictionary) -> Dictionary:
	var fresh := {}
	for key in ["intro_events", "person_intro_events"]:
		var starts: Variant = data.get(key, {})
		if starts is Dictionary:
			for value: Variant in starts.values():
				if value is String:
					fresh[value] = true
	for event: Dictionary in _records(data.get("events")):
		var trigger: Variant = event.get("trigger_lua", "")
		if trigger is String and not trigger.strip_edges().is_empty():
			fresh.erase(event.get("id"))
		fresh.erase(event.get("next_event"))
		for node: Dictionary in _records(event.get("nodes")):
			if node.get("kind") == "end":
				fresh.erase(node.get("next_event"))
	return fresh


# 一つのイベントの中で、指定した場面から進める場面をすべて集める。
static func _walk_scenes(start: Array, links: Dictionary) -> Dictionary:
	var pending := start.duplicate()
	var visited := {}
	for id: Variant in pending:
		visited[id] = true
	var index := 0
	while index < pending.size():
		var id: Variant = pending[index]
		index += 1
		for next: Variant in links.get(id, []):
			if not visited.has(next):
				visited[next] = true
				pending.append(next)
	return visited


static func _chapter_exists(id: Variant, events: Dictionary) -> bool:
	return id is String and (id.is_empty() or events.has(id))


static func _records(values: Variant) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if values is Array:
		for row in values:
			if row is Dictionary:
				rows.append(row)
	return rows


static func _by_id(values: Array[Dictionary]) -> Dictionary:
	var rows := {}
	for row: Dictionary in values:
		if row.get("id") is String and not row.id.is_empty():
			rows[row.id] = row
	return rows


static func _add(output: Array[Dictionary], route: String, id: String, message: String, node := "", severity := "error") -> void:
	output.append({"route": route, "id": id, "message": message, "node": node, "severity": severity})
