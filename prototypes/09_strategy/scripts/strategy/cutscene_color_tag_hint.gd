# テキスト編集で Ctrl＋Space を押したとき、色の印（<#…>）の中ならプリセット色の候補を出す。
# 候補は色の名前の表（cutscene_color_names.gd）。選ぶと印の名前の所を置き換える。
extends RefCounted

const ColorNames := preload("cutscene_color_names.gd")
const MENU_NAME := &"StoryColorTagHints"


# 本文 text の caret の位置が色の印の名前を書く所なら {from, to, close} を返す。違えば空。
# from〜to が置き換える範囲、close は後ろに「>」を足す必要があるか。
static func tag_range(text: String, caret: int) -> Dictionary:
	var open := text.rfind("<#", caret - 2) if caret >= 2 else -1
	if open < 0:
		return {}
	# 「<<」は「<」そのものなので、直前の「<」が奇数個のときだけ本当の印。
	var marks := 0
	var at := open
	while at >= 0 and text[at] == "<":
		marks += 1
		at -= 1
	if marks % 2 == 0:
		return {}
	var typed := text.substr(open + 2, caret - open - 2)
	if typed.contains(">") or typed.contains("<") or typed.contains("\n") or typed.count(",") > 1:
		return {}
	var from := open + 2 + (typed.rfind(",") + 1 if typed.contains(",") else 0)
	var line_end := text.find("\n", caret)
	var rest := text.substr(caret, (line_end if line_end >= 0 else text.length()) - caret)
	var close := rest.find(">")
	if close >= 0 and not rest.left(close).contains("<"):
		var comma := rest.left(close).find(",")
		return {"from": from, "to": caret + (comma if comma >= 0 else close), "close": false}
	return {"from": from, "to": caret, "close": true}


# 名前を選んだ後の本文と、置いた後のカーソル位置。
static func apply(text: String, range_at: Dictionary, name: String) -> Dictionary:
	var insert := name + (">" if range_at.close else "")
	return {"text": text.left(range_at.from) + insert + text.substr(range_at.to), "caret": int(range_at.from) + insert.length()}


# テキスト入力の欄のキー。Ctrl＋Space を色の印の中で押したら候補を出して true を返す。
static func handle_key(box: TextEdit, event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_SPACE \
			or not event.ctrl_pressed or event.alt_pressed or event.shift_pressed or not box.editable:
		return false
	var line := box.get_caret_line()
	var offset := box.get_caret_column()
	for i in line:
		offset += box.get_line(i).length() + 1
	var range_at := tag_range(box.text, offset)
	if range_at.is_empty():
		return false
	show_menu(box, range_at)
	return true


static func show_menu(box: TextEdit, range_at: Dictionary) -> PopupMenu:
	var old := box.get_node_or_null(NodePath(MENU_NAME))
	if old != null:
		old.free()
	var menu := PopupMenu.new()
	menu.name = MENU_NAME
	box.add_child(menu)
	var names := ColorNames.table().keys()
	names.sort()
	for name: String in names:
		var swatch := GradientTexture2D.new()
		swatch.width = 16
		swatch.height = 16
		swatch.gradient = Gradient.new()
		swatch.gradient.colors = PackedColorArray([ColorNames.table()[name], ColorNames.table()[name]])
		menu.add_icon_item(swatch, name)
	if names.is_empty():
		menu.add_item("プリセット色なし")
		menu.set_item_disabled(0, true)
	menu.index_pressed.connect(func(index: int): choose(box, range_at, names[index]))
	menu.popup_hide.connect(menu.queue_free)
	menu.position = Vector2i(box.get_screen_position() + box.get_caret_draw_pos())
	menu.popup()
	return menu


# 候補を選んだ：印の名前を置き換え、欄の変更として編集画面へ伝える。
static func choose(box: TextEdit, range_at: Dictionary, name: String) -> void:
	var start := _line_column(box.text, int(range_at.from))
	var finish := _line_column(box.text, int(range_at.to))
	box.begin_complex_operation()
	box.deselect(0)
	box.set_caret_line(start.y)
	box.set_caret_column(start.x)
	if finish != start:
		box.select(start.y, start.x, finish.y, finish.x, 0)
	box.insert_text_at_caret(name + (">" if range_at.close else ""), 0)
	box.end_complex_operation()
	box.grab_focus()


static func _line_column(text: String, offset: int) -> Vector2i:
	var before := text.left(offset)
	var line := before.count("\n")
	return Vector2i(offset - (before.rfind("\n") + 1), line)
