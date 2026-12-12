# スキルエディターの技の欄の下に置く「合図」の部品（#1608 段階 H5、docs/codex/tasks/BATTLE-HOOKS.md §7）。
#   「倒れた」「攻撃を受けた」など戦闘の出来事が起きたときに動く Lua を、技の hooks 欄（1行＝1件、最大16件）として編集する。
#   読み書きするのは技の辞書の hooks だけ（形は §2.1。on は英字の ID で保存する）。
#   on を選ばない行は「watch から呼ぶだけ」：名前が必須で、Lua の watch("…", "名前") から呼ばれる。
#   Lua の本文の編集画面は持たず、lua_requested で技の編集画面へ頼む。
extends VBoxContainer

const Hooks := preload("res://scripts/battle_hooks.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")

signal changed
signal lua_requested(entry: Dictionary)

const NEW_LUA := "-- ここに合図のLuaを書く"
const WATCH_ONLY := "（watch から呼ぶだけ）"
const PEERS := ["敵", "味方", "敵も味方も", "同じ人物の別のユニット", "人材を指定"]
const PEER_SIDES := ["enemy", "ally", "both"]

var skill: Dictionary = {}
var _rows := VBoxContainer.new()
var _add := Button.new()
var _notice := Label.new()
var _title := Label.new()


# 編集する技を渡して組み立てる。skill は編集中の技の辞書そのもの（hooks をここで直す）。
func setup(target: Dictionary) -> void:
	skill = target
	name = &"SkillHooks"
	add_theme_constant_override("separation", 4)
	var rule := HSeparator.new()
	add_child(rule)
	_title.text = "合図（出来事が起きたら動くLua）"
	add_child(_title)
	_rows.name = &"SkillHookRows"
	_rows.add_theme_constant_override("separation", 8)
	add_child(_rows)
	_add.name = &"HookAdd"
	_add.text = "＋ 合図を足す"
	_add.pressed.connect(_add_entry)
	add_child(_add)
	_notice.name = &"SkillHookProblem"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.x = 380
	add_child(_notice)
	_rebuild()


# 読むだけ。hooks が無い技には作らない（開いただけで作品を変えない）。
func _entries() -> Array:
	var value: Variant = skill.get("hooks")
	return value if value is Array else []


func _add_entry() -> void:
	if not skill.get("hooks") is Array:
		skill["hooks"] = []
	var entries: Array = skill.hooks
	if entries.size() >= Hooks.ENTRY_LIMIT:
		return
	entries.append({"on": "fallen", "lua": NEW_LUA})
	changed.emit()
	_rebuild()


func _delete_entry(entry: Dictionary) -> void:
	var entries := _entries()
	entries.erase(entry)
	if entries.is_empty() and skill.get("kind") != "passive":
		skill.erase("hooks")
	changed.emit()
	_rebuild.call_deferred()


func _rebuild() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var entries := _entries()
	for index in entries.size():
		_build_row(index, entries[index])
	_add.disabled = entries.size() >= Hooks.ENTRY_LIMIT
	_refresh_notice()


