# #1173：話し手の動きの設定欄、下見、本番の画面。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Geometry := preload("res://scripts/strategy/cutscene_object_geometry.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func scene(with_motion: bool) -> Dictionary:
	var text := {"id": "t1", "kind": "text", "start": 1.0, "end": 4.0, "speaker": "灯", "properties": {"text": "こんにちは"}}
	if with_motion:
		text.line_motion = {"portrait": "p1", "clip": "spear"}
	return {"duration": 4.0, "tracks": [{"id": "p1", "kind": "portrait", "name": "灯", "start": 0.0, "end": 4.0,
		"source": SAMPLE, "properties": {"clip": "idle", "x": 640.0, "y": 500.0, "scale": 3.0}}, text],
		"markers": [{"time": 1.0, "name": "台詞", "kind": "stop"}]}


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var plain := scene(false)
	plain.erase("markers")
	board.edit_shot(plain)
	await process_frame
	board.select_track(1)
	await process_frame
	var portraits := picker(board, "TextLineMotionPortrait")
	var clips := picker(board, "TextLineMotionClip")
	check(portraits != null and clips != null, "右のパネルに2つの欄がある")
	check(chosen(portraits) == "p1" and chosen(clips) == "" and clips.get_item_text(clips.selected) == "なし",
		"初めは名前が話し手と同じ立ち絵・動きなし")
	check(not board.shot.tracks[1].has("line_motion"), "初期値は書き込まない")
	choose(clips, "spear")
	await process_frame
	check(board.shot.tracks[1].get("line_motion") == {"portrait": "p1", "clip": "spear"}, "選ぶと保存される")
	board.undo_edit()
	await process_frame
	check(not board.shot.tracks[1].has("line_motion"), "元に戻す1回で消える")
	board.redo_edit()
	await process_frame
	check(board.shot.tracks[1].has("line_motion"), "やり直せる")

	board.seek(1.39)
	await process_frame
	var moving := await capture()
	var frame: Dictionary = board._canvas._pose.portraits[0]
	check(is_equal_approx(frame.pose.get("line_motion", {}).get("seconds", -1.0), 0.39), "下見の姿に動きが入る")
	var box: Dictionary = Geometry._portrait(board._canvas, frame)
	var still: Dictionary = frame.duplicate(true)
	still.pose.erase("line_motion")
	check(box.get("quad") != Geometry._portrait(board._canvas, still).get("quad"), "選択枠も動きに合わせる")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(board.shot))
	saved.tracks[1].erase("line_motion")
	board.edit_shot(saved)
	board.seek(1.39)
	await process_frame
	check(moving.get_data() != (await capture()).get_data(), "下見の絵が変わる")

	var lost := scene(true)
	lost.tracks[1].line_motion.clip = "無い動き"
	board.edit_shot(JSON.parse_string(JSON.stringify(lost)))
	await process_frame
	board.select_track(1)
	await process_frame
	check(reason(board).contains("無い動き") and chosen(picker(board, "TextLineMotionClip")) == "無い動き", "無い動きの理由が出る：" + reason(board))
	choose(picker(board, "TextLineMotionClip"), "")
	check(not board.shot.tracks[1].has("line_motion"), "「なし」に戻すと項目が消える")
	lost.tracks[1].line_motion = {"portrait": "消した", "clip": "spear"}
	board.edit_shot(lost.duplicate(true))
	await process_frame
	board.select_track(1)
	await process_frame
	check(reason(board).contains("見つかりません"), "消した立ち絵の理由が出る：" + reason(board))
	var alone := scene(false)
	alone.tracks.remove_at(0)
	board.edit_shot(alone)
	await process_frame
	board.select_track(0)
	await process_frame
	check(picker(board, "TextLineMotionClip").disabled and picker(board, "TextLineMotionPortrait").disabled
		and reason(board).contains("立ち絵がない"), "立ち絵が無いと押せず理由が出る")
	board.free()
	await process_frame

	# 本番の画面：クリック待ちで台本が止まっていても動く。
	var with_motion := await play(scene(true), 0.39)
	var without := await play(scene(false), 0.39)
	check(with_motion.waiting and is_equal_approx(with_motion.seconds, 0.39), "本番の待ちの間に動きが進む：%s" % with_motion.seconds)
	check(with_motion.image.get_data() != without.image.get_data(), "本番の画面で絵が変わる")
	var after := await play(scene(true), 1.5)
	var after_plain := await play(scene(false), 1.5)
	check(after.image.get_data() == after_plain.image.get_data(), "長さの後は元の絵")
	var missing := scene(true)
	missing.tracks[1].line_motion.clip = "無い動き"
	var played := await play(missing, 0.39)
	check(played.image.get_data() == without.image.get_data(), "無い動きでも本番が同じ絵で進む")
	print("話し手の動きの画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func play(shot: Dictionary, wait: float) -> Dictionary:
	var doc := {"id": "line_motion", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "台詞", "next": "end", "shot": shot},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	var player := Player.new()
	root.add_child(player)
	check(player.begin(doc, {}), "本番を開く")
	player.set_process(false)
	player._process(1.0)
	player._process(wait)
	var image := await capture()
	var seconds := -1.0
	for frame: Dictionary in player._canvas._pose.portraits:
		seconds = float(frame.pose.get("line_motion", {}).get("seconds", -1.0))
	var result := {"waiting": player._stop_state.waiting, "seconds": seconds, "image": image}
	player.free()
	await process_frame
	return result


func capture() -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	# 点滅する「次へ」を避け、立ち絵のある中央だけを比べる。
	return root.get_texture().get_image().get_region(Rect2i(400, 100, 700, 500))


func picker(board: Control, node: String) -> OptionButton:
	return board._fields.find_child(node, true, false) as OptionButton


func chosen(button: OptionButton) -> String:
	return String(button.get_item_metadata(button.selected))


func choose(button: OptionButton, id: String) -> void:
	for i in button.item_count:
		if button.get_item_metadata(i) == id:
			button.select(i)
			button.item_selected.emit(i)
			return


func reason(board: Control) -> String:
	return (board._fields.find_child("TextLineMotionReason", true, false) as Label).text


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
