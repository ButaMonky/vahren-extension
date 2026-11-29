# 「データ」の窓の「地形の種類」パネル（TASK-008）。
# 地形の名前・色・入れるか・進む重さ・印（タグ）・上にいるとかかる効果を編集する（D-01 の 3 章）。
# 「全体」は data/terrains.json（全部の地図で使う定義）、「この地図だけ」は地図の terrain_overrides を編集する。
# 変更は editor.push_custom で記録するので、元に戻す・やり直しができる。
# 画面の部品は下の「編集の関数」を呼ぶだけにしてある（試験から同じ関数を呼べるように）。
extends "res://scripts/editor/editor_panel.gd"

const EffectData := preload("res://scripts/effect_data.gd")
const MODE_ALL := 0                 # 全体（data/terrains.json）
const MODE_MAP := 1                 # この地図だけ（terrain_overrides）
const SAVE_PATH := "res://data/terrains.json"
const ID_RULE := "^[a-z][a-z0-9_]*$"

var mode := MODE_ALL
var selected := ""                  # 選んでいる地形ID
var unsaved := false                # data/terrains.json に保存していない変更があるか
var _box: VBoxContainer
var _list: ItemList
var _form: VBoxContainer
var _status: Label


func _init() -> void:
	title = "地形の種類"


# ---------- 編集の関数（画面と試験の両方から呼ぶ） ----------
# 地形を選ぶ
func select(id: String) -> void:
	selected = id
	_refresh()


# 「全体」か「この地図だけ」かを切り替える
func set_mode(m: int) -> void:
	mode = m
	_refresh()


# 今の地形の定義（この地図だけのときは上書きを当てたもの）
func current() -> Dictionary:
	if mode == MODE_MAP:
		return editor.map.terrain_defs.get(selected, {})
	return editor.common_terrain_defs.get(selected, {})


# 名前を変える（全体だけ）。うまくいけば ""、だめなら理由
func set_name(s: String) -> String:
	if mode != MODE_ALL:
		return "名前は「全体」でだけ変えられます"
	if s.strip_edges() == "":
		return "名前が空です"
	return _change_all("名前", func(d: Dictionary) -> void: d["name"] = s.strip_edges())


# 色を変える（全体だけ）
func set_color(c: Color) -> String:
	if mode != MODE_ALL:
		return "色は「全体」でだけ変えられます"
	return _change_all("色", func(d: Dictionary) -> void: d["color"] = "#" + c.to_html(false))


# 入れるか・進む重さ（1〜99）を変える
func set_cost(enter: bool, cost: int) -> String:
	if cost < 1 or cost > 99:
		return "進む重さは 1〜99 です"
	var v = cost if enter else null
	if mode == MODE_MAP:
		return _change_override("進む重さ", "cost", v)
	return _change_all("進む重さ", func(d: Dictionary) -> void: d["cost"] = v)


# 印（タグ）を変える。空白は取り除き、同じ印は1つにする
func set_tags(tags: Array) -> String:
	var out: Array = []
	for t in tags:
		var s := String(t).strip_edges()
		if s != "" and not out.has(s):
			out.append(s)
	if mode == MODE_MAP:
		return _change_override("印", "tags", out)
	return _change_all("印", func(d: Dictionary) -> void: d["tags"] = out)


# 上にいるとかかる効果を変える。list は {"id", "stacks"} の配列（効果は effects.json にあるものだけ。重なりは 1〜99）
func set_effects(list: Array) -> String:
	var out := EffectData.normalize_applies(list)
	for a in out:
		if not editor.data["effects"].has(a["id"]):
			return "効果「%s」はありません" % a["id"]
		if int(a["stacks"]) < 1 or int(a["stacks"]) > 99:
			return "重なりは 1〜99 です"
	if mode == MODE_MAP:
		return _change_override("効果", "effects", out)
	return _change_all("効果", func(d: Dictionary) -> void: d["effects"] = out)


# この地図の上書きを消す（この地図だけのとき）
func clear_override() -> String:
	if not editor.map.terrain_overrides.has(selected):
		return "この地形には上書きがありません"
	var before = editor.map.terrain_overrides[selected].duplicate(true)
	var id := selected
	_set_override(id, null)
	editor.push_custom("地形の上書きを消す", _set_override.bind(id, before), _set_override.bind(id, null))
	return ""


