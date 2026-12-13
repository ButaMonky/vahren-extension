# 技の欄「合図」hooks の部品（BATTLE-HOOKS.md §7、段階 H5a #1608）。
#   1行＝1件（最大 Hooks.ENTRY_LIMIT 件）：合図・名前・回数・秒数・合図ごとの条件・「Lua」・削除。最後に「＋ 合図を足す」。
#   欄を直すたびに技の辞書 skill.hooks を書き換え、edited を出す。常に効く技（passive）は1件以上が要るので、
#   最後の1件は消せない。条件のうち画面に出さない細かい指定（触れたの to・origin・same_origin）は JSON に書いたまま残す。
extends VBoxContainer

signal edited

const Hooks := preload("res://scripts/battle_hooks.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const WATCH_ONLY := "（watch から呼ぶだけ）"
# 合図の一覧に出す順（§1 の表の順）。
const ORDER := ["fallen", "kill", "attacked", "hit", "summoned", "level_up", "hp_below", "status_added",
	"status_removed", "area_enter", "area_exit", "touch", "cast", "endured", "event_done"]
const SIDES := [["enemy", "敵"], ["ally", "味方"], ["both", "両方"]]
const DEFAULT_LUA := "-- 合図が起きたときに動く Lua（例：exp_add(hook_unit(), 5)）"

var skill: Dictionary
var _problem: Label


func _init(p_skill: Dictionary) -> void:
	skill = p_skill
	name = &"SkillHooksPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_rebuild()


func _entries() -> Array:
	if not skill.get("hooks") is Array:
		skill["hooks"] = []
	return skill.hooks


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var caption := Label.new()
	caption.name = &"SkillHooksCaption"
	caption.text = "合図（○○した時にこの Lua を動かす）"
	add_child(caption)
	var entries := _entries()
	for i in entries.size():
		if entries[i] is Dictionary:
			add_child(_row(i, entries[i]))
	var add := Button.new()
	add.name = &"SkillHookAdd"
	add.text = "＋ 合図を足す"
	add.disabled = entries.size() >= Hooks.ENTRY_LIMIT
	add.tooltip_text = "合図は1つの技に%d件までです。" % Hooks.ENTRY_LIMIT if add.disabled else ""
	add.pressed.connect(_add_entry)
	add_child(add)
	_problem = Label.new()
	_problem.name = &"SkillHooksProblem"
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_problem)
	_check()
	# 技の欄が無いときは保存の形を変えない（空の hooks を書かない）。
	if entries.is_empty() and not _needs_one():
		skill.erase("hooks")


