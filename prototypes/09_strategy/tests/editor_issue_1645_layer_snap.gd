extends "res://tests/editor_cutscene_band_marker_snap.gd"

const OBJECT := "オブジェクトのスナップ(レイヤー)"
const CURSOR := "カーソル移動のスナップ(レイヤー)"


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


func _toggle(board: Control, blank: bool) -> void:
	if blank:
		board._open_add_menu(4, 1.0)
	else:
		preload("res://scripts/strategy/cutscene_ruler_menu.gd").open(board._timeline, 200)
	await _settle()
	var menu := board.find_child("StoryAddObjectMenu" if blank else "StoryRulerMenu", true, false) as PopupMenu
	var options := menu.get_node(menu.get_item_submenu(_index(menu, "オプション"))) as PopupMenu
	for label in [OBJECT, CURSOR]:
		var i := _index(options, label)
		check(i >= 0 and not options.is_item_disabled(i) and options.is_item_checked(i) == (blank == (label == OBJECT)), label)
		options.index_pressed.emit(i)
	menu.hide()
	await _settle()


func run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":12.0, "layer_order":"free","tracks":[
			{"id":"a","layer":1,"kind":"text","name":"語り","start":1.0,"end":3.0,"properties":{"text":"霧の渡し場"}},
			{"id":"b","layer":2,"kind":"text","name":"返事","start":5.13,"end":7.0,"properties":{"text":"舟を待とう"}},
			{"id":"d","layer":5,"kind":"text","name":"足音","start":2.4,"end":2.9,"properties":{"text":"…"}},
			{"id":"c","layer":3,"kind":"text","name":"場面転換","start":8.0,"end":10.0,"properties":{"text":"対岸へ"}}]})
		board.select_track(0)
		board.seek(1.5)
		await _settle()
		var line := board._timeline
		var y := row_y(board, "a")
		var right := Vector2(line.pixel(3.0), y)
		var near := Vector2(line.pixel(5.13) - 3, y)
		var ruler := Vector2(near.x, 8)
		button(line, ruler, true)
		button(line, ruler, false)
		check(board.time != 5.13, "カーソルは初期オフ")
		board.seek(1.5)
		button(line, right, true)
		move(line, near)
		check(line._band_guide[1] == 5.13 and line._band_snap.get("object", false), "他段の開始に吸着")
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		move(line, near, false, true)
		check(line._band_snap.is_empty() and line._band_guide[1] != 5.13, "Altで一時解除")
		button(line, near, false)
		check(band(board, "a").end == 5.13 and board.undo_edit(), "離して確定し一度で戻る")
		await _toggle(board, true)
		button(line, right, true)
		move(line, near)
		check(line._band_snap.is_empty() and line._band_guide[1] != 5.13, "帯の吸着を無効化")
		button(line, right, false)
		button(line, ruler, true)
		check(board.time == 5.13, "カーソルだけ吸着")
		var empty := Vector2(line.pixel(7.0) + 4, line.HEADER + 3.5 * line.row_height)
		move(line, empty)
		check(board.time == 7.0, "カーソル移動中に終了へ吸着")
		button(line, empty, false, false, true)
		check(board.time != 7.0, "カーソルのAlt解除")
		button(line, empty, true)
		button(line, empty, false)
		check(board.time == 7.0, "空白のクリックでも吸着")
		var inside := Vector2(line.pixel(2.4) + 3, y)
		button(line, inside, true)
		button(line, inside, false)
		check(board.time == 2.4, "帯の上のクリックも別段の端へ吸着")
		button(line, inside, true, false, true)
		button(line, inside, false, false, true)
		check(board.time != 2.4, "帯クリックでAlt解除")
		await _toggle(board, false)
		# Altで置いた再生線は別段の開始から3px。先に競合を確認し、単独試験では離す。
		var left := Vector2(line.pixel(1.0), y)
		button(line, left, true)
		move(line, inside)
		check(line._band_guide[0] == board.time, "3px先の再生線が近ければそこに吸着")
		button(line, left, false)
		board.seek(1.5)
		button(line, left, true)
		move(line, inside)
		check(line._band_guide[0] == 2.4, "左端を別の開始に吸着")
		button(line, inside, false)
		check(band(board, "a").start == 2.4 and board.undo_edit(), "左端の確定と復元")
		var body := Vector2(line.pixel(2.0), y)
		var target := Vector2(line.pixel(4.13) + 3, y)
		button(line, body, true)
		move(line, target)
		check(line._band_snap.get("edge") == 1, "帯全体の右端")
		button(line, target, false)
		check(is_equal_approx(band(board,"a").end, 5.13) and board.undo_edit(), "全体移動を確定")
		board._band_selection = {"a":true, "b":true}
		button(line, body, true)
		move(line, target)
		check(line._band_snap.is_empty(), "一緒に動く帯は除外")
		button(line, body, false)
		line._zoom = 2.0
		line._view_start = 0.5
		board._band_selection.clear()
		right.x = line.pixel(3.0)
		button(line, right, true)
		move(line, Vector2(line.pixel(5.13) - 9, y))
		check(line._band_snap.is_empty(), "倍率変更後に範囲外")
		move(line, Vector2(line.pixel(5.13) - 7, y))
		check(line._band_snap.get("time") == 5.13, "倍率変更後も表示距離で判定")
		button(line, right, false)
		var aligned := board.shot.duplicate(true)
		for t: Dictionary in aligned.tracks:
			if t.id in ["a", "d"]:
				t.band_group = "g"
				t.end = 3.0
		board.edit_shot(aligned)
		await _settle()
		right.x = line.pixel(3.0)
		button(line, right, true)
		move(line, right + Vector2(4, 0))
		check(line._band_snap.is_empty(), "同時に動く端には吸着しない")
		near.x = line.pixel(5.13) - 3
		button(line, near, false)
		check(band(board,"a").end == 5.13 and band(board,"d").end == 5.13, "揃った端を同時に吸着")
		board.free()
	print("帯・カーソル吸着 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
