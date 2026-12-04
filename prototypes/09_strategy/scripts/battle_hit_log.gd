# 戦闘エンジンの確定済み通知を読む、作者用の命中ログ。
extends PanelContainer

const CombatSkill := preload("res://scripts/combat_skill.gd")
const Sim := preload("res://scripts/battle_sim.gd")
enum NativeEvent { HIT = 0, HAZARD = 3, EFFECT = 4, HEAL = 5 }
const LIMIT := 160
var _history: Array[PackedStringArray] = []
var _next := 0
var _last_tick := -1
var _battle_id := 0
var _known_units := 0
var _names := {}
var _skills := {}
var _followups := {}
var _table := Tree.new()
var _filter := LineEdit.new()
var _dirty := false
var _refresh_in := 0.0


func _ready() -> void:
	name = "BattleHitLog"
	anchor_right = 0.64
	anchor_bottom = 0.54
	offset_left = 12
	offset_top = 130
	offset_right = -8
	offset_bottom = -8
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#18222bef")
	background.set_corner_radius_all(5)
	add_theme_stylebox_override("panel", background)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var box := VBoxContainer.new()
	margin.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	var title := Label.new()
	title.text = "技の命中ログ（最新%d件）" % LIMIT
	header.add_child(title)
	_filter.name = "HitLogFilter"
	_filter.placeholder_text = "技・人材・兵種・番号で絞り込み"
	_filter.clear_button_enabled = true
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.text_changed.connect(func(_value: String): _refresh())
	header.add_child(_filter)
	var close := Button.new()
	close.text = "閉じる（F8）"
	close.pressed.connect(hide)
	header.add_child(close)
	_table.name = "HitLogRows"
	_table.hide_root = true
	_table.columns = 5
	_table.column_titles_visible = true
	var titles := ["刻み", "技・効果", "発生元", "対象", "通知量"]
	var widths := [55, 200, 215, 155, 70]
	for column in titles.size():
		_table.set_column_title(column, titles[column])
		_table.set_column_title_alignment(column, HORIZONTAL_ALIGNMENT_RIGHT if column in [0, 4] else HORIZONTAL_ALIGNMENT_LEFT)
		_table.set_column_expand(column, column in [1, 2, 3])
		_table.set_column_custom_minimum_width(column, widths[column] if column in [0, 4] else 75)
		if column in [1, 2, 3]:
			_table.set_column_expand_ratio(column, widths[column])
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_table)
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))


# 隊長の番号は元の出撃枠に結び付ける。昇格した兵には元の隊長の技名を付けない。
func start(sim: RefCounted, stage: Dictionary, core: RefCounted) -> void:
	_last_tick = sim.tick
	_known_units = sim.n
	show()
	if _battle_id == sim.get_instance_id():
		_refresh()
		return
	_battle_id = sim.get_instance_id()
	_history.clear()
	_names.clear()
	_skills.clear()
	_followups.clear()
	_next = 0
	var owners: Array = stage.get("_owners", [])
	for slot in mini(stage.squads.size(), sim.stage_squad_ids.size()):
		var squad: int = sim.stage_squad_ids[slot]
		if squad < 0 or sim.squad_members[squad].is_empty():
			continue
		var unit: int = sim.squad_members[squad][0]
		var deployed: Dictionary = stage.squads[slot]
		var person: Dictionary = core.persons.get(owners[slot], {}) if core != null and slot < owners.size() else {}
		if slot < owners.size():
			_names[unit] = "%s #%d" % [person.get("name", owners[slot]), unit]
		elif not String(deployed.get("leader_name", "")).is_empty():
			_names[unit] = "%s #%d" % [deployed.leader_name, unit]
		var skill: Variant = deployed.get("leader_skill")
		if skill is Dictionary and skill.get("name") is String and sim.types[sim.utype[unit]].has(skill.get("kind", "")):
			var skill_id: String = person.get("battle_skill", "")
			var saved_skills: Dictionary = core.scenario.get("battle_skills", {}) if core != null else {}
			_skills[unit] = "%s [%s]" % [skill.name, skill_id] if saved_skills.get(skill_id) == skill else String(skill.name)
			var follow: Variant = deployed.get("leader_impact_followup")
			if follow is Dictionary and follow.get("field") is Dictionary and follow.field.get("name") is String:
				_followups[Vector2i(unit, 0)] = follow.field.name
			if follow is Dictionary:
				var range_end: Dictionary = follow.get("range_end", {}).get("field", {})
				if range_end.get("name") is String:
					_followups[Vector2i(unit, 1)] = range_end.name
				var flight: Dictionary = follow.get("flight", {}).get("field", {})
				if flight.get("name") is String:
					_followups[Vector2i(unit, 2)] = flight.name
				var child: Dictionary = follow.get("child", {}).get("projectile", {})
				if child.get("name") is String:
					_followups[Vector2i(unit, 3)] = child.name
				var options: Array = follow.get("child", {}).get("projectiles", [])
				for child_index in options.size():
					if options[child_index].get("name") is String:
						_followups[Vector2i(unit, 4 + child_index)] = options[child_index].name
		var definition: Dictionary = sim.types[sim.utype[unit]]
		var flight_names: Array = definition.get("homing_mixed_flight_names", [])
		for child_index in flight_names.size():
			_followups[Vector2i(unit, _child_key(child_index))] = flight_names[child_index]
		var groups: Dictionary = definition.get("field_options", {})
		for channel in CombatSkill.FIELD_OPTION_BRANCHES.size():
			var group: Dictionary = groups.get(CombatSkill.FIELD_OPTION_BRANCHES[channel], {})
			var choices: Array = group.get("names", [])
			for slot_index in choices.size():
				_followups[Vector2i(unit, _field_option_key(channel, slot_index))] = choices[slot_index]
		var terminal: Dictionary = definition.get("homing_terminal_child_names", {})
		for child_slot: int in terminal:
			_followups[Vector2i(unit, _child_key(child_slot))] = terminal[child_slot]
	_refresh()


