# 戦略作品の困っている場所を調べ、既存の編集画面へ案内する。
extends AcceptDialog

signal fix_requested(issue: Dictionary)

const Author := preload("scenario_authoring.gd")
const Composition := preload("cutscene_composition.gd")
const Cuts := preload("cutscene_sample.gd")
const Timing := preload("cutscene_timeline_diagnostics.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Equipment := preload("scenario_equipment.gd")
const Flow := preload("scenario_event.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")

var issues: Array[Dictionary] = []
var repair_title := ""
var _list: ItemList
var _jump: Button
var _filter: OptionButton

# 遊べなくなる「誤り」と、直した方がよい「注意」を分けて見せる（VS Code の問題欄と同じ考え方）。
const SEVERITY_NAMES := {"error": "誤り", "warning": "注意"}
const SEVERITY_COLORS := {"error": Color("#ff7b72"), "warning": Color("#e3b341")}
const ROUTE_NAMES := {"base": "拠点", "new_base": "拠点", "faction": "勢力", "person": "人材",
	"person_equipment": "人材", "roster": "兵種", "equipment_definition": "装備", "skill": "技",
	"skill_definition": "技", "event": "イベント", "repair_battle_switch": "地図"}


static func severity_of(issue: Dictionary) -> String:
	if issue.has("severity"):
		return String(issue.severity)
	return "warning" if issue.has("track") else "error"


static func category_of(issue: Dictionary) -> String:
	if issue.has("track"):
		return "演出"
	return String(ROUTE_NAMES.get(String(issue.get("route", "")), "作品"))


static func summary(found: Array[Dictionary]) -> String:
	var errors := found.filter(func(issue: Dictionary) -> bool: return severity_of(issue) == "error").size()
	return "誤り %d・注意 %d" % [errors, found.size() - errors]


func _ready() -> void:
	title = "作品の検査" if repair_title.is_empty() else "欠落素材を修復"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(690, 260)
	add_child(layout)
	var note := Label.new()
	note.name = "StrategyProjectSummary"
	note.text = "確認する項目はありません。" if issues.is_empty() else "確認する項目 %d 件（%s）" % [issues.size(), summary(issues)]
	if not repair_title.is_empty():
		note.text = "作品「%s」　欠落素材の使用箇所 %d 件" % [repair_title, issues.size()]
	var top := HBoxContainer.new()
	layout.add_child(top)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(note)
	_filter = OptionButton.new()
	_filter.name = "StrategyProjectFilter"
	for caption: String in ["すべて", "誤りだけ", "注意だけ"]:
		_filter.add_item(caption)
	_filter.tooltip_text = "誤り＝遊べなくなる所。注意＝遊べるが直した方がよい所。"
	_filter.item_selected.connect(func(_i: int): _fill())
	_filter.visible = repair_title.is_empty() and not issues.is_empty()
	top.add_child(_filter)
	_list = ItemList.new()
	_list.name = "StrategyProjectIssues"
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size.y = 165
	_list.item_activated.connect(_follow)
	_list.item_selected.connect(_select_issue)
	layout.add_child(_list)
	_jump = Button.new()
	_jump.text = "問題の場所へ"
	_jump.pressed.connect(_open_selected)
	_jump.disabled = true
	layout.add_child(_jump)
	_fill()


func _fill() -> void:
	_list.clear()
	var wanted: String = ["", "error", "warning"][_filter.selected if _filter.selected >= 0 else 0]
	for issue: Dictionary in issues:
		var severity := severity_of(issue)
		if not wanted.is_empty() and severity != wanted:
			continue
		var text := String(issue.message)
		if repair_title.is_empty():
			# 文が種類の名前で始まるなら、種類は重ねて書かない。
			var category := category_of(issue)
			text = "［%s］%s" % [SEVERITY_NAMES[severity], text if text.begins_with(category) else "%s：%s" % [category, text]]
		_list.add_item(text)
		var index := _list.item_count - 1
		_list.set_item_metadata(index, issue)
		var can_jump := not String(issue.get("route", "")).is_empty()
		_list.set_item_tooltip(index, String(issue.message) + ("\nダブルクリックで問題の場所へ" if can_jump else ""))
		if repair_title.is_empty():
			_list.set_item_custom_fg_color(index, SEVERITY_COLORS[severity])
	if _list.item_count > 0:
		_list.select(0)
		_select_issue(0)
	else:
		_jump.disabled = true


func _select_issue(index: int) -> void:
	var issue: Dictionary = _list.get_item_metadata(index)
	_jump.disabled = String(issue.route).is_empty()


func _open_selected() -> void:
	var selection := _list.get_selected_items()
	if not selection.is_empty():
		_follow(selection[0])


# 先に一覧を閉じ、押した場所を既存の編集画面で開く。
func _follow(index: int) -> void:
	var issue: Dictionary = _list.get_item_metadata(index)
	if String(issue.route).is_empty():
		return
	hide()
	fix_requested.emit(issue)
	queue_free()


# 作品の状態だけを調べ、変更はそれぞれの編集画面に任せる。
static func inspect(data: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var bases := _by_id(_records(data.get("bases")))
	var factions := _by_id(_records(data.get("factions")))
	var events := _by_id(_records(data.get("events")))
	_inspect_bases(result, bases, factions)
	_inspect_factions(result, factions, bases)
	_inspect_people(result, _records(data.get("persons")), factions, bases, data)
	_inspect_skill_effects(result, data)
	_inspect_equipment(result, data)
	var intro: Variant = data.get("intro_events", {})
	var timing_warnings: Array[Dictionary] = []
	var valid_events := _inspect_events(result, events, bases, intro, timing_warnings)
	for issue: Dictionary in Composition.issues(data):
		_add(result, "event", issue.event, "%s　%s" % [issue.label, issue.problem], issue.node)
	# 詳しい誤りがまだなければ、保存・試遊の検査にも進む（注意だけなら試遊側の誤りを見落とさない）。
	if not result.any(func(issue: Dictionary) -> bool: return severity_of(issue) == "error"):
		var first := Author.validate(data)
		if not first.is_empty():
			_add(result, "", "", "保存・試遊の検査　" + first)
	_inspect_event_routes(result, valid_events, intro)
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
		if not bases.has(base) or (faction != "" and bases[base].get("owner", "") != faction):
			_add(out, "person", id, label + "の初期配置拠点を確認してください。")
		for role in ["leader", "troop"]:
			if not units.has(person.get(role)):
				_add(out, "roster", id, label + "の%sの兵種が見つかりません。" % ("隊長" if role == "leader" else "配下"))
		if person.has("battle_skill") and skills is Dictionary and not skills.has(person.battle_skill):
			_add(out, "skill", id, label + "に割り当てた技が見つかりません。")


static func _inspect_events(out: Array[Dictionary], events: Dictionary, bases: Dictionary, intro: Variant,
		timing_warnings: Array[Dictionary]) -> Dictionary:
	var valid := {}
	var audio_lengths := {}
	for id: String in events:
		var event: Dictionary = events[id]
		var label := "イベント「%s」" % event.get("name", id)
		var nodes := _by_id(_records(event.get("nodes")))
		var count := out.size()
		for node_id: String in nodes:
			var node: Dictionary = nodes[node_id]
			var scene := label + "の「%s」" % node.get("title", node_id)
			if node.get("kind") == "shot" and node.get("shot") is Dictionary:
				_inspect_mask_files(out, id, node_id, scene, node.shot, 0)
				var ordered := Cuts.upgrade_layer_order(node.shot)
				for warning in Timing.inspect(ordered, audio_lengths):
					timing_warnings.append({"route": "event", "severity": "warning", "id": id, "node": node_id, "track": warning.track,
						"time": warning.time, "message": "%s　%.2f秒　%s" % [scene, warning.time, warning.message]})
			if node.get("kind") == "battle":
				_inspect_battle_links(out, id, scene, node, bases, nodes)
				continue
			if node.get("kind") == "end" and (not _chapter_exists(node.get("next_event", ""), events)
					or node.get("next_event") == id):
				_add(out, "event", id, scene + "の次章が見つからないか、同じイベントを指しています。", node_id)
			for link: Variant in _scene_links(node):
				if not nodes.has(link):
					_add(out, "event", id, scene + "からつながる場面が見つかりません。", node_id)
					break
		if not _chapter_exists(event.get("next_event", ""), events):
			_add(out, "event", id, label + "の次章が見つかりません。")
		if out.size() == count:
			var invalid := Flow.validate(event)
			if not invalid.is_empty():
				_add(out, "event", id, label + "　" + invalid)
			else:
				valid[id] = event
	if intro is Dictionary:
		var first := String(events.keys()[0]) if not events.is_empty() else ""
		for event: Variant in intro.values():
			if not events.has(event):
				_add(out, "event", first, "勢力の開始イベントが見つかりません。正しいイベントを開始に指定してください。")
	return valid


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


# マスクを使う帯と、修理のために開く場面を知らせる。
static func _inspect_mask_files(out: Array[Dictionary], event: String, node: String, title: String, shot: Dictionary, depth: int) -> void:
	if depth > Cuts.COMPOSITION_MAX_DEPTH or not shot.get("tracks", []) is Array:
		return
	for track: Variant in shot.get("tracks", []):
		if not track is Dictionary:
			continue
		var mask: Variant = track.get("mask")
		if mask is Dictionary:
			var path: Variant = mask.get("source")
			if path is String and path.get_extension().to_lower() == "png" and not FileAccess.file_exists(Rig.image_path(BattleCutscene.STRATEGY_SOURCE, path)):
				var label := str(track.get("title", track.get("id", "")))
				_add(out, "event", event, "%sの帯「%s」のマスク画像が見つかりません。 %s" % [title, label, path], node)
		if track.get("kind") == Cuts.COMPOSITION and track.get("shot") is Dictionary:
			_inspect_mask_files(out, event, node, title, track.shot, depth + 1)


# 場面と次章の接続を調べる。Luaの分岐はどちらにも進めるものとして扱う。
static func _inspect_event_routes(out: Array[Dictionary], events: Dictionary, intro: Variant) -> void:
	var next_scenes := {}
	var previous_scenes := {}
	var possible_exits := []
	var scenes := {}
	for id: String in events:
		var event: Dictionary = events[id]
		for scene: Dictionary in event.nodes:
			var at := [id, scene.id]
			var following := []
			scenes[at] = scene
			if scene.kind == "end":
				var chapter: String = scene.get("next_event", event.get("next_event", ""))
				if events.has(chapter):
					following.append([chapter, events[chapter].start])
				else:
					# 次章なしなら結末。壊れた次章は参照の検査で案内済みなので、そこで判断を保留する。
					possible_exits.append(at)
			else:
				for node_id: String in _scene_links(scene):
					following.append([id, node_id])
			next_scenes[at] = following
			for after: Array in following:
				if not previous_scenes.has(after):
					previous_scenes[after] = []
				previous_scenes[after].append(at)

	var roots := []
	var chapters: Array = intro.values() if intro is Dictionary and not intro.is_empty() else events.keys()
	for id: Variant in chapters:
		if events.has(id):
			roots.append([id, events[id].start])
	var reachable := _walk_event_links(roots, next_scenes)
	var can_finish := _walk_event_links(possible_exits, previous_scenes)
	var entries := roots.duplicate()
	for at: Array in reachable:
		if can_finish.has(at):
			entries.append_array(next_scenes[at])
	# 開始点か、結末に行ける流れから外れた最初の場面だけを一覧に出す。
	var reported := {}
	for at: Array in entries:
		if can_finish.has(at) or reported.has(at):
			continue
		reported[at] = true
		var event: Dictionary = events[at[0]]
		var scene: Dictionary = scenes[at]
		_add(out, "event", at[0], "イベント「%s」の「%s」から結末へ進む道がありません。" %
			[event.get("name", at[0]), scene.get("title", at[1])], at[1])


# 前向きは開始から入れる場面、逆向きは結末まで進める場面を集める。
static func _walk_event_links(start: Array, links: Dictionary) -> Dictionary:
	var pending := start.duplicate()
	var visited := {}
	for at: Array in pending:
		visited[at] = true
	var index := 0
	while index < pending.size():
		var at: Array = pending[index]
		index += 1
		for next: Array in links.get(at, []):
			if not visited.has(next):
				visited[next] = true
				pending.append(next)
	return visited


static func _scene_links(node: Dictionary) -> Array:
	match node.get("kind"):
		"shot", "dialogue", "lua_effect": return [node.get("next")]
		"battle":
			var routes := [node.get("win"), node.get("lose")]
			if node.has("retreat"):
				routes.append(node.retreat)
			if node.has("timeout"):
				routes.append(node.timeout)
			return routes
		"branch": return [node.get("yes"), node.get("no")]
		"choice":
			return _records(node.get("options")).map(func(option: Dictionary) -> Variant: return option.get("next"))
	return []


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
