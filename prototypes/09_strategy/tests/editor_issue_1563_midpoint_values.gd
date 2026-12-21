# 中間点ごとに項目の値を持ち、直線移動が中間点で区切られて動くことを確かめる（AviUtl2 と同じ）。
# 以前は中間点を足しても項目のキーが始点と終点の2つのままで、値は始点から終点へ一直線にしか動かなかった。
extends "res://tests/editor_issue_1643_movement_menu.gd"

const Points := preload("res://scripts/strategy/cutscene_band_points.gd")
const Motion := preload("res://scripts/strategy/cutscene_motion.gd")


func _near(a: Variant, b: float) -> bool:
	return absf(float(a) - b) < 0.0001


func _times(keys: Array) -> Array:
	return keys.map(func(key: Array) -> float: return snappedf(float(key[0]), 0.0001))


func _run() -> void:
	_data_checks()
	await _board_checks()
	print("中間点ごとの値 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))


# 帯の中身だけで、追加・値の変更・移動・削除を確かめる。
func _data_checks() -> void:
	var track := {"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 6.0,
		"properties": {"text": "霧"},
		"keys": {"opacity": [[0.0, 0.0, "linear"], [6.0, 100.0, "linear"]],
			"x": [[0.0, 0.0, "linear"], [1.0, 50.0, "linear"], [6.0, 600.0, "linear"]],
			"text": [[0.0, "霧", "step"], [6.0, "雨", "step"]]}}
	Points._apply_point(track, 3.0, -1)
	var opacity: Array = track.keys.opacity
	_check(_times(opacity) == [0.0, 3.0, 6.0], "中間点を足すと透明度にもキー")
	_check(_near(opacity[1][1], 50.0) and opacity[1][2] == "linear", "足したキーはその時刻の値と区間の方法")
	_check(_times(track.keys.x) == [0.0, 1.0, 3.0, 6.0], "中間点でない既存のキーは残す")
	_check(track.keys.text.size() == 2, "切り替わるだけの項目には足さない")
	# 中間点の値を変えると、その前後の区間で別々に直線で動く。
	opacity[1][1] = 100.0
	_check(_near(Motion.sample(opacity, 1.5, "a", track.keys, "opacity", track), 50.0), "始点から中間点の区間")
	_check(_near(Motion.sample(opacity, 3.0, "a", track.keys, "opacity", track), 100.0), "中間点で値に届く")
	_check(_near(Motion.sample(opacity, 4.5, "a", track.keys, "opacity", track), 100.0), "中間点から終点の区間")
	opacity[2][1] = 0.0
	_check(_near(Motion.sample(opacity, 4.5, "a", track.keys, "opacity", track), 50.0), "0→100→0 の山形")
	# 中間点を動かすと値も一緒に動く。
	var before: Array = track.midpoints.duplicate()
	track.midpoints = [4.0]
	Points.sync_keys(track, before)
	_check(_times(track.keys.opacity) == [0.0, 4.0, 6.0] and _near(track.keys.opacity[1][1], 100.0), "中間点の移動で値も移る")
	_check(_times(track.keys.x) == [0.0, 1.0, 4.0, 6.0], "移動しても他のキーはそのまま")
	# 中間点を消すと、その値も消える。
	Points._apply_point(track, 4.0, 0)
	_check(not track.has("midpoints") and _times(track.keys.opacity) == [0.0, 6.0], "中間点を消すと値も消える")
	_check(_times(track.keys.x) == [0.0, 1.0, 6.0], "消しても他のキーはそのまま")
	# 浅い写し（ドラッグの予告）でそろえても、元の帯のキーは変わらない。
	Points._apply_point(track, 2.0, -1)
	var preview := track.duplicate()
	preview.midpoints = [2.5]
	Points.sync_keys(preview, track.midpoints)
	_check(_times(preview.keys.opacity) == [0.0, 2.5, 6.0] and _times(track.keys.opacity) == [0.0, 2.0, 6.0], "予告は元のキーを変えない")
	# 中間点が2つ同時に動いても（Shift で後ろをまとめて動かす）、それぞれの値を保つ。
	Points._apply_point(track, 4.0, -1)
	track.keys.opacity[1][1] = 30.0
	track.keys.opacity[2][1] = 70.0
	before = track.midpoints.duplicate()
	track.midpoints = [4.0, 5.0]
	Points.sync_keys(track, before)
	var moved: Array = track.keys.opacity
	_check(_times(moved) == [0.0, 4.0, 5.0, 6.0] and _near(moved[1][1], 30.0) and _near(moved[2][1], 70.0), "まとめて動かしても値の順を保つ")

	_edge_checks()


# 見直しで見つかった端の扱い：伸ばした物の終わり、読み込みで動きを変えない、回転の組、分割した帯。
func _edge_checks() -> void:
	# 区間を伸ばして中間点が元の終わりを越えても、最後の値は物の終わりへ付いていく。
	var long := {"id": "b", "kind": "text", "start": 0.0, "end": 10.0, "midpoints": [8.0],
		"keys": {"x": [[0.0, 0.0, "linear"], [10.0, 100.0, "linear"]]}}
	Points.fill_keys(long)
	long.end = 15.0
	long.midpoints = [13.0]
	Points.sync_keys(long, [8.0])
	var x: Array = long.keys.x
	_check(_times(x) == [0.0, 13.0, 15.0] and _near(x[1][1], 80.0) and _near(x[2][1], 100.0), "伸ばしても値が逆戻りしない")
	# 補間移動などは、読み込みや移動方法の切替で黙って区切らない。作者が中間点を操作したときだけ区切る。
	var smooth := {"id": "c", "kind": "text", "start": 0.0, "end": 6.0, "midpoints": [2.0],
		"keys": {"x": [[0.0, 0.0, "spline"], [3.0, 30.0, "spline"], [6.0, 0.0, "spline"]],
			"y": [[0.0, 0.0, "linear"], [6.0, 60.0, "linear"]]}}
	Points.fill_keys(smooth)
	_check(_times(smooth.keys.x) == [0.0, 3.0, 6.0] and _times(smooth.keys.y) == [0.0, 2.0, 6.0], "読み込みでは直線だけ区切る")
	Points.fill_keys(smooth, "", true)
	_check(_times(smooth.keys.x) == [0.0, 2.0, 3.0, 6.0], "作者の操作では補間移動も区切る")
	# 回転の組は3つそろって区切る（直線移動(回転)が組として働き続ける）。
	var turn := {"id": "d", "kind": "text", "start": 0.0, "end": 6.0, "midpoints": [3.0], "keys": {
		"rot_x": [[0.0, 0.0, "linear_rot"], [6.0, 90.0, "linear_rot"]],
		"rot_y": [[0.0, 0.0, "linear_rot"], [6.0, 90.0, "linear_rot"]],
		"rot_z": [[0.0, 0.0, "linear_rot"], [6.0, 0.0, "linear_rot"]]}}
	Points.fill_keys(turn, "rot_x")
	_check(_times(turn.keys.rot_y) == [0.0, 3.0, 6.0] and _times(turn.keys.rot_z) == [0.0, 3.0, 6.0], "回転の組は組ごと区切る")
	# 分割した片で中間点を動かしても、隣の片との境目の値は変わらない。
	var piece := {"id": "e", "kind": "text", "start": 2.0, "end": 6.0, "key_start": 0.0, "split_group": "g",
		"midpoints": [4.0], "keys": {"x": [[0.0, 0.0, "linear"], [4.0, 40.0, "linear"], [10.0, 100.0, "linear"]]}}
	var edge_before := float(Motion.sample(piece.keys.x, 6.0, "g", piece.keys, "x", piece))
	piece.midpoints = [5.0]
	Points.sync_keys(piece, [4.0])
	var after_edge := float(Motion.sample(piece.keys.x, 6.0, "g", piece.keys, "x", piece))
	_check(_near(after_edge, edge_before) and _times(piece.keys.x) == [0.0, 2.0, 5.0, 6.0, 10.0], "分割した片の境目を保つ")


# 編集画面で、読み込み・中間点の追加・設定欄の左右の値が中間点で区切られることを確かめる。
func _board_checks() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 前に作った物：中間点はあるのにキーが始点と終点だけ。
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 6.0, "midpoints": [2.0],
		"properties": {"text": "霧"}, "keys": {"x": [[0.0, 100.0, "linear"], [6.0, 700.0, "linear"]]}}]})
	board.select_track(0)
	await _settle()
	var keys: Array = board._current().keys.x
	_check(_times(keys) == [0.0, 2.0, 6.0] and _near(keys[1][1], 300.0), "読み込みで中間点にキーを置く")
	board.seek(3.0)
	await _settle()
	var row: Variant = board._property_rows.get("x", {}).get("input")
	_check(row != null and row.pair.get_child_count() == 2, "設定欄に左右の値")
	if row == null or row.pair.get_child_count() < 2:
		board.queue_free()
		return
	var left: SpinBox = row.pair.get_child(0)
	var right: SpinBox = row.pair.get_child(1)
	_check(_near(left.key_time, 2.0) and _near(right.key_time, 6.0), "中間点の後ろの区間を出す")
	# 中間点の値（左の欄）を変えると、その時刻のキーが変わる。文字のXは画面中央が0の表示。
	left.value = 900.0 - 960.0
	await _settle()
	keys = board._current().keys.x
	_check(_near(keys[1][1], 900.0) and _near(keys[0][1], 100.0), "左の欄は中間点のキーに書く")
	_check(_near(board._property_at(board._current(), "x", 0.0, 1.0), 500.0), "前の区間は中間点の値へ向かう")
	# 画面から中間点を足すと、今の値で区切りが増える。
	Points.edit(board, board._current(), 4.0, false)
	await _settle()
	keys = board._current().keys.x
	_check(_times(keys) == [0.0, 2.0, 4.0, 6.0] and _near(keys[2][1], 800.0), "中間点の追加で値の区切りが増える")
	_check(board.undo_edit() and _times(board._current().keys.x) == [0.0, 2.0, 6.0], "追加を元に戻すと値も戻る")
	# 先に中間点を置いた物で「移動無し」から直線移動にすると、中間点にも値の区切りができる。
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "b", "kind": "text", "layer": 1, "start": 0.0, "end": 6.0, "midpoints": [2.0, 4.0],
		"properties": {"text": "霧", "x": 1000.0}}]})
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	var menu := await _open(board)
	_check(menu != null, "移動方法の一覧を開く")
	if menu != null:
		await _choose(menu, 1)
		keys = board._current().get("keys", {}).get("x", [])
		_check(_times(keys) == [0.0, 2.0, 4.0, 6.0], "直線移動にすると中間点にもキー")
		_check(keys.all(func(key: Array) -> bool: return _near(key[1], 1000.0)), "置いた直後は値が変わらない")
	board.queue_free()
	await _settle()