func editing_filter() -> bool:
	return visible and _filter.has_focus()

static func _child_key(slot: int) -> int:
	return 4 + slot + (3 * CombatSkill.CHILD_OPTION_LIMIT if slot >= CombatSkill.CHILD_OPTION_LIMIT else 0)


static func _field_option_key(channel: int, slot: int) -> int:
	return 4 + CombatSkill.CHILD_OPTION_LIMIT * (1 + channel) + slot



func _unit_name(sim: RefCounted, unit: int) -> String:
	if not _names.has(unit):
		var kind: Dictionary = sim.types[sim.utype[unit]]
		_names[unit] = "%s #%d" % [kind.get("name", sim.type_ids[sim.utype[unit]]), unit]
	return _names[unit]


func record(sim: RefCounted) -> void:
	if sim.tick == _last_tick:
		return
	_last_tick = sim.tick
	for unit in range(_known_units, sim.n):
		var caster: int = sim.summon_sources[unit]
		if caster >= 0:
			_append(sim.tick, "召喚・" + String(_skills.get(caster, "召喚")), _unit_name(sim, caster), _unit_name(sim, unit), "")
	_known_units = sim.n
	# get_events は読み取り専用。既存の表示や命中Luaの購読・消費方法を変更しない。
	var events: PackedFloat32Array = sim.native.get_events()
	for k in range(0, events.size(), 5):
		var kind := int(events[k])
		if kind not in [NativeEvent.HIT, NativeEvent.HAZARD, NativeEvent.EFFECT, NativeEvent.HEAL]:
			continue
		var source := int(events[k + 1])
		var target := int(events[k + 2])
		var flags := int(events[k + 3])
		var value := events[k + 4]
		var effect := ""
		var actor := "記録なし"
		match kind:
			NativeEvent.HIT, NativeEvent.HEAL:
				actor = _unit_name(sim, source)
				effect = _skills.get(source, "回復" if kind == NativeEvent.HEAL else "通常攻撃")
				if flags & Sim.HIT_HOMING_CHILD:
					var slot := Sim.homing_child_slot(flags)
					effect += " → " + String(_followups.get(Vector2i(source, _child_key(slot)), "子弾"))
					if flags & Sim.HIT_SECONDARY:
						effect += "（爆風）"
				elif flags & Sim.HIT_IMPACT_FIELD:
					var channel := 2 if (flags & Sim.HIT_FLIGHT_FIELD) != 0 else int((flags & Sim.HIT_RANGE_END_FIELD) != 0)
					var slot := Sim.homing_child_slot(flags)
					var key := Vector2i(source, _field_option_key(channel, slot) if slot >= 0 else channel)
					effect += " → " + String(_followups.get(key, "派生設置"))
				elif flags & Sim.HIT_SECONDARY:
					effect += "（爆風）"
				var nested := Sim.homing_chain_slot(flags)
				if nested >= 0:
					var metadata: Array = sim.types[sim.utype[source]].get("homing_chain_metadata", [])
					if nested < metadata.size():
						effect = String(_skills.get(source, "技")) + " → " + String(metadata[nested].name)
						if flags & Sim.HIT_SECONDARY:
							effect += "（爆風）"
				var caster: int = sim.summon_sources[source]
				if caster >= 0:
					actor += "（召喚元 %s・%s）" % [_unit_name(sim, caster), _skills.get(caster, "召喚")]
				if kind == NativeEvent.HIT:
					value = -value
			NativeEvent.HAZARD:
				effect = "危険区域（6刻み換算）"
				value = -value
			NativeEvent.EFFECT:
				# 同じ刻みの全状態効果が合算され、個別の効果名や付与者は通知されない。
				effect = "状態効果（合計）"
		_append(sim.tick, effect, actor, _unit_name(sim, target), "%+.2f" % value)


func _append(tick: int, effect: String, actor: String, target: String, amount: String) -> void:
	var row := PackedStringArray([str(tick), effect, actor, target, amount])
	if _history.size() < LIMIT:
		_history.append(row)
	else:
		_history[_next] = row
	_next = (_next + 1) % LIMIT
	_dirty = true


func _process(delta: float) -> void:
	_refresh_in -= delta
	if _dirty and _refresh_in <= 0.0 and _table.get_scroll().y <= 0:
		_refresh()


func _refresh() -> void:
	_dirty = false
	_refresh_in = 0.12
	_table.clear()
	var root := _table.create_item()
	var query := _filter.text.strip_edges()
	for offset in _history.size():
		var row := _history[posmod(_next - offset - 1, _history.size())]
		if not query.is_empty() and not " ".join(row).containsn(query):
			continue
		var item := _table.create_item(root)
		for column in row.size():
			item.set_text(column, row[column])
			item.set_tooltip_text(column, row[column])
		item.set_text_alignment(0, HORIZONTAL_ALIGNMENT_RIGHT)
		item.set_text_alignment(4, HORIZONTAL_ALIGNMENT_RIGHT)
