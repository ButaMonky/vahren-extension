# 原作式の技（kind "classic"）の編集画面（docs/codex/tasks/CLASSIC-SKILL.md §5 段階7、#1497）。
# 3つの列で作る：部品の木（どの部品からどの部品が出るか）・選んだ部品の欄・再生と「Lua で書くと」。
# この Node（選んだ部品の欄）を技の画面の右の列に置き、side（木・再生・Lua）を真ん中の列に置く。
# 欄の名前・型・説明は classic_skill.gd の FIELDS を使う（検査・Lua 表示と同じ表）。
extends VBoxContainer

signal edited

const Classic := preload("res://scripts/classic_skill.gd")
const Playback := preload("classic_skill_playback.gd")
const PlaybackView := preload("classic_skill_playback_view.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")

const FUNC_LABELS := {"sword": "sword（隣の敵へ）", "missile": "missile（弾）", "heal": "heal（回復）",
	"summon": "summon（召喚）", "status": "status（能力の変化）",
	"none": "none（働きなし：直接は使わない。原作の func なし）"}
const STR_LABELS := {"attack": "攻撃", "magic": "魔力", "attack_magic": "攻撃と魔力", "attack_dext": "攻撃と技量",
	"magic_dext": "魔力と技量", "fix": "固定の量"}
const OPEN_GROUPS := ["基本", "つなぎ"]
const ERROR_COLOR := Color(1.0, 0.55, 0.5)
# 真ん中の列の幅。折り返す文字に幅を持たせ、狭い幅で折り返して窓が縦に伸びるのを防ぐ。
const SIDE_WIDTH := 260

var scenario: Dictionary
var skill_id: String
var skill: Dictionary
var selected := ""
var side: VBoxContainer
var tree: Tree
var problem_label: Label
var lua_text: TextEdit
var playback_view: Control
var _fields: VBoxContainer
var _name_field: LineEdit
var _entry_button: Button
var _delete_button: Button
var _part_message: Label
var _attr_index := {}
var _preview_owner_hint: Label
var _preview_owner_clear: Button
signal preview_owner_cleared


func _init(work: Dictionary, id: String) -> void:
	scenario = work
	skill_id = id
	skill = work.battle_skills[id]
	name = "ClassicSkillEditor"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attr_index = UnitStats.attribute_index(UnitStats.load_attributes())
	if not skill.get("parts") is Dictionary:
		skill["parts"] = {}
	var order := Classic.part_order(skill, skill_id)
	selected = String(skill.get("entry", "")) if skill.parts.has(String(skill.get("entry", ""))) else (order[0] if not order.is_empty() else "")
	_build_side()
	_build_fields_column()
	_refresh_tree()
	_show_part()
	_after_edit(false)


# ---------- 真ん中の列：部品の木・再生・Lua ----------
func _build_side() -> void:
	side = VBoxContainer.new()
	side.name = "ClassicSkillSide"
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var caption := Label.new()
	caption.text = "部品の木（入口から、当たったときなどに出す部品をたどる）"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.x = SIDE_WIDTH
	side.add_child(caption)
	tree = Tree.new()
	tree.name = "ClassicPartTree"
	tree.custom_minimum_size = Vector2(SIDE_WIDTH, 140)
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.item_selected.connect(_on_tree_selected)
	side.add_child(tree)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	var add := Button.new()
	add.name = "ClassicAddPart"
	add.text = "部品を追加"
	add.pressed.connect(add_part)
	buttons.add_child(add)
	_entry_button = Button.new()
	_entry_button.name = "ClassicMakeEntry"
	_entry_button.text = "入口にする"
	_entry_button.pressed.connect(func(): make_entry(selected))
	buttons.add_child(_entry_button)
	_delete_button = Button.new()
	_delete_button.name = "ClassicDeletePart"
	_delete_button.text = "部品を消す"
	_delete_button.pressed.connect(func(): delete_part(selected))
	buttons.add_child(_delete_button)
	_part_message = Label.new()
	_part_message.name = "ClassicPartMessage"
	_part_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_part_message.custom_minimum_size.x = SIDE_WIDTH
	side.add_child(_part_message)

	side.add_child(HSeparator.new())
	var play_caption := Label.new()
	play_caption.text = "再生（撃ち手が的へ技を1回使う。5秒）"
	side.add_child(play_caption)
	playback_view = PlaybackView.new()
	playback_view.name = "ClassicPlayback"
	playback_view.custom_minimum_size = Vector2(SIDE_WIDTH, 130)
	playback_view.rebuild = _make_playback
	side.add_child(playback_view)
	playback_view.add_controls(side)
	_preview_owner_hint = Label.new()
	_preview_owner_hint.name = "ClassicPreviewOwnerHint"
	_preview_owner_hint.hide()
	side.add_child(_preview_owner_hint)
	_preview_owner_clear = Button.new()
	_preview_owner_clear.name = "ClassicPreviewOwnerClear"
	_preview_owner_clear.text = "下見の術者指定を解除"
	_preview_owner_clear.hide()
	_preview_owner_clear.pressed.connect(func(): preview_owner_cleared.emit())
	side.add_child(_preview_owner_clear)

	side.add_child(HSeparator.new())
	var lua_row := HBoxContainer.new()
	side.add_child(lua_row)
	var lua_caption := Label.new()
	lua_caption.text = "Lua で書くと（読み取り専用）"
	lua_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lua_row.add_child(lua_caption)
	var copy := Button.new()
	copy.name = "ClassicLuaCopy"
	copy.text = "写す"
	copy.tooltip_text = "この文字をクリップボードに写します"
	copy.pressed.connect(func(): DisplayServer.clipboard_set(lua_text.text))
	lua_row.add_child(copy)
	lua_text = TextEdit.new()
	lua_text.name = "ClassicLuaText"
	lua_text.editable = false
	lua_text.custom_minimum_size = Vector2(SIDE_WIDTH, 120)
	lua_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	side.add_child(lua_text)


