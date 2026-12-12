# #1171：クリック待ち中に下見の［消音］［隠す］［単独試聴］［すべて解除］を切り替えても、待ちの経過を戻さない。
# 作者が意図して再生位置を動かした（シーク）ときは、これまでどおり待ちを作り直す。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const STOP := 2.0
const WAIT := 5.0
const WAITED := 1.25

var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var fixture := {"duration": 8.0, "markers": [{"name": "待ち", "time": STOP, "kind": "stop", "preview_wait": WAIT}],
		"tracks": [
			{"id": "sky", "kind": "background", "source": "res://data/strategy/art/watergate-night.png", "start": 0.0, "end": 8.0},
			{"id": "letter", "kind": "text", "start": 0.0, "end": 8.0, "properties": {"text": "水門の合図"}},
			{"id": "bell", "kind": "audio", "source": "res://assets/sounds/rain_loop.wav", "start": 0.0, "end": 8.0},
			{"id": "moving", "kind": "text", "start": 0.0, "end": 8.0, "run_during_wait": true,
				"properties": {"text": "→"}, "keys": {"x": [[0.0, 0.0], [8.0, 800.0]]}}]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(fixture)
	await process_frame
	var saved: Dictionary = fixture.duplicate(true)
	var cases: Array[String] = ["文字の帯を隠す", "文字の帯を表示に戻す", "音の帯を消音する", "音の帯を単独試聴にする",
		"単独試聴を外す", "すべて解除"]
	for step: int in cases.size():
		_wait_in(board)
		var clock = board._preview_clock
		if not check(clock.waiting and is_equal_approx(clock.waits[0], WAITED), "%s：前に待ちが%.2f秒たっている" % [cases[step], WAITED]):
			continue
		var before_e: float = clock.e
		check(_moving_at(board, (STOP + WAITED) * 100.0), "%s：待ち中も文字が動く" % cases[step])
		_toggle(board, step)
		check(_moving_at(board, (STOP + WAITED) * 100.0), "%s：動く文字が巻き戻らない" % cases[step])
		check(board._canvas._pose.texts.size() == (1 if step == 0 else 2)
			and board._canvas._preview_audio_enabled("bell") == (step not in [2, 4])
			and board._preview_solo.button_pressed == (step == 3), "%s：表示と試聴の設定を反映する" % cases[step])
		clock = board._preview_clock
		check(clock.waiting and is_equal_approx(clock.waits[0], WAITED) and is_equal_approx(clock.e, before_e)
			and is_equal_approx(board.time, STOP), "%s：待ちの経過・経過時間・再生位置を保つ" % cases[step])
		board._process(WAIT - WAITED + 0.1)
		var released: bool = not board._preview_clock.waiting
		board._process(0.5)
		check(released and is_equal_approx(board.time, STOP + 0.5), "%s：残りの待ち時間で待ちを抜けて次へ進む" % cases[step])
	check(fixture == saved, "下見の切り替えだけでは作品のデータが変わらない")
	# 意図したシークは、同じ位置でも待ちを作り直す（正常対照）。
	_wait_in(board)
	board.seek(STOP)
	check(not board._preview_clock.waiting and board._preview_clock.waits[0] == 0.0,
		"作者がシークしたときは、同じ位置でも待ちを最初からにする")
	board._set_playing(false)
	board.queue_free()
	await process_frame
	print("クリック待ち中の下見の切り替え　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 作者画面と同じ処理で、下見の表示・音の設定だけを切り替える。
func _toggle(board: Board, step: int) -> void:
	match step:
		0:
			board.select_track(1)
			board._set_track_preview_mute(true)
		1:
			board._set_track_preview_mute(false)
		2:
			board.select_track(2)
			board._set_track_preview_mute(true)
		3:
			board._set_track_preview_solo(true)
		4:
			board._set_track_preview_solo(false)
		5:
			board._reset_track_preview()


# 1秒から再生し、2秒のクリック待ちに入って1.25秒待った状態にする。毎フレームの再生は止めて手で進める。
func _wait_in(board: Board) -> void:
	board.seek(1.0)
	board._set_playing(true)
	board.set_process(false)
	board._process(1.0)
	board._process(WAITED)


func _moving_at(board: Board, x: float) -> bool:
	for item: Dictionary in board._canvas._pose.texts:
		if item.pose.text == "→":
			return is_equal_approx(item.pose.x, x)
	return false


func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
