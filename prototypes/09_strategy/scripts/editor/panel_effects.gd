# 「データ」の窓の「効果」パネル（TASK-012）。
# 効果（毒・やけど・足止めなど）の重なり方・上限・続く時間・間隔・数値・耐性を編集し、data/effects.json に保存する（D-01 の 2 章）。
# 変更は editor.push_custom で記録するので、元に戻す・やり直しができる。
# 画面の部品は下の「編集の関数」を呼ぶだけにしてある（試験から同じ関数を呼べるように）。
extends "res://scripts/editor/editor_panel.gd"

const EffectData := preload("res://scripts/effect_data.gd")
const SAVE_PATH := "res://data/effects.json"
const ID_RULE := "^[a-z][a-z0-9_]*$"
# 数値の項目：名前 → [画面の名前, いちばん小さい値, いちばん大きい値, 刻み]
const NUMBERS := {
	"max_stacks": ["重なりの上限", 1, 99, 1],
	"duration_sec": ["続く秒（0 = かかっている間だけ）", 0, 3600, 0.1],
	"period_sec": ["間隔（秒）", 0.1, 60, 0.1],
	"hp_per_period": ["間隔ごとの体力（1重あたり。負 = ダメージ）", -9999, 9999, 0.5],
	"speed_mul": ["速さの倍率", 0, 10, 0.05],
	"atk_mul": ["攻撃の倍率", 0, 10, 0.05],
	"cooldown_mul": ["攻撃の間隔の倍率", 0, 10, 0.05],
	"def_add": ["守りに足す", -999, 999, 0.5],
	"range_add": ["射程に足す", -99, 99, 0.1],
}
const STACKS := ["add", "max", "refresh"]
const STACK_NAMES := ["足す（add）", "強い方（max）", "時間を戻す（refresh）"]

var selected := ""
var unsaved := false
var _list: ItemList
var _form: VBoxContainer
var _status: Label


func _init() -> void:
	title = "効果"


# ---------- 編集の関数（画面と試験の両方から呼ぶ） ----------
func select(id: String) -> void:
	selected = id
	_refresh()


func current() -> Dictionary:
	return editor.data["effects"].get(selected, {})


# 1つの項目を変える。うまくいけば ""、だめなら理由
func set_field(key: String, value) -> String:
	if not editor.data["effects"].has(selected):
		return "効果を選んでください"
	var v = value
	if NUMBERS.has(key):
		var r: Array = NUMBERS[key]
		var f := float(value)
		if f < float(r[1]) or f > float(r[2]):
			return "%s は %s〜%s です" % [r[0], str(r[1]), str(r[2])]
		v = int(f) if key == "max_stacks" else f
	elif key == "stack":
		if not STACKS.has(String(value)):
			return "重なり方は add / max / refresh のどれかです"
		v = String(value)
	elif key == "name":
		if String(value).strip_edges() == "":
			return "名前が空です"
		v = String(value).strip_edges()
	elif key == "color":
		v = "#" + (value as Color).to_html(false) if value is Color else String(value)
	elif key == "resist":
		v = String(value).strip_edges()
	elif key == "fly_immune":
		v = bool(value)
	else:
		return "変えられない項目です：" + key
	var id := selected
	var before: Dictionary = (editor.data["effects"][id] as Dictionary).duplicate(true)
	var after: Dictionary = before.duplicate(true)
	after[key] = v
	_set_effect(id, after)
	editor.push_custom("効果の" + key, _set_effect.bind(id, before), _set_effect.bind(id, after.duplicate(true)))
	return ""


# 新しい効果を足す（何もしない効果から始める）
func add_effect(id: String) -> String:
	if not RegEx.create_from_string(ID_RULE).search(id):
		return "名前は小文字の英字で始め、英数字と _ だけにしてください"
	if editor.data["effects"].has(id):
		return "「%s」はもうあります" % id
	var d: Dictionary = EffectData.effects_v2({id: {"name": id}})[id]
	_set_effect(id, d)
	editor.push_custom("効果を足す", _set_effect.bind(id, null), _set_effect.bind(id, d.duplicate(true)))
	selected = id
	_refresh()
	return ""


# 効果を消す。地形（全体・この地図の上書き）・効果範囲・兵種が使っていたら消さない
func remove_effect(id: String) -> String:
	if not editor.data["effects"].has(id):
		return "「%s」はありません" % id
	var users := used_by(id)
	if not users.is_empty():
		return "使われているので消せません：" + "、".join(PackedStringArray(users))
	var before: Dictionary = (editor.data["effects"][id] as Dictionary).duplicate(true)
	_set_effect(id, null)
	editor.push_custom("効果を消す", _set_effect.bind(id, before), _set_effect.bind(id, null))
	if selected == id:
		selected = ""
	_refresh()
	return ""