func _make_playback() -> RefCounted:
	return Playback.new(skill, skill_id, scenario.get("battle_skills", {}), _attr_index)


# ---------- 右の列：選んだ部品の欄 ----------
func _build_fields_column() -> void:
	problem_label = Label.new()
	problem_label.name = "ClassicSkillProblem"
	problem_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(problem_label)
	_fields = VBoxContainer.new()
	_fields.name = "ClassicPartFields"
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_fields)


func _show_part() -> void:
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	var parts: Dictionary = skill.parts
	_entry_button.disabled = selected.is_empty() or selected == skill.get("entry")
	_delete_button.disabled = selected.is_empty() or selected == skill.get("entry")
	if selected.is_empty() or not parts.get(selected) is Dictionary:
		var none := Label.new()
		none.text = "左の木で部品を選んでください。"
		_fields.add_child(none)
		return
	var part: Dictionary = parts[selected]
	var head := GridContainer.new()
	head.columns = 2
	_fields.add_child(head)
	_label(head, "部品の名前", "英数字と _（%d 文字まで）。ほかの部品や技から「技ID#部品名」で指せます。" % Classic.NAME_MAX)
	_name_field = LineEdit.new()
	_name_field.name = "ClassicPartName"
	_name_field.text = selected
	_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_field.text_submitted.connect(func(value: String): rename_part(selected, value))
	_name_field.focus_exited.connect(func():
		if is_instance_valid(_name_field) and _name_field.text != selected:
			rename_part(selected, _name_field.text))
	head.add_child(_name_field)
	_label(head, "説明", "部品の一行の説明（木と「Lua で書くと」に出ます。%d 文字まで）" % Classic.NOTE_MAX)
	var note := LineEdit.new()
	note.name = "ClassicPartNote"
	note.text = String(part.get("note", ""))
	note.max_length = Classic.NOTE_MAX
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.text_changed.connect(func(value: String):
		if value.is_empty():
			part.erase("note")
		else:
			part["note"] = value
		_after_edit())
	head.add_child(note)
	for group: Dictionary in Classic.field_groups():
		_add_group(part, group)
	var unknown: Array[String] = []
	for key: Variant in part:
		if key is String and not key in Classic.PART_META and Classic.field(key).is_empty():
			unknown.append(key)
	if not unknown.is_empty():
		unknown.sort()
		var rest := Label.new()
		rest.name = "ClassicUnknownFields"
		rest.text = "表に無い欄（消さずに残しています）：%s" % "、".join(unknown)
		rest.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_fields.add_child(rest)


func _add_group(part: Dictionary, group: Dictionary) -> void:
	var fold := FoldableContainer.new()
	fold.name = "ClassicGroup_%s" % group.name
	var later := int(group.stage) > Classic.WORKING_STAGE
	fold.title = String(group.name) + ("（保存だけ。戦闘で効くのは後の段階）" if later else "")
	var used := false
	for row: Array in group.fields:
		used = used or part.has(row[0])
	fold.folded = not (used or group.name in OPEN_GROUPS)
	_fields.add_child(fold)
	var grid := GridContainer.new()
	grid.columns = 2
	fold.add_child(grid)
	for row: Array in group.fields:
		_label(grid, String(row[1]), "%s：%s" % [row[0], row[4]] if String(row[4]) != "" else String(row[0]))
		grid.add_child(_field_control(part, row))


