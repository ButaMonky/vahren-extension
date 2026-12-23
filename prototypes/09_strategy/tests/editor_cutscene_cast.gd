# #1185：出演者の差し替えの設定欄、下見、本番の画面。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const OLD := "res://library/共通/motions/workshop_spearman/motion.json"
const OTHER := "res://library/共通/motions/temae_yarare_sample/motion.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func child() -> Dictionary:
	return {"duration": 4.0, "tracks": [{"id": "p1", "kind": "portrait", "start": 0.0, "end": 4.0, "source": OLD,
		"properties": {"clip": "spear", "x": 640.0, "y": 500.0, "scale": 3.0}}]}


func parent(cast := {}) -> Dictionary:
	var band := {"id": "c1", "kind": "composition", "start": 0.0, "end": 4.0, "shot_ref": {"event": "talk", "node": "s1"}}
	if not cast.is_empty():
		band.cast = cast
	return {"duration": 4.0, "tracks": [band], "markers": [{"time": 1.0, "name": "待ち", "kind": "stop"}]}


func project(shot: Dictionary) -> Dictionary:
	return {"events": [
		{"id": "talk", "name": "会話", "start": "s1", "nodes": [
			{"id": "s1", "kind": "shot", "title": "子", "shot": child(), "next": "end"}, {"id": "end", "kind": "end", "text": ""}]},
		{"id": "main", "name": "本編", "start": "m1", "nodes": [
			{"id": "m1", "kind": "shot", "title": "親", "shot": shot, "next": "end"}, {"id": "end", "kind": "end", "text": ""}]}]}


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := parent()
	board.edit_shot(shot, project(shot), "main", "m1")
	await process_frame
	await open_band(board)
	var original := await capture()
	check(node(board, "CastFrom") != null and node(board, "CastChoose") != null, "右のパネルに欄がある")
	check(node(board, "CastClear").disabled and reason(board).is_empty(), "差し替え前は「やめる」が押せない")
	check(not board.shot.tracks[0].has("cast"), "初期値は書き込まない")
	node(board, "CastChoose").pressed.emit()
	await process_frame
	var dialog := board.find_child("CastSourceDialog", true, false) as FileDialog
	check(dialog != null, "素材を選ぶ窓が開く")
	dialog.file_selected.emit(OTHER)
	await process_frame
	await process_frame
	check(board.shot.tracks[0].get("cast") == {"from": "p1", "source": OTHER}, "選ぶと保存される")
	check(reason(board).contains("動き「spear」がありません"), "足りない動きが出る：" + reason(board))
	var replaced := await capture()
	check(replaced.get_data() != original.get_data(), "下見の絵が変わる")
	board.undo_edit()
	await process_frame
	check(not board.shot.tracks[0].has("cast") and (await capture()).get_data() == original.get_data(), "元に戻す1回で戻る")
	board.redo_edit()
	await process_frame
	check(board.shot.tracks[0].has("cast"), "やり直せる")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(board.shot))
	board.edit_shot(saved, project(saved), "main", "m1")
	await open_band(board)
	check(saved.tracks[0].cast == {"from": "p1", "source": OTHER} and (await capture()).get_data() == replaced.get_data(), "保存→再読込で同じ")
	node(board, "CastClear").pressed.emit()
	await process_frame
	await process_frame
	check(not board.shot.tracks[0].has("cast"), "「差し替えをやめる」で消える")
	var lost := parent({"from": "無い", "source": OTHER})
	board.edit_shot(lost, project(lost), "main", "m1")
	await open_band(board)
	check(reason(board).contains("差し替える立ち絵が見つかりません") and node(board, "CastChoose").disabled, "無い from の理由が出る")
	check((await capture()).get_data() == original.get_data(), "無い from は元の出演者で出る")
	var stale := parent()
	board.edit_shot(stale, project(stale), "main", "m1")
	board.set_meta(&"cast_picks", {"c1": "無い"})
	await open_band(board)
	check(reason(board).is_empty() and not node(board, "CastChoose").disabled, "参照先に無い古い選択は忘れる")
	board.free()
	await process_frame

	var without := await play(parent())
	var with_cast := await play(parent({"from": "p1", "source": OTHER}))
	var with_lost := await play(parent({"from": "無い", "source": OTHER}))
	check(without.source == OLD and with_cast.source == OTHER, "本番の素材が変わる")
	check(without.image.get_data() != with_cast.image.get_data(), "本番の画面で絵が変わる")
	check(without.image.get_data() == with_lost.image.get_data(), "無い from でも本番が止まらない")
	print("出演者の差し替えの画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 帯を選び、折りたたまれた「素材と時間」を開く。
func open_band(board: Control) -> void:
	board.select_track(0)
	board.seek(0.5)
	await process_frame
	if node(board, "CastFrom") == null:
		for button: Node in board._fields.get_children():
			if button is Button and button.text == "▸ 素材と時間":
				button.pressed.emit()
				break
	await process_frame
	await process_frame


func play(shot: Dictionary) -> Dictionary:
	var data := project(shot)
	var player := Player.new()
	root.add_child(player)
	player.project = data
	check(player.begin(data.events[1], {}), "本番を開く")
	player.set_process(false)
	player._process(1.0)
	player._process(0.2)
	var image := await capture()
	var source := ""
	for composition: Dictionary in player._canvas.shot.tracks:
		source = composition.shot.tracks[0].source
	var result := {"image": image, "source": source}
	player.free()
	await process_frame
	return result


func capture() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(400, 100, 700, 500))


func node(board: Control, id: String) -> Button:
	return board._fields.find_child(id, true, false) as Button


func reason(board: Control) -> String:
	var label := board._fields.find_child("CastReason", true, false) as Label
	return label.text if label != null else ""


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
