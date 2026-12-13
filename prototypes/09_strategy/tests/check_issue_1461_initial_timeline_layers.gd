# 新しい場面から100段目まで広げ、通常のイベント編集で置いた帯を保存して下見する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const TEXT := "100段目の合図"
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 台本の作者画面から100段目の操作を通す。空の段は作品データへ書かない。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var path := "user://new-timeline-1461-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var editor := Editor.new()
	editor.initial_data = _scenario()
	root.add_child(editor)
	await process_frame
	var events := editor._open_events("chapter", "opening")
	var board: Board = events._shot
	await process_frame
	await process_frame
	var line: Board.Timeline = board._timeline
	var initial := line.visible_capacity()
	_check(board.shot.tracks.is_empty(), "空の段を開いても作品に帯を作らない")
	if _check(line.rows.size() == initial and initial < 100 and int(line.rows.at(0).layer) == 1,
		"新しいタイムラインは表示領域の段だけ並ぶ"):
		await _exercise_last_row(board, line, editor.doc, path)
	editor.queue_free()
	await process_frame
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	print("新しい演出の100段　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 実際の表示領域までスクロールし、空き行の追加メニューを使う。
func _exercise_last_row(board: Board, line: Board.Timeline, doc: Editor.Document, path: String) -> void:
	var scroll := board._timeline_scroll
	var position := Vector2(line.pixel(1.0), line.HEADER + 0.5 * line.ROW)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = position
	line._gui_input(click)
	click.pressed = false
	line._gui_input(click)
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	if not _check(menu != null, "1段目の空いた時刻で追加メニューが開く"):
		return
	var media := menu.get_item_submenu_node(0) as PopupMenu
	if not _check(media != null and media.get_item_text(4) == "テキスト", "メディアの5番目はテキスト"):
		return
	media.index_pressed.emit(4)
	menu.hide()
	if not _check(board.shot.tracks.size() == 1 and int(board.shot.tracks[0].layer) == 1
			and is_equal_approx(float(board.shot.tracks[0].start), 1.0),
			"指定した1段目の時刻にテキスト帯だけが置かれる"):
		return
	var band: Dictionary = board.shot.tracks[0]
	board._commit_band_drag(0, Board.Timeline.BandHit.BODY, PackedFloat64Array([band.start, band.end]), 1.0, 100, 0.0)
	await process_frame
	await process_frame
	scroll.scroll_vertical = roundi(scroll.get_v_scroll_bar().max_value)
	await process_frame
	await process_frame
	var y: float = line.HEADER + (line.layer_slot(100) + 0.5) * line.ROW
	var screen := line.get_global_transform_with_canvas() * Vector2(line.pixel(1.0), y)
	_check(scroll.scroll_vertical > 0 and scroll.get_global_rect().has_point(screen) and line.rows.size() == 103,
		"100段目の下に空き3段を確保して表示する")
	var visible: Vector2i = line._visible_rows(line.rows.size())
	_check(visible.y == 103 and visible.y - visible.x < 100, "描画対象は表示付近の行だけ")
	var body := board.find_child("TextBody", true, false) as TextEdit
	if not _check(body != null and body.editable, "追加したテキストの本文欄が開く"):
		return
	body.text = TEXT
	body.text_changed.emit()
	await process_frame
	board._canvas.seek(1.5)
	_check(_has_text(board._canvas), "作者の下見で100段目の本文が出る")
	_check(board.undo_edit() and board.undo_edit() and board.undo_edit() and board.shot.tracks.is_empty()
		and line.rows.size() == line.visible_capacity() and board.redo_edit() and board.redo_edit() and board.redo_edit()
		and board.shot.tracks[0].properties.text == TEXT,
		"帯の追加・100段への移動・本文を取り消すと初期表示へ戻り、やり直せる")
	var reopened := Editor.Document.new()
	if _check(doc.save(path) == OK and reopened.open(path) == OK, "作品を通常保存して開き直す"):
		var event: Dictionary = reopened.data.events[0]
		var tracks: Array = event.nodes[0].shot.tracks
		_check(tracks.size() == 1 and tracks[0].layer == 100, "空の段を保存せず置いた帯の段番号を保持する")
		await _check_playback(reopened.data, event)


# 再読込した台本を製品の章再生に渡す。
func _check_playback(data: Dictionary, event: Dictionary) -> void:
	var player := Player.new()
	player.project = data
	root.add_child(player)
	var opened := player.begin(event, {})
	player.set_process(false)
	player._canvas.seek(1.5)
	await process_frame
	_check(opened and player._shot_active and _has_text(player._canvas),
		"開き直した作品の章再生で100段目のテキストが出る")
	player.queue_free()
	await process_frame


# 下見と章再生の描画へ届いたテキストを照合する。
func _has_text(canvas: Control) -> bool:
	for frame: Dictionary in canvas._pose.get("texts", []):
		if frame.get("pose", {}).get("text") == TEXT:
			return true
	return false


# 通常の作品に、帯がまだない一つの演出を置く。
func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.intro_events = {}
	data.events = [{"id":"chapter", "name":"合図の章", "start":"opening", "nodes":[
		{"id":"opening", "kind":"shot", "title":"合図", "shot":{"duration":6.0, "tracks":[]}, "next":"done"},
		{"id":"done", "kind":"end", "text":""}]}]
	return data


func _check(ok: bool, description: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(description)
	return ok