func _label(parent: Control, text: String, tip: String) -> void:
	var label := Label.new()
	label.text = text
	label.tooltip_text = tip
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(label)


func _field_control(part: Dictionary, row: Array) -> Control:
	var key: String = row[0]
	match String(row[2]):
		"bool":
			var box := CheckBox.new()
			box.name = "ClassicField_" + key
			box.button_pressed = part.get(key) == true
			box.toggled.connect(func(on: bool):
				if on:
					part[key] = true
				else:
					part.erase(key)
				_after_edit())
			return box
		"func":
			var choice := OptionButton.new()
			choice.name = "ClassicField_" + key
			choice.add_item("指定なし（missile）")
			choice.set_item_metadata(0, "")
			var names: Array = Classic.FUNCS + [Classic.FUNC_NONE]   # none は働きなし（#2288）。最後に並べる
			for func_name: String in names:
				choice.add_item(FUNC_LABELS.get(func_name, func_name))
				choice.set_item_metadata(choice.item_count - 1, func_name)
			choice.select(maxi(0, names.find(String(part.get(key, ""))) + 1))
			choice.item_selected.connect(func(index: int):
				var value: String = choice.get_item_metadata(index)
				if value.is_empty():
					part.erase(key)
				else:
					part[key] = value
				_after_edit())
			return choice
		"str":
			return _str_control(part, key)
	var line := LineEdit.new()
	line.name = "ClassicField_" + key
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.text = _shown(part.get(key), String(row[2])) if part.has(key) else ""
	match String(row[2]):
		"num": line.placeholder_text = "数"
		"refs": line.placeholder_text = "部品名（、で区切る。別の技は 技ID#部品名）"
		"mixed": line.placeholder_text = "数・true/false・文字"
	line.text_changed.connect(func(value: String):
		var parsed := _parse(value, String(row[2]), Classic.reference_limit(part, key), key)
		line.modulate = Color.WHITE if parsed.ok else ERROR_COLOR
		if not parsed.ok:
			return
		if parsed.empty:
			part.erase(key)
		else:
			part[key] = parsed.value
		_after_edit())
	return line


func _str_control(part: Dictionary, key: String) -> Control:
	var row := HBoxContainer.new()
	row.name = "ClassicField_" + key
	var kind := OptionButton.new()
	kind.name = "Type"
	kind.add_item("指定なし")
	kind.set_item_metadata(0, "")
	for type: String in Classic.STR_TYPES:
		kind.add_item(STR_LABELS.get(type, type))
		kind.set_item_metadata(kind.item_count - 1, type)
	var power: Variant = part.get(key)
	kind.select(Classic.STR_TYPES.find(String(power.get("type", ""))) + 1 if power is Dictionary else 0)
	row.add_child(kind)
	var pct := SpinBox.new()
	pct.name = "Pct"
	pct.min_value = 0
	pct.max_value = 100000
	pct.suffix = "%"
	pct.value = float(power.get("pct", 100)) if power is Dictionary else 100.0
	pct.editable = power is Dictionary
	row.add_child(pct)
	var store := func():
		var type: String = kind.get_item_metadata(kind.selected)
		pct.editable = not type.is_empty()
		if type.is_empty():
			part.erase(key)
		else:
			var value: Dictionary = part.get(key, {}) if part.get(key) is Dictionary else {}
			value["type"] = type
			value["pct"] = _plain_number(pct.value)
			part[key] = value
		_after_edit()
	kind.item_selected.connect(func(_index: int): store.call())
	pct.value_changed.connect(func(_value: float):
		if part.get(key) is Dictionary:
			store.call())
	return row


# 欄の値を、編集の文字に直す。
static func _shown(value: Variant, kind: String) -> String:
	if kind == "refs" and value is Array:
		return "、".join(PackedStringArray(value.map(func(v): return str(v))))
	if value is bool:
		return "true" if value else "false"
	if value is float and is_finite(value) and value == floorf(value):
		return str(int(value))
	return str(value)