# 新しい地形を足す（草地の写しから始める）。IDは小文字の英字で始まり、英数字と _ だけ
func add_terrain(id: String) -> String:
	if not RegEx.create_from_string(ID_RULE).search(id):
		return "地形IDは小文字の英字で始め、英数字と _ だけにしてください"
	if editor.data["terrains"].has(id):
		return "地形ID「%s」は既に使われています" % id
	var d: Dictionary = {"name": id, "color": "#808080", "cost": 10, "tags": [], "effects": []}
	EffectData.finish_terrain(d)
	_set_terrain(id, d)
	editor.push_custom("地形を足す", _set_terrain.bind(id, null), _set_terrain.bind(id, d.duplicate(true)))
	selected = id
	_refresh()
	return ""


# 保存する形（v2）。passable / move_cost（読み込み用に足したもの）は書かない
func to_file_dict() -> Dictionary:
	var terrains := {}
	for id in editor.common_terrain_defs:
		var d: Dictionary = editor.common_terrain_defs[id]
		var o := {}
		for k in d:
			if k != "passable" and k != "move_cost":
				o[k] = d[k]
		terrains[id] = o
	return {"comment": "地形の定義（D-01 の 3 章）。cost = 普通の歩きで1マス進む重さ（10 が普通、null = 入れない）、tags = 分類の印、effects = 上にいるとかかる効果",
		"format": "vahren-terrains", "version": 2, "terrains": terrains}


# ファイルに保存する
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
# 全体の定義を fn で変え、元に戻せるように記録する
func _change_all(label: String, fn: Callable) -> String:
	if not editor.common_terrain_defs.has(selected):
		return "地形を選んでください"
	var id := selected
	var before: Dictionary = (editor.common_terrain_defs[id] as Dictionary).duplicate(true)
	var after: Dictionary = before.duplicate(true)
	fn.call(after)
	EffectData.finish_terrain(after)
	_set_terrain(id, after)
	editor.push_custom("地形の" + label, _set_terrain.bind(id, before), _set_terrain.bind(id, after.duplicate(true)))
	return ""


# この地図の上書きの1項目を変え、元に戻せるように記録する
func _change_override(label: String, key: String, value) -> String:
	if not editor.data["terrains"].has(selected):
		return "地形を選んでください"
	var id := selected
	var before = editor.map.terrain_overrides[id].duplicate(true) if editor.map.terrain_overrides.has(id) else null
	var after: Dictionary = before.duplicate(true) if before != null else {}
	after[key] = value
	_set_override(id, after)
	editor.push_custom("地形の上書き（%s）" % label, _set_override.bind(id, before), _set_override.bind(id, after.duplicate(true)))
	return ""


# 全体の定義を入れる（null なら消す）。地図の定義も作り直す
func _set_terrain(id: String, d) -> void:
	if d == null:
		editor.common_terrain_defs.erase(id)
	else:
		editor.common_terrain_defs[id] = (d as Dictionary).duplicate(true)
	unsaved = true
	editor.refresh_world_terrains()
	_refresh()


# この地図の上書きを入れる（null なら消す）
func _set_override(id: String, o) -> void:
	if o == null:
		editor.map.terrain_overrides.erase(id)
	else:
		editor.map.terrain_overrides[id] = (o as Dictionary).duplicate(true)
	editor.map.refresh_terrain_overrides()
	editor._sync_world_assets()
	_refresh()


# ---------- 画面 ----------
func build(box: VBoxContainer) -> void:
	_box = box
	var top := HBoxContainer.new()
	box.add_child(top)
	var modes := OptionButton.new()
	modes.add_item("全体（data/terrains.json）", MODE_ALL)
	modes.add_item("この地図だけ（上書き）", MODE_MAP)
	modes.selected = mode
	modes.item_selected.connect(func(i: int) -> void: set_mode(i))
	top.add_child(modes)
	var new_id := LineEdit.new()
	new_id.placeholder_text = "新しい地形ID（英数字）"
	new_id.custom_minimum_size = Vector2(200, 0)
	top.add_child(new_id)
	top.add_child(editor._button("地形を足す", func() -> void: _show(add_terrain(new_id.text))))
	top.add_child(editor._button("保存", func() -> void: _show("" if save_to() else "保存できませんでした")))
	_status = Label.new()
	box.add_child(_status)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(220, 0)
	_list.item_selected.connect(func(i: int) -> void: select(String(_list.get_item_metadata(i))))
	body.add_child(_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_form)
	if selected == "" and not editor.terrain_ids().is_empty():
		selected = editor.terrain_ids()[0]
	_refresh()


