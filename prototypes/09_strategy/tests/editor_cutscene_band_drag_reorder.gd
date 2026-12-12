# #1245：帯（上段A 1〜3秒、下段B 4〜6秒）のAをつかんで1秒右へ動かし、押したまま Ctrl+↓ で段を入れ替えてから離す。
# つかんでいないBの時刻を変えず、Aだけが動く。Undo 1回目でAの時刻、2回目で段の入れ替えが戻る。
# ほかに、時間が重なって段と配列の番号が入れ替わる場合も確かめる（離すのは、つかんだ帯が今いる段の行）。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1920, 1080)
	await scene_of("Issueの手順", [1.0, 3.0], [4.0, 6.0])
	await scene_of("並びも変わる", [4.0, 6.0], [1.0, 3.0])
	# 時間が重なる帯は Ctrl+↓ で段と並び（配列の番号）が入れ替わり、つかんだ行にBが来る。
	await scene_of("重なる帯", [1.0, 3.0], [2.0, 4.0])
	print("帯のドラッグ中の段の入れ替え　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

# 上段Aを a_times、下段Bを b_times に置き、Aを1秒右へドラッグする途中で Ctrl+↓ を押す。
func scene_of(title: String, a_times: Array, b_times: Array) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var start := {"duration": 8.0, "tracks": [
		{"id": "a", "kind": "text", "source": "", "start": a_times[0], "end": a_times[1], "properties": {"text": "上段A"}},
		{"id": "b", "kind": "text", "source": "", "start": b_times[0], "end": b_times[1], "properties": {"text": "下段B"}}]}
	# 2本は時間が重ならないので、段を明示して上下に分ける。
	start.tracks[0].layer = 1
	start.tracks[1].layer = 2
	board.edit_shot(start)
	await process_frame
	await process_frame
	var timeline: Control = board._timeline
	board.select_track(index_of(board, "a"))
	var original: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	var y: float = row_y(board, "a")
	check(y > 0.0, "%s：上段Aの行がある" % title)
	# Aの中央をつかんで1秒右へ。
	var grab: float = (float(a_times[0]) + float(a_times[1])) * 0.5
	button(timeline, Vector2(timeline.pixel(grab), y), true)
	move(timeline, Vector2(timeline.pixel(grab + 1.0), y))
	# 押したまま Ctrl+↓ で段を入れ替える。
	var reorder := InputEventKey.new()
	reorder.keycode = KEY_DOWN
	reorder.ctrl_pressed = true
	reorder.pressed = true
	timeline._gui_input(reorder)
	var swapped: Dictionary = board.shot.duplicate(true)
	check(int(band(board, "a").layer) != int(original.tracks[0].layer), "%s：ドラッグ中に段を入れ替えた" % title)
	var now_y: float = row_y(board, "a")
	move(timeline, Vector2(timeline.pixel(grab + 1.0), now_y))
	button(timeline, Vector2(timeline.pixel(grab + 1.0), now_y), false)
	var b := band(board, "b")
	var a := band(board, "a")
	check(is_equal_approx(float(b.start), float(b_times[0])) and is_equal_approx(float(b.end), float(b_times[1])),
		"%s：つかんでいないBは動かない（いま %.2f〜%.2f）" % [title, float(b.start), float(b.end)])
	check(is_equal_approx(float(a.start), float(a_times[0]) + 1.0) and is_equal_approx(float(a.end), float(a_times[1]) + 1.0),
		"%s：つかんだAが1秒右へ動く（いま %.2f〜%.2f）" % [title, float(a.start), float(a.end)])
	check(board.get_edit_history().labels.size() == history + 2, "%s：段の入れ替えと時刻の移動で履歴は2件" % title)
	# 1回目の Undo でAの時刻、2回目で段の並びが戻る。
	board.undo_edit()
	check(times_of(board.shot) == times_of(swapped), "%s：Undo 1回目でAの時刻が戻り、Bはそのまま" % title)
	board.undo_edit()
	check(times_of(board.shot) == times_of(original) and int(band(board, "a").layer) == int(original.tracks[0].layer),
		"%s：Undo 2回目で段の並びも元に戻る" % title)
	board.free()

# 帯IDごとの開始・終了。並び順が変わっても比べられるようにする。
func times_of(data: Dictionary) -> Dictionary:
	var result := {}
	for item: Dictionary in data.tracks:
		result[item.id] = [snappedf(float(item.start), 0.0001), snappedf(float(item.end), 0.0001)]
	return result

func index_of(board: Control, id: String) -> int:
	for i in board.shot.tracks.size():
		if board.shot.tracks[i].id == id:
			return i
	return -1

func band(board: Control, id: String) -> Dictionary:
	var index := index_of(board, id)
	return board.shot.tracks[index] if index >= 0 else {}

# その帯が載っている段の行の、縦の中央。
func row_y(board: Control, id: String) -> float:
	var timeline: Control = board._timeline
	for i in timeline.rows.size():
		for index: int in timeline.rows[i].members:
			if board.shot.tracks[index].id == id:
				return timeline.HEADER + (i + 0.5) * timeline.ROW
	return -1.0

func button(timeline: Control, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	timeline._gui_input(event)

func move(timeline: Control, to: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
