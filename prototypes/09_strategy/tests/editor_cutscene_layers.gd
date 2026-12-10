# 演出エディターの段（AviUtl 式のレイヤー）：1つの段に物を時間をずらして何個でも置ける。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func ids(board) -> Array:
	return board.shot.tracks.map(func(t: Dictionary) -> String: return "%s@%d" % [t.id, int(t.layer)])

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 段を持たない帯は、1本ずつ別の段に置く（今までの重なり順のまま）。
	board.edit_shot({"duration": 10.0, "tracks": [
		{"id": "bg", "kind": "background", "start": 0.0, "end": 10.0, "source": "", "properties": {}, "keys": {}},
		{"id": "cap", "kind": "caption", "start": 0.0, "end": 3.0, "source": "", "properties": {}, "keys": {}}]})
	await process_frame
	check(not board.shot.tracks[0].has("layer") and board._timeline != null, "開いただけでは古い演出を書き換えない")
	check(Cuts.validate(board.shot).is_empty(), "振ったあとも検査を通る：%s" % Cuts.validate(board.shot))
	var timeline = board._timeline
	timeline.size = Vector2(1400, 400)
	board._sync_timeline()
	check(timeline.rows.size() >= Layers.MIN_ROWS and int(timeline.rows[0].layer) == 1, "空いた段も行として出す")

	# 右クリックの「物の追加」と同じ流れ：段2の 5〜8秒に字幕をもう1つ。
	board._pending_place = {"layer": 2, "start": 5.0, "end": 8.0}
	board.add_track("caption")
	await process_frame
	check(ids(board).size() == 3 and board.shot.tracks[2].layer == 2 and is_equal_approx(board.shot.tracks[2].start, 5.0),
		"同じ段に時間をずらして2つ目を置ける：%s" % str(ids(board)))
	check(Cuts.validate(board.shot).is_empty(), "同じ段の2つは検査を通る")
	board._sync_timeline()
	var row2: Dictionary = timeline.rows[timeline.layer_slot(2)]
	check(row2.members.size() == 2, "段2の行に2つの物が並ぶ")
	# 物の当たり：x で選ぶ。
	var y: float = timeline.HEADER + timeline.layer_slot(2) * timeline.ROW + 11.0
	timeline._band_hit(Vector2(timeline.pixel(6.5), y))
	check(timeline._hit_track == 2, "同じ段でも、押した時刻の物に当たる")
	timeline._band_hit(Vector2(timeline.pixel(1.5), y))
	check(timeline._hit_track == 1, "前の物にも当たる")

	# 重ならない所で止まる：段2の1つ目を右へ動かすと、2つ目の手前で止まる。
	var guide: PackedFloat64Array = board._band_drag_time(board.shot.tracks[1], timeline.BandHit.BODY, 4.0)
	check(is_equal_approx(guide[1], 5.0), "となりの物にぶつかる所で止まる：%s" % str(guide))
	# 重なる段へは移せない。
	board._commit_band_drag(2, timeline.BandHit.BODY, PackedFloat64Array([5.0, 8.0]), 5.0, 1)
	check(board.shot.tracks.filter(func(t: Dictionary) -> bool: return t.layer == 1).size() == 1, "背景と重なる段1へは移らない")
	# 空いた段へは移せる。
	board._commit_band_drag(2, timeline.BandHit.BODY, PackedFloat64Array([5.0, 8.0]), 5.0, 4)
	var moved: Dictionary = board.shot.tracks.back()
	check(moved.layer == 4 and board.shot.tracks.size() == 3, "空いた段4へ移す：%s" % str(ids(board)))
	check(Cuts.validate(board.shot).is_empty(), "移したあとも段の順に並ぶ")
	check(board.undo_edit() and board.shot.tracks[2].layer == 2, "取り消しで段2に戻る")

	# 段の挿入と削除。
	board._layer_menu_action(4, 2)
	check(ids(board) == ["bg@1", "cap@3", board.shot.tracks[2].id + "@3"], "段2に空の段を差し込むと下がずれる：%s" % str(ids(board)))
	board._layer_menu_action(5, 3)
	check(ids(board) == ["bg@1"], "段3を消すと中の物も消える：%s" % str(ids(board)))
	board._layer_menu_action(0, 1)
	check(ids(board) == ["bg@1"], "一番上の段はそれ以上上がらない")

	# 段の約束を破るデータは検査で止める。
	var bad := {"duration": 4.0, "tracks": [
		{"id": "a", "kind": "caption", "start": 0.0, "end": 3.0, "layer": 1},
		{"id": "b", "kind": "caption", "start": 2.0, "end": 4.0, "layer": 1}]}
	check(Cuts.validate(bad).contains("重なって"), "同じ段で時間が重なると止める：%s" % Cuts.validate(bad))
	bad.tracks[1].start = 3.0
	bad.tracks[0].layer = 2
	check(not Cuts.validate(bad).is_empty(), "段の順に並んでいないと止める")
	# 目盛りはフレームと秒。
	check(timeline._seconds_text(1.5) == "1.5秒", "秒の表示")
	board.free()
	print("演出の段（レイヤー）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("OK  " if ok else "NG  ") + title)
