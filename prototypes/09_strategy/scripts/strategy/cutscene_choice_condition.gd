# #1610：選んだ答えを条件に入れる。どの画面からも呼べる部品。
# 選択画面の帯を集め、choice_result("結果の名前") == "値" の式を作る。
extends RefCounted

const ChoicePlay := preload("cutscene_choice_play.gd")
const COPIED_MESSAGE := "条件をコピーしました。イベントの「Lua条件」に貼り付けてください"


# document はイベント（nodes を持つ辞書）。作品全体（events）や場面1つ（tracks）も受ける。
# 戻り値：[{result, title, scene, items:[{text, value}]}]。帯ごとに1行。
static func choices(document: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if document.get("tracks") is Array:
		_collect(out, document, String(document.get("scene_name", "")))
		return out
	var events: Array = document.events if document.get("events") is Array else [document]
	for event: Variant in events:
		if not event is Dictionary or not event.get("nodes") is Array:
			continue
		for node: Variant in event.nodes:
			if node is Dictionary and node.get("kind") == "shot" and node.get("shot") is Dictionary:
				_collect(out, node.shot, String(node.get("title", node.get("id", ""))))
	return out


static func _collect(out: Array[Dictionary], shot: Dictionary, scene: String) -> void:
	var tracks: Variant = shot.get("tracks")
	if not tracks is Array:
		return
	for track: Variant in tracks:
		if not track is Dictionary:
			continue
		if track.get("kind") == "choice":
			var items: Array[Dictionary] = []
			for item: Variant in track.get("items", []):
				if item is Dictionary:
					items.append({"text": String(item.get("label", "")), "value": String(item.get("value", ""))})
			out.append({"result": ChoicePlay.result_name(track),
				"title": String(track.get("properties", {}).get("title", "")),
				"scene": scene, "items": items})
		elif track.get("shot") is Dictionary and not track.has("shot_ref"):
			_collect(out, track.shot, "%s／帯「%s」" % [scene, track.get("title", track.get("id", ""))])


static func comparison(result: String, value: String) -> String:
	return "choice_result(%s) == %s" % [_quote(result), _quote(value)]


static func _quote(text: String) -> String:
	return "\"%s\"" % text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r")


# 欄が空なら return を付けて入れる。文字があれば、選択範囲かカーソルの位置に式だけを入れる。
static func insert_into(edit: TextEdit, result: String, value: String) -> void:
	var code := comparison(result, value)
	if edit.text.strip_edges().is_empty():
		edit.select_all()
		code = "return " + code
	edit.insert_text_at_caret(code)


# 値の欄の隣に「この答えの条件をコピー」を置く。report にはコピー後の案内文が渡る。
static func add_copy_button(value_field: LineEdit, name_field: LineEdit, report: Callable) -> Button:
	var row := HBoxContainer.new()
	value_field.add_sibling(row)
	value_field.reparent(row)
	value_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button := Button.new()
	button.name = &"ChoiceConditionCopy"
	button.text = "この答えの条件をコピー"
	button.pressed.connect(_copy.bind(name_field, value_field, report))
	row.add_child(button)
	value_field.text_changed.connect(_refresh.bind(button, name_field, value_field))
	name_field.text_changed.connect(_refresh.bind(button, name_field, value_field))
	_refresh("", button, name_field, value_field)
	return button


static func _refresh(_changed_text: String, button: Button, name_field: LineEdit, value_field: LineEdit) -> void:
	var reason := ""
	if name_field.text.is_empty():
		reason = "「結果の名前」を入れてください。"
	elif value_field.text.is_empty():
		reason = "この答えの「値」を入れてください。"
	button.disabled = not reason.is_empty()
	button.tooltip_text = "この答えを選んだときに真になるLuaの条件をコピーします。" if reason.is_empty() else reason


static func _copy(name_field: LineEdit, value_field: LineEdit, report: Callable) -> void:
	DisplayServer.clipboard_set("return " + comparison(name_field.text, value_field.text))
	report.call(COPIED_MESSAGE)