func _build_row(index: int, entry: Dictionary) -> void:
	var row := VBoxContainer.new()
	row.name = "HookRow%d" % index
	_rows.add_child(row)
	var first := HBoxContainer.new()
	row.add_child(first)
	var on_pick := OptionButton.new()
	on_pick.name = "HookOn%d" % index
	on_pick.add_item(WATCH_ONLY)
	on_pick.set_item_metadata(0, "")
	var selected := 0
	var current := Hooks.resolve(entry.get("on"))
	for id: String in Hooks.NAMES:
		on_pick.add_item(Hooks.NAMES[id])
		on_pick.set_item_metadata(on_pick.item_count - 1, id)
		if id == current:
			selected = on_pick.item_count - 1
	on_pick.select(selected)
	on_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first.add_child(on_pick)
	var lua := Button.new()
	lua.name = "HookLua%d" % index
	lua.text = "Lua"
	lua.tooltip_text = "この合図が起きたときに動くLuaを書きます。"
	lua.pressed.connect(func(): lua_requested.emit(entry))
	first.add_child(lua)
	var remove := Button.new()
	remove.name = "HookDelete%d" % index
	remove.text = "削除"
	remove.pressed.connect(_delete_entry.bind(entry))
	first.add_child(remove)
	var second := HBoxContainer.new()
	row.add_child(second)
	var hook_name := LineEdit.new()
	hook_name.name = "HookName%d" % index
	hook_name.placeholder_text = "名前（watch から呼ぶ名前）"
	hook_name.text = String(entry.get("name", ""))
	hook_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hook_name.text_changed.connect(_name_changed.bind(entry))
	second.add_child(hook_name)
	_spin(second, "回数", "HookTimes%d" % index, "times", entry, 9999.0, "1戦闘で動く回数。0は何度でも。")
	_spin(second, "秒数", "HookSeconds%d" % index, "seconds", entry, 3600.0, "戦闘の始まりから何秒の間だけ効くか。0はずっと。")
	var conditions := HBoxContainer.new()
	conditions.name = "HookConditions%d" % index
	row.add_child(conditions)
	_fill_conditions(conditions, index, entry)
	on_pick.item_selected.connect(_on_selected.bind(on_pick, conditions, index, entry))


func _spin(parent: Container, caption: String, node_name: String, key: String, entry: Dictionary, high: float, tip: String) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var spin := SpinBox.new()
	spin.name = node_name
	spin.min_value = 0
	spin.max_value = high
	spin.step = 1
	spin.value = float(entry.get(key, 0))
	spin.tooltip_text = tip
	spin.value_changed.connect(_number_changed.bind(entry, key))
	parent.add_child(spin)


func _number_changed(value: float, entry: Dictionary, key: String) -> void:
	if value <= 0.0:
		entry.erase(key)
	elif key == "times":
		entry[key] = int(value)
	else:
		entry[key] = value
	changed.emit()
	_refresh_notice()


func _name_changed(text: String, entry: Dictionary) -> void:
	if text.is_empty():
		entry.erase("name")
	else:
		entry["name"] = text
	changed.emit()
	_refresh_notice()


# 合図を選び直したら、その合図で使えない条件の欄は捨て、使える欄の既定値を入れる。
func _on_selected(item: int, picker: OptionButton, conditions: HBoxContainer, index: int, entry: Dictionary) -> void:
	var id: String = picker.get_item_metadata(item)
	for key: String in Hooks.ALL_PARAM_KEYS:
		entry.erase(key)
	if id.is_empty():
		entry.erase("on")
		if not entry.has("name"):
			entry["name"] = _free_name()
	else:
		entry["on"] = id
		match id:
			"hp_below":
				entry["percent"] = 30
			"touch":
				entry["distance"] = Hooks.TOUCH_DISTANCE_DEFAULT
				entry["side"] = "enemy"
	changed.emit()
	_rebuild.call_deferred()


func _free_name() -> String:
	var used := {}
	for entry: Dictionary in _entries():
		used[String(entry.get("name", ""))] = true
	var number := 1
	while used.has("合図%d" % number):
		number += 1
	return "合図%d" % number