# 編集の文字を欄の値に直す。{"ok": 読めたか, "empty": 空（欄を消す）, "value": 値}
static func _parse(text: String, kind: String, limit := Classic.REF_MAX, key := "") -> Dictionary:
	var value := text.strip_edges()
	if value.is_empty():
		return {"ok": true, "empty": true}
	match kind:
		"num":
			if not value.is_valid_float():
				return {"ok": false}
			var number := float(value)
			if not Classic.number_ok(number, key):
				return {"ok": false}
			return {"ok": true, "empty": false, "value": _plain_number(number)}
		"refs":
			var refs: Array = []
			for piece in value.replace("，", ",").replace("、", ",").split(",", false):
				var ref := String(piece).strip_edges()
				if not ref.is_empty():
					refs.append(ref)
			if refs.is_empty():
				return {"ok": true, "empty": true}
			return {"ok": refs.size() <= limit, "empty": false, "value": refs}
		"mixed":
			if value in ["true", "on"]:
				return {"ok": true, "empty": false, "value": true}
			if value in ["false", "off"]:
				return {"ok": true, "empty": false, "value": false}
			if value.is_valid_float():
				return {"ok": absf(float(value)) <= Classic.NUMBER_LIMIT, "empty": false, "value": _plain_number(float(value))}
			return {"ok": true, "empty": false, "value": value}
	return {"ok": true, "empty": false, "value": value}


static func _plain_number(number: float) -> Variant:
	return int(number) if number == floorf(number) and absf(number) < 1e9 else number


# ---------- 部品の木 ----------
func _refresh_tree() -> void:
	tree.clear()
	var root := tree.create_item()
	var parts: Dictionary = skill.parts
	var entry := String(skill.get("entry", ""))
	var reached := {}
	if parts.has(entry):
		_tree_part(root, entry, "入口", reached, [])
	var rest: Array[String] = []
	for part_name: Variant in parts:
		if not reached.has(String(part_name)):
			rest.append(String(part_name))
	if not rest.is_empty():
		rest.sort()
		var away := tree.create_item(root)
		away.set_text(0, "入口から届かない部品")
		away.set_selectable(0, false)
		away.set_custom_color(0, Color(0.7, 0.7, 0.7))
		for part_name: String in rest:
			_tree_part(away, part_name, "", reached, [])


func _tree_part(parent: TreeItem, part_name: String, why: String, reached: Dictionary, path: Array) -> void:
	var part: Variant = skill.parts.get(part_name)
	var item := tree.create_item(parent)
	var note := String(part.get("note", "")) if part is Dictionary else ""
	item.set_text(0, "%s%s%s" % ["［%s］" % why if not why.is_empty() else "", part_name, "　" + note if not note.is_empty() else ""])
	item.set_metadata(0, part_name)
	item.set_tooltip_text(0, note)
	if part_name == selected:
		item.select(0)
	if part_name in path:
		item.set_text(0, item.get_text(0) + "（↩ 上に戻る）")
		return
	if reached.has(part_name):
		item.set_text(0, item.get_text(0) + "（上と同じ）")
		return
	reached[part_name] = true
	if not part is Dictionary:
		return
	var when := _next_when(part)
	for list: String in Classic.NEXT_LISTS:
		var refs: Variant = part.get(list)
		if not refs is Array:
			continue
		var label := when if list == "next" else String(Classic.field(list)[1])
		for ref: Variant in refs:
			var own := Classic.own_part(String(ref), skill_id)
			if not own.is_empty() and skill.parts.has(own):
				_tree_part(item, own, label, reached, path + [part_name])
			else:
				var other := tree.create_item(item)
				other.set_text(0, "［%s］%s（別の技の部品）" % [label, str(ref)])
				other.set_selectable(0, false)
				other.set_custom_color(0, Color(0.7, 0.8, 1.0))


static func _next_when(part: Dictionary) -> String:
	if part.get("next_first") == true:
		return "最初に"
	if float(part.get("next_interval", 0)) > 0:
		return "%sコマごと" % _shown(part.next_interval, "num")
	if part.get("next_last") == true:
		return "終わりに"
	return "当たったら"


func _on_tree_selected() -> void:
	var item := tree.get_selected()
	if item == null or item.get_metadata(0) == null:
		return
	var part_name := String(item.get_metadata(0))
	if part_name == selected:
		return
	select_part(part_name)


func select_part(part_name: String) -> void:
	selected = part_name
	_part_message.text = ""
	_show_part()
	_entry_button.disabled = selected == skill.get("entry")
	_delete_button.disabled = selected == skill.get("entry")