# その効果を使っている所（地形・この地図の上書き・効果範囲・兵種の on_tags）の名前の一覧
func used_by(id: String) -> Array:
	var out: Array = []
	for t in editor.data["terrains"]:
		for a in editor.data["terrains"][t].get("effects", []):
			if String(a["id"]) == id:
				out.append("地形 " + String(t))
	for t in editor.map.terrain_overrides:
		for a in EffectData.normalize_applies(editor.map.terrain_overrides[t].get("effects", [])):
			if String(a["id"]) == id:
				out.append("この地図の上書き " + String(t))
	for z in editor.map.zones:
		if String(z["effect"]) == id:
			out.append("効果範囲 " + String(z["name"]))
	var unit_ids: Array = (editor.data["units"] as Dictionary).keys()
	unit_ids.sort()
	for u in unit_ids:
		var on_tags = editor.data["units"][u].get("on_tags")
		if not on_tags is Dictionary:
			continue
		for tg in on_tags:
			for a in EffectData.normalize_applies(on_tags[tg]):
				if String(a["id"]) == id:
					out.append("兵種 %s（%s の地形で）" % [String(u), String(tg)])
	return out


# 保存する形（v2）。名前の文字の順に並べる
func to_file_dict() -> Dictionary:
	var effects := {}
	var ids: Array = editor.data["effects"].keys()
	ids.sort()
	for id in ids:
		effects[id] = (editor.data["effects"][id] as Dictionary).duplicate(true)
	return {"comment": "効果の定義（D-01 の 2 章）。stack：add 足す / max 強い方 / refresh 1重のまま時間を戻す。duration_sec 0 = かけ続けられている間だけ",
		"format": "vahren-effects", "version": 2, "effects": effects}


func save_to(path: String = SAVE_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_file_dict(), "\t", false) + "\n")
	f.close()
	unsaved = false
	_refresh()
	return true


# ---------- 中の仕組み ----------
func _set_effect(id: String, d) -> void:
	if d == null:
		editor.data["effects"].erase(id)
	else:
		editor.data["effects"][id] = (d as Dictionary).duplicate(true)
	unsaved = true
	_refresh()


# ---------- 画面 ----------
func build(box: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	box.add_child(top)
	var new_id := LineEdit.new()
	new_id.placeholder_text = "新しい効果の名前（英字）"
	new_id.custom_minimum_size = Vector2(200, 0)
	top.add_child(new_id)
	top.add_child(editor._button("効果を足す", func() -> void: _show(add_effect(new_id.text))))
	top.add_child(editor._button("選んだ効果を消す", func() -> void: _show(remove_effect(selected))))
	top.add_child(editor._button("保存", func() -> void: _show("" if save_to() else "保存できませんでした")))
	_status = Label.new()
	box.add_child(_status)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(200, 0)
	_list.item_selected.connect(func(i: int) -> void: select(String(_list.get_item_metadata(i))))
	body.add_child(_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_form)
	var ids: Array = editor.data["effects"].keys()
	ids.sort()
	if selected == "" and not ids.is_empty():
		selected = String(ids[0])
	_refresh()


func _refresh() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	_list.clear()
	var ids: Array = editor.data["effects"].keys()
	ids.sort()
	for id in ids:
		var i := _list.add_item("%s（%s）" % [editor.data["effects"][id]["name"], id])
		_list.set_item_metadata(i, id)
		if id == selected:
			_list.select(i)
	for ch in _form.get_children():
		ch.queue_free()
	_status.text = "保存していない変更があります" if unsaved else ""
	var d := current()
	if d.is_empty():
		return
	var name_edit := LineEdit.new()
	name_edit.text = String(d["name"])
	name_edit.text_submitted.connect(func(s: String) -> void: _show(set_field("name", s)))
	_row("名前", name_edit)
	var color := ColorPickerButton.new()
	color.color = Color(String(d["color"]))
	color.custom_minimum_size = Vector2(80, 30)
	color.popup_closed.connect(func() -> void: _show(set_field("color", color.color)))
	_row("色", color)
	var stack := OptionButton.new()
	for k in STACKS.size():
		stack.add_item(STACK_NAMES[k], k)
	stack.selected = maxi(0, STACKS.find(String(d["stack"])))
	stack.item_selected.connect(func(i: int) -> void: _show(set_field("stack", STACKS[i])))
	_row("重なり方", stack)
	for key in NUMBERS:
		var r: Array = NUMBERS[key]
		var sp := preload("number_slider.gd").new()
		sp.min_value = float(r[1])
		sp.max_value = float(r[2])
		sp.step = float(r[3])
		sp.value = float(d[key])
		sp.value_changed.connect(_on_number.bind(key))
		_row(String(r[0]), sp)
	var resist := LineEdit.new()
	resist.text = String(d["resist"])
	resist.placeholder_text = "例：poison（空 = 耐性で弱まらない）"
	resist.text_submitted.connect(func(s: String) -> void: _show(set_field("resist", s)))
	_row("耐性の名前", resist)
	var fly := CheckBox.new()
	fly.text = "飛んでいるユニットには地形・効果範囲からかからない"
	fly.button_pressed = bool(d["fly_immune"])
	fly.toggled.connect(func(on: bool) -> void: _show(set_field("fly_immune", on)))
	_form.add_child(fly)
	var users := used_by(selected)
	_form.add_child(editor.make_note("使っている所：" + ("なし" if users.is_empty() else "、".join(PackedStringArray(users)))))


func _on_number(v: float, key: String) -> void:
	_show(set_field(key, v))


func _row(label: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l: Label = editor.make_label(label)
	l.custom_minimum_size = Vector2(300, 0)
	row.add_child(l)
	row.add_child(control)
	_form.add_child(row)


func _show(message: String) -> void:
	if message != "" and _status != null and is_instance_valid(_status):
		_status.text = message