func _row(index: int, entry: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "SkillHookRow%d" % index
	var line := HBoxContainer.new()
	box.add_child(line)
	var on := OptionButton.new()
	on.name = &"SkillHookOn"
	on.add_item(WATCH_ONLY)
	on.set_item_metadata(0, "")
	for id: String in ORDER:
		on.add_item(Hooks.NAMES[id])
		on.set_item_metadata(on.item_count - 1, id)
	var current := Hooks.resolve(entry.get("on", ""))
	for i in on.item_count:
		if on.get_item_metadata(i) == current:
			on.select(i)
	on.item_selected.connect(func(at: int): _set_on(entry, String(on.get_item_metadata(at))))
	on.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	on.fit_to_longest_item = false
	line.add_child(on)
	# 設定の列は狭い（約 430px）ので、合図・Lua・削除の行と、名前・回数・秒数の行に分ける。
	var second := HBoxContainer.new()
	second.name = &"SkillHookOptions"
	var hook_name := LineEdit.new()
	hook_name.name = &"SkillHookName"
	hook_name.placeholder_text = "名前（watch で使う）"
	hook_name.text = String(entry.get("name", ""))
	hook_name.custom_minimum_size.x = 120
	hook_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hook_name.max_length = Hooks.NAME_BYTES
	hook_name.text_changed.connect(func(text: String):
		if text.is_empty():
			entry.erase("name")
		else:
			entry["name"] = text
		_changed())
	second.add_child(hook_name)
	_spin(second, "SkillHookTimes", "回数", entry, "times", 0, Hooks.TIMES_MAX, 1, "1戦闘で動く回数（0＝何度でも）")
	_spin(second, "SkillHookSeconds", "秒", entry, "seconds", 0, Hooks.SECONDS_MAX, 0.5, "戦闘の始まりから何秒の間だけ効くか（0＝ずっと）")
	var lua := Button.new()
	lua.name = &"SkillHookLua"
	lua.text = "Lua…"
	lua.tooltip_text = "合図が起きたときに動く Lua を書きます。"
	lua.pressed.connect(_open_lua.bind(entry))
	line.add_child(lua)
	var remove := Button.new()
	remove.name = &"SkillHookRemove"
	remove.text = "削除"
	remove.disabled = _needs_one() and _entries().size() <= 1
	if remove.disabled:
		remove.tooltip_text = "常に効く技には合図が1つ以上要ります。"
	remove.pressed.connect(func():
		_entries().erase(entry)
		_changed(true))
	line.add_child(remove)
	box.add_child(second)
	var params := _params(entry, current)
	if params != null:
		box.add_child(params)
	return box


# 合図ごとの条件の欄（§1 の「条件の欄」）。無い合図は null。
func _params(entry: Dictionary, on: String) -> Control:
	var line := HBoxContainer.new()
	line.name = &"SkillHookParams"
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 24
	line.add_child(spacer)
	match on:
		"hp_below":
			_spin(line, "SkillHookPercent", "体力（％）", entry, "percent", 1, 99, 1, "体力がこの％を切ったときに動きます。")
		"status_added", "status_removed":
			_text(line, "SkillHookStatus", "状態ID", "空＝どれでも", entry, "status", false)
		"area_enter", "area_exit":
			_text(line, "SkillHookArea", "区域", "区域の名前", entry, "area", true)
		"cast":
			_text(line, "SkillHookSkill", "技ID", "空＝どれでも", entry, "skill", false)
		"event_done":
			_text(line, "SkillHookEvent", "イベント", "空＝どれでも", entry, "event", false)
		"touch":
			_spin(line, "SkillHookDistance", "隙間（マス）", entry, "distance", 0, Hooks.TOUCH_DISTANCE_MAX, 0.1,
				"相手との体の縁どうしの隙間がこの値以下になったときに動きます。")
			if not entry.has("to"):
				var label := Label.new()
				label.text = "相手"
				line.add_child(label)
				var side := OptionButton.new()
				side.name = &"SkillHookSide"
				for pair: Array in SIDES:
					side.add_item(pair[1])
					side.set_item_metadata(side.item_count - 1, pair[0])
					if pair[0] == String(entry.get("side", "enemy")):
						side.select(side.item_count - 1)
				side.item_selected.connect(func(at: int):
					entry["side"] = String(side.get_item_metadata(at))
					_changed())
				line.add_child(side)
		_:
			return null
	return line


func _spin(parent: Container, node_name: String, caption: String, entry: Dictionary, key: String,
		low: float, high: float, step: float, tip: String) -> SpinBox:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var field := SpinBox.new()
	field.name = node_name
	field.min_value = low
	field.max_value = high
	field.step = step
	field.tooltip_text = tip
	var fallback: float = Hooks.TOUCH_DISTANCE_DEFAULT if key == "distance" else low
	field.value = float(entry.get(key, fallback))
	field.value_changed.connect(func(value: float):
		var whole := step >= 1.0
		# 回数・秒数の 0 は既定と同じなので書かない（保存の形を短く保つ）。
		if key in ["times", "seconds"] and value == 0.0:
			entry.erase(key)
		else:
			entry[key] = int(value) if whole else value
		_changed())
	parent.add_child(field)
	return field


func _text(parent: Container, node_name: String, caption: String, placeholder: String, entry: Dictionary, key: String,
		required: bool) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var field := LineEdit.new()
	field.name = node_name
	field.placeholder_text = placeholder
	field.text = String(entry.get(key, ""))
	field.custom_minimum_size.x = 160
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.max_length = Hooks.NAME_BYTES
	field.text_changed.connect(func(text: String):
		if text.is_empty() and not required:
			entry.erase(key)
		else:
			entry[key] = text
		_changed())
	parent.add_child(field)


# 合図を変えたら、その合図で使えない条件を外し、要る条件に初めの値を入れる。
func _set_on(entry: Dictionary, on: String) -> void:
	for key: String in Hooks.ALL_PARAM_KEYS:
		if not (Hooks.PARAM_KEYS.get(on, []) as Array).has(key):
			entry.erase(key)
	if on.is_empty():
		entry.erase("on")
		if not entry.has("name"):
			entry["name"] = _free_name()
	else:
		entry["on"] = on
		if on == "hp_below" and not entry.has("percent"):
			entry["percent"] = 50
		elif on in ["area_enter", "area_exit"] and not entry.has("area"):
			entry["area"] = "区域1"
	_changed(true)


func _free_name() -> String:
	var used := {}
	for entry: Variant in _entries():
		if entry is Dictionary and entry.has("name"):
			used[String(entry.name)] = true
	var n := 1
	while used.has("合図%d" % n):
		n += 1
	return "合図%d" % n


func _add_entry() -> void:
	if _entries().size() >= Hooks.ENTRY_LIMIT:
		return
	_entries().append({"on": "attacked", "lua": DEFAULT_LUA})
	_changed(true)


func _changed(rebuild := false) -> void:
	if rebuild:
		_rebuild()
	else:
		_check()
	edited.emit()


# 常に効く技で常にかかる状態が無いときだけ、合図が1件以上要る（#1539 段階 H5b）。
func _needs_one() -> bool:
	return skill.get("kind") == "passive" and not skill.has("statuses")


func _check() -> void:
	if _problem == null:
		return
	var entries := _entries()
	if Hooks.valid_entries(entries, not _needs_one(), HitLua.SOURCE_LIMIT):
		_problem.text = ""
		return
	_problem.text = "合図の欄に誤りがあります。名前の重なり、watch から呼ぶだけの行の名前、区域の名前を確かめてください。"


# 合図の Lua の本文（「命中時の Lua」と同じ形の窓。一覧は場所「合図」）。
func _open_lua(entry: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = &"SkillHookLuaDialog"
	dialog.title = "合図の Lua"
	dialog.ok_button_text = "保存"
	dialog.cancel_button_text = "キャンセル"
	dialog.dialog_hide_on_ok = false
	var fields := VBoxContainer.new()
	dialog.add_child(fields)
	var intro := Label.new()
	intro.text = "合図が起きたときに1回動きます。hook_unit() が誰に、hook_other() が誰から、hook_amount() がどれだけです。"
	fields.add_child(intro)
	var source := CodeEdit.new()
	source.name = &"SkillHookLuaSource"
	source.custom_minimum_size = Vector2(560, 170)
	source.size_flags_vertical = Control.SIZE_EXPAND_FILL
	source.gutters_draw_line_numbers = true
	source.text = String(entry.get("lua", ""))
	fields.add_child(source)
	Reference.add_source_button(fields, source, "hook")
	var problem := Label.new()
	problem.name = &"SkillHookLuaProblem"
	problem.custom_minimum_size = Vector2(560, 40)
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(problem)
	dialog.confirmed.connect(func():
		var text := source.text
		if text.strip_edges().is_empty():
			problem.text = "合図の Lua は空にできません。合図が要らなければ行を削除してください。"
			return
		var found := HitLua.new().compile("合図", text, "合図のLua")
		if not found.is_empty():
			problem.text = found
			return
		entry["lua"] = text
		dialog.queue_free()
		_changed())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(620, 320))
	source.grab_focus()