# ---------- 部品を足す・消す・名前を変える・入口にする ----------
func add_part() -> String:
	var parts: Dictionary = skill.parts
	if parts.size() >= Classic.PARTS_MAX:
		_part_message.text = "部品は %d 個までです。" % Classic.PARTS_MAX
		return ""
	var number := parts.size() + 1
	while parts.has("part_%d" % number):
		number += 1
	var part_name := "part_%d" % number
	parts[part_name] = {"func": "missile"}
	if not parts.has(String(skill.get("entry", ""))):
		skill["entry"] = part_name
	selected = part_name
	_after_edit()
	_show_part()
	_part_message.text = "「%s」を足しました。ほかの部品の「次の部品」に名前を書くとつながります。" % part_name
	return part_name


func make_entry(part_name: String) -> void:
	if not skill.parts.has(part_name):
		return
	skill["entry"] = part_name
	_after_edit()
	_show_part()


# 入口の部品は消さない。消す部品を指していた所（この技と、ほかの技の「技ID#部品名」）からも外す。
func delete_part(part_name: String) -> bool:
	var parts: Dictionary = skill.parts
	if not parts.has(part_name) or part_name == skill.get("entry"):
		_part_message.text = "入口の部品は消せません。先に別の部品を入口にしてください。"
		return false
	parts.erase(part_name)
	_rewrite_refs(part_name, "")
	selected = String(skill.entry)
	_after_edit()
	_show_part()
	_part_message.text = "「%s」を消しました。" % part_name
	return true


func rename_part(old_name: String, new_name: String) -> bool:
	new_name = new_name.strip_edges()
	if new_name == old_name or not skill.parts.has(old_name):
		return false
	if not Classic.valid_part_name(new_name) or skill.parts.has(new_name):
		_part_message.text = "部品の名前は英数字と _ の %d 文字以内で、ほかの部品と重ならない名前にしてください。" % Classic.NAME_MAX
		if is_instance_valid(_name_field):
			_name_field.text = old_name
		return false
	var parts: Dictionary = skill.parts
	var renamed := {}
	for key: String in parts:
		renamed[new_name if key == old_name else key] = parts[key]
	skill["parts"] = renamed
	if skill.get("entry") == old_name:
		skill["entry"] = new_name
	_rewrite_refs(old_name, new_name)
	selected = new_name
	_after_edit()
	_show_part()
	_part_message.text = "名前を「%s」に変えました（指していた所も直しました）。" % new_name
	return true


# この技の部品 old_name を指す参照を new_name に直す（空なら外す）。ほかの技の「技ID#部品名」も同じ。
func _rewrite_refs(old_name: String, new_name: String) -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	for other_id: Variant in skills:
		var other: Variant = skills[other_id]
		if not Classic.is_classic(other) or not other.get("parts") is Dictionary:
			continue
		for part: Variant in other.parts.values():
			if not part is Dictionary:
				continue
			for list: String in Classic.NEXT_LISTS:
				var refs: Variant = part.get(list)
				if not refs is Array:
					continue
				var kept: Array = []
				for ref: Variant in refs:
					var pieces := Classic.split_ref(String(ref))
					var points := pieces[1] == old_name and (pieces[0] == skill_id or (pieces[0].is_empty() and String(other_id) == skill_id))
					if not points:
						kept.append(ref)
					elif not new_name.is_empty():
						kept.append(new_name if pieces[0].is_empty() else "%s#%s" % [skill_id, new_name])
				if kept.is_empty():
					part.erase(list)
				else:
					part[list] = kept


# ---------- 直すたびに ----------
func _after_edit(notify := true) -> void:
	var problem := Classic.shape_problem(skill)
	if problem.is_empty():
		problem = Classic.reference_problem(skill, scenario.get("battle_skills", {}))
	problem_label.text = "原作式の技「%s」：%s" % [skill_id, problem if not problem.is_empty() else "部品 %d 個。形に誤りはありません。" % skill.parts.size()]
	problem_label.modulate = ERROR_COLOR if not problem.is_empty() else Color.WHITE
	lua_text.text = Classic.lua_text(skill, skill_id)
	_refresh_tree()
	playback_view.mark_stale()
	if notify:
		edited.emit()


func set_preview_owner(path: String, person_name: String) -> void:
	playback_view.set_preview_caster_chip(path)
	_preview_owner_hint.text = "下見の術者: " + person_name
	_preview_owner_hint.visible = not path.is_empty()
	_preview_owner_clear.visible = not path.is_empty()
