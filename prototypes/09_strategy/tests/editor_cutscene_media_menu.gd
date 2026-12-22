# 上のメニュー「編集＞メディア操作」の11項目が押せて、テンキーと同じ動き・画面にフィット・正面に向ける・本文の入力になるかを確かめる。
extends "res://tests/editor_issue_1641_main_menu.gd"


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


func _prop(board: Control, prop: String) -> float:
	var track: Dictionary = board.shot.tracks[0]
	return float(track.get("properties", {}).get(prop, board._base_value(track, prop, 0.0)))


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var media := _sub(edit, "メディア操作")
	var count := 0
	media.about_to_popup.emit()
	for i in media.item_count:
		if not media.is_item_separator(i):
			count += 1
			_check(media.is_item_disabled(i), "物が無いと押せない " + media.get_item_text(i))
	_check(count == 11, "11項目")
	board.add_short_text()
	await _settle()
	var id: String = board.shot.tracks[0].id
	board._select_preview_objects(PackedStringArray([id]), id)
	await _settle()
	media.about_to_popup.emit()
	for i in media.item_count:
		if not media.is_item_separator(i):
			_check(not media.is_item_disabled(i), "押せる " + media.get_item_text(i))
	_choose(media, "メディアを右に移動")
	var x := _prop(board, "x")
	_choose(media, "メディアを右に移動")
	_check(_prop(board, "x") > x, "右に移動")
	_choose(media, "メディアを左に移動")
	_check(is_equal_approx(_prop(board, "x"), x), "左に戻す %s %s" % [x, _prop(board, "x")])
	_choose(media, "メディアを上に移動")
	var y := _prop(board, "y")
	_choose(media, "メディアを下に移動")
	_check(_prop(board, "y") > y, "下に移動")
	_choose(media, "メディアを右回転")
	_check(_prop(board, "rotation") > 0.0, "右回転")
	_choose(media, "メディアを縮小")
	var scale := _prop(board, "scale")
	_choose(media, "メディアを拡大")
	_check(_prop(board, "scale") > scale, "拡大 %s %s" % [scale, _prop(board, "scale")])
	await _settle()
	_choose(media, "メディアを正面に向ける")
	await _settle()
	_check(is_zero_approx(_prop(board, "rotation")), "正面に向ける %s" % _prop(board, "rotation"))
	_check(board.undo_edit() and _prop(board, "rotation") > 0.0, "正面に向けるを取り消せる")
	_check(board.redo_edit(), "やり直し")
	await _settle()
	_choose(media, "メディアを画面にフィット")
	await _settle()
	var item: Dictionary = board._object_guide._item(id)
	var stage: Rect2 = board._object_guide._stage
	var quad: PackedVector2Array = item.quad
	var ratio := maxf(quad[0].distance_to(quad[1]) / stage.size.x, quad[0].distance_to(quad[3]) / stage.size.y)
	_check(absf(ratio - 1.0) < 0.02, "画面の枠に収まる %s" % ratio)
	_choose(media, "テキストを編集")
	await _settle()
	var focus := root.gui_get_focus_owner()
	_check(focus != null and focus.name == &"TextBody", "本文に入力が移る %s" % focus)
	board.shot.tracks[0].locked = true
	media.about_to_popup.emit()
	_check(media.is_item_disabled(_index(media, "メディアを右に移動")), "鍵の物は動かせない")
	print("メディア操作メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