# 一覧と編集欄を今のデータで作り直す（画面を作っていなければ何もしない）
func _refresh() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	_list.clear()
	for id in (editor.common_terrain_defs.keys() if mode==MODE_ALL else editor.terrain_ids()):
		var mark := "　＊" if editor.map.terrain_overrides.has(id) else ""
		var i := _list.add_item("%s%s" % [editor.data["terrains"][id].get("name", id), mark])
		_list.set_item_metadata(i, id)
		if id == selected:
			_list.select(i)
	for ch in _form.get_children():
		ch.queue_free()
	_status.text = ("保存していない変更があります" if unsaved else "") + ("　（＊ = この地図で上書きしている地形）")
	var d := current()
	if d.is_empty():
		return
	if mode == MODE_ALL:
		var name_edit := LineEdit.new()
		name_edit.text = String(d.get("name", ""))
		name_edit.text_submitted.connect(func(s: String) -> void: _show(set_name(s)))
		_row("表示名", name_edit)
		var color := ColorPickerButton.new()
		color.color = Color(String(d.get("color", "#808080")))
		color.custom_minimum_size = Vector2(80, 30)
		color.popup_closed.connect(func() -> void: _show(set_color(color.color)))
		_row("色", color)
	else:
		_form.add_child(editor.make_note("この地図だけの上書きです。名前と色は「全体」で変えます。"))
		_form.add_child(editor._button("この地形の上書きを消す", func() -> void: _show(clear_override())))
	var enter := CheckBox.new()
	enter.text = "普通の歩きで入れる"
	enter.button_pressed = d.get("cost") != null
	var cost: SpinBox = editor._spin(1, 99, int(d.get("move_cost", 10)))
	enter.toggled.connect(func(on: bool) -> void: _show(set_cost(on, int(cost.value))))
	cost.value_changed.connect(func(v: float) -> void: _show(set_cost(enter.button_pressed, int(v))))
	_row("入れるか", enter)
	_row("進む重さ（10 が普通）", cost)
	var tags := LineEdit.new()
	tags.text = "、".join(PackedStringArray(d.get("tags", [])))
	tags.placeholder_text = "例：水、沼（「、」か「,」で区切る）"
	tags.text_submitted.connect(func(s: String) -> void: _show(set_tags(Array(s.replace(",", "、").split("、")))))
	_row("印（タグ）", tags)
	_form.add_child(editor.make_label("上にいるとかかる効果"))
	var effects: Array = (d.get("effects", []) as Array).duplicate(true)
	var ids: Array = editor.data["effects"].keys()
	ids.sort()
	for k in effects.size():
		var row := HBoxContainer.new()
		var pick := OptionButton.new()
		for e in ids:
			pick.add_item("%s（%s）" % [editor.data["effects"][e]["name"], e])
			pick.set_item_metadata(pick.item_count - 1, e)
			if e == effects[k]["id"]:
				pick.select(pick.item_count - 1)
		pick.item_selected.connect(_on_effect_pick.bind(effects, k, pick))
		row.add_child(pick)
		var st: SpinBox = editor._spin(1, 99, int(effects[k]["stacks"]))
		st.value_changed.connect(_on_effect_stacks.bind(effects, k))
		row.add_child(editor.make_label("重なり"))
		row.add_child(st)
		row.add_child(editor._button("消す", _on_effect_remove.bind(effects, k)))
		_form.add_child(row)
	if not ids.is_empty():
		_form.add_child(editor._button("効果を足す", _on_effect_add.bind(effects, String(ids[0]))))


func _on_effect_pick(i: int, effects: Array, k: int, pick: OptionButton) -> void:
	effects[k]["id"] = String(pick.get_item_metadata(i))
	_show(set_effects(effects))


func _on_effect_stacks(v: float, effects: Array, k: int) -> void:
	effects[k]["stacks"] = int(v)
	_show(set_effects(effects))


func _on_effect_add(effects: Array, first: String) -> void:
	effects.append({"id": first, "stacks": 1})
	_show(set_effects(effects))


func _on_effect_remove(effects: Array, k: int) -> void:
	effects.remove_at(k)
	_show(set_effects(effects))


func _row(label: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l: Label = editor.make_label(label)
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	row.add_child(control)
	_form.add_child(row)


# 結果を表示する（"" なら何もしない）
func _show(message: String) -> void:
	if message != "" and _status != null and is_instance_valid(_status):
		_status.text = message