# 合図に合わせて条件の欄を出し分ける：％・状態・区域・距離と相手・イベント名。
func _fill_conditions(box: HBoxContainer, index: int, entry: Dictionary) -> void:
	var on := Hooks.resolve(entry.get("on"))
	match on:
		"hp_below":
			_condition_label(box, "体力が")
			var percent := SpinBox.new()
			percent.name = "HookPercent%d" % index
			percent.min_value = 1
			percent.max_value = 99
			percent.step = 1
			percent.suffix = "％を切ったら"
			percent.value = float(entry.get("percent", 30))
			percent.value_changed.connect(_param_number.bind(entry, "percent"))
			box.add_child(percent)
		"status_added", "status_removed":
			_param_text(box, "状態", "HookStatus%d" % index, "status", entry, "状態のID（空＝どれでも）")
		"area_enter", "area_exit":
			_param_text(box, "区域", "HookArea%d" % index, "area", entry, "区域の名前")
		"event_done":
			_param_text(box, "イベント", "HookEvent%d" % index, "event", entry, "イベントの名前（空＝どれでも）")
		"touch":
			_condition_label(box, "隙間")
			var distance := SpinBox.new()
			distance.name = "HookDistance%d" % index
			distance.min_value = 0
			distance.max_value = Hooks.TOUCH_DISTANCE_MAX
			distance.step = 0.1
			distance.suffix = "マス以下"
			distance.value = float(entry.get("distance", Hooks.TOUCH_DISTANCE_DEFAULT))
			distance.value_changed.connect(_param_number.bind(entry, "distance"))
			box.add_child(distance)
			if entry.has("to"):
				_condition_label(box, "相手：ユニット%d（データで設定）" % int(entry.to))
				return
			_condition_label(box, "相手")
			var peer := OptionButton.new()
			peer.name = "HookPeer%d" % index
			for text: String in PEERS:
				peer.add_item(text)
			peer.select(_peer_index(entry))
			box.add_child(peer)
			var origin := LineEdit.new()
			origin.name = "HookOrigin%d" % index
			origin.placeholder_text = "人材ID"
			origin.text = String(entry.get("origin", ""))
			origin.visible = peer.selected == 4
			origin.custom_minimum_size.x = 100
			origin.text_changed.connect(_origin_changed.bind(entry))
			box.add_child(origin)
			peer.item_selected.connect(_peer_selected.bind(entry, origin))
	box.visible = box.get_child_count() > 0


func _condition_label(box: HBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	box.add_child(label)


func _param_text(box: HBoxContainer, caption: String, node_name: String, key: String, entry: Dictionary, hint: String) -> void:
	_condition_label(box, caption)
	var field := LineEdit.new()
	field.name = node_name
	field.placeholder_text = hint
	field.text = String(entry.get(key, ""))
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_changed.connect(_param_text_changed.bind(entry, key))
	box.add_child(field)


func _param_text_changed(text: String, entry: Dictionary, key: String) -> void:
	if text.is_empty():
		entry.erase(key)
	else:
		entry[key] = text
	changed.emit()
	_refresh_notice()


func _param_number(value: float, entry: Dictionary, key: String) -> void:
	entry[key] = int(value) if key == "percent" else value
	changed.emit()
	_refresh_notice()


func _peer_index(entry: Dictionary) -> int:
	if entry.get("same_origin", false):
		return 3
	if entry.has("origin"):
		return 4
	return maxi(0, PEER_SIDES.find(String(entry.get("side", "enemy"))))


func _peer_selected(item: int, entry: Dictionary, origin: LineEdit) -> void:
	for key: String in ["side", "origin", "same_origin"]:
		entry.erase(key)
	if item < 3:
		entry["side"] = PEER_SIDES[item]
	elif item == 3:
		entry["same_origin"] = true
	elif not origin.text.is_empty():
		entry["origin"] = origin.text
	origin.visible = item == 4
	changed.emit()
	_refresh_notice()


func _origin_changed(text: String, entry: Dictionary) -> void:
	if text.is_empty():
		entry.erase("origin")
	else:
		entry["origin"] = text
	changed.emit()
	_refresh_notice()


# 保存できない形のときだけ、理由を1行で知らせる（保存の検査 Hooks.valid_entries と同じ決まり）。
func _refresh_notice() -> void:
	_notice.text = problem()


func problem() -> String:
	var entries := _entries()
	if entries.is_empty():
		return "常に効く技には、合図を1件以上入れてください。" if skill.get("kind") == "passive" else ""
	var names := {}
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var label := "合図%d行目" % (index + 1)
		if not entry.has("on") and not entry.has("name"):
			return "%s：合図を選ぶか、名前を付けてください。" % label
		if entry.has("name"):
			if names.has(entry.name):
				return "%s：名前「%s」が重なっています。" % [label, entry.name]
			names[entry.name] = true
		if Hooks.entry_params(entry) == null:
			return "%s：条件の欄が足りないか、範囲外です（％・区域・人材IDなど）。" % label
		if String(entry.get("lua", "")).strip_edges().is_empty():
			return "%s：Luaを書いてください。" % label
	if not Hooks.valid_entries(entries, true, HitLua.SOURCE_LIMIT):
		return "合図の欄に保存できない値があります。"
	return ""
