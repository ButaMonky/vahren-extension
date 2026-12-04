# 槍の見本をボーン工房で開き、値グラフと下見の角度・槍先の位置を実測する。
# マウス操作、数値欄、履歴を経て保存し、読み直した見本で同じ値を確かめる。
extends "res://tests/check_motion_maker.gd"

const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
const JSON_FLOAT_TOLERANCE := 1e-15


# 制作画面のボタンからグラフを開き、見本の回転と伸びを順に編集する。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	maker._load_draft(SAMPLE, true)
	_select_lane(maker, "rotation")
	var original := maker.draft.duplicate(true)
	var button := maker.find_child("MotionValueGraphButton", true, false) as Button
	_verify("制作画面から選択した項目の値グラフを開ける", button != null and button.is_visible_in_tree())
	if button != null:
		button.pressed.emit()
		await _settle()
		var graph = maker.find_child("MotionValueGraph", true, false)
		_verify("グラフが開き、槍の5つの回転キーを同じ面に描く", graph != null and graph.visible
			and maker.lane_keys("rotation").size() == 5)
		_verify("グラフを表示しただけでは文書に変更が入らない", maker.draft == original)
		if graph != null and graph.visible:
			await _edit_rotation(maker, graph)
			graph.hide()
			await _settle()
			_select_lane(maker, "extension")
			button.pressed.emit()
			await _settle()
			graph = maker.find_child("MotionValueGraph", true, false)
			await _edit_extension(maker, graph)
			graph.hide()
			await _settle()
			_round_trip(maker)
			await _edge_lanes(maker, button)
	editor.queue_free()
	await _settle()
	print("動きの値グラフ　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 本物の槍の動きに含まれる胸の回転か、槍の伸びを選ぶ。
func _select_lane(maker: Maker, lane: String) -> void:
	maker._change_phase("motion")
	maker._select_clip("spear")
	maker.select_handle("bone", "chest")
	maker.select_property(lane)


# キーをつかみ、時刻・角度と取っ手を動かし、数値欄・拡大・履歴を比較する。
func _edit_rotation(maker: Maker, graph) -> void:
	var plot: Control = graph.plot
	var keys := maker.lane_keys("rotation").duplicate(true)
	for i in keys.size():
		var actual: Vector2 = plot.point_values(plot.key_position(i))
		_verify("回転の%d番目のキーが実際の秒と角度に並ぶ" % (i + 1),
			actual.is_equal_approx(Vector2(keys[i][0], keys[i][1])))
	await _mouse(plot, plot.key_position(1), plot.plot_position(0.18, -6.0))
	var edited: Array = maker.lane_keys("rotation")[1]
	_verify("ドラッグでキーの秒と角度が同時に変わる", absf(edited[0] - 0.18) <= 0.002
		and absf(edited[1] + 6.0) <= 0.15)
	var undo := graph.find_child("MotionGraphUndo", true, false) as Button
	var redo := graph.find_child("MotionGraphRedo", true, false) as Button
	undo.pressed.emit()
	_verify("1回の取り消しでドラッグ前の5キーに戻る", maker.lane_keys("rotation") == keys)
	redo.pressed.emit()
	_verify("やり直しでドラッグしたキーが復元される", maker.lane_keys("rotation")[1] == edited)
	graph.select_index(1)
	var time_field := graph.find_child("MotionGraphTime", true, false) as SpinBox
	var value_field := graph.find_child("MotionGraphValue", true, false) as SpinBox
	time_field.value = 0.18
	value_field.value = -5.0
	var a: Array = maker.lane_keys("rotation")[1]
	_verify("数値入力が回転キーの秒と度に反映される", is_equal_approx(a[0], 0.18) and is_equal_approx(a[1], -5.0))
	var b: Array = maker.lane_keys("rotation")[2]
	var destination: Vector2 = plot.plot_position(lerpf(a[0], b[0], 0.25), lerpf(a[1], b[1], 0.75))
	await _mouse(plot, plot.handle_position(1, 0), destination)
	a = maker.lane_keys("rotation")[1]
	_verify("区間の取っ手をマウスで動かす", absf(a[3][0] - 0.25) < 0.015 and absf(a[3][1] - 0.75) < 0.015)
	for pair in [[0, 0.25], [1, 0.75], [2, 0.75], [3, 0.75]]:
		var handle := graph.find_child("MotionGraphHandle%d" % pair[0], true, false) as SpinBox
		handle.value = pair[1]
	# 対称な時間取っ手なら半分の時刻でベジェの進みは0.6875。角度を骨の行列から測る。
	var before_seek := maker.draft.duplicate(true)
	var background: Vector2 = plot.plot_position(0.25, 0.0)
	await _mouse(plot, background, background)
	_verify("グラフの区間途中を選ぶと文書を変えず、その時刻の下見に移る",
		is_equal_approx(maker.playhead, 0.25) and maker.draft == before_seek)
	_verify("区間途中の回転がグラフのベジェ曲線と下見で一致する",
		absf(_angle(maker) - lerpf(-5.0, 25.0, 0.6875)) < 0.03)
	var time_zoom := graph.find_child("MotionGraphTimeZoom", true, false) as SpinBox
	var value_zoom := graph.find_child("MotionGraphValueZoom", true, false) as SpinBox
	var base: Rect2 = plot.visible_range()
	time_zoom.value = 2.0
	var horizontal: Rect2 = plot.visible_range()
	value_zoom.value = 2.0
	var both: Rect2 = plot.visible_range()
	_verify("時間と値の表示範囲を別々に拡大する", horizontal.size.x < base.size.x
		and is_equal_approx(horizontal.size.y, base.size.y) and is_equal_approx(both.size.x, horizontal.size.x)
		and both.size.y < horizontal.size.y)
	time_zoom.value = 1.0
	value_zoom.value = 1.0
	await _picture(graph, "rotation")


# 槍の伸びを数値で変更し、描画される槍先の位置から実際の割合を測る。
func _edit_extension(maker: Maker, graph) -> void:
	graph.select_index(2)
	var field := graph.find_child("MotionGraphValue", true, false) as SpinBox
	field.value = 1.2
	var upper := float(maker.lane_keys("extension")[2][1])
	field.value = -0.2
	_verify("伸びの数値入力は最大1、最小0に収まる", is_equal_approx(upper, 1.0)
		and is_zero_approx(maker.lane_keys("extension")[2][1]))
	field.value = 0.64
	maker.seek(0.32)
	var plotted: Vector2 = graph.plot.point_values(graph.plot.key_position(2))
	_verify("槍の5つのキーを0～1の伸びとして編集する", maker.lane_keys("extension").size() == 5
		and plotted.is_equal_approx(Vector2(0.32, 0.64)))
	_verify("下見の槍先が全距離の64%まで伸びる", absf(_tip_ratio(maker) - 0.64) < 0.001)
	await _picture(graph, "extension")


# 秒と値だけでなく、取っ手の形と下見の2種類の実測値を再読込後に比べる。
func _round_trip(maker: Maker) -> void:
	var path := "user://value-graph-%d.json" % Time.get_ticks_usec()
	var before: Dictionary = maker.current_clip().duplicate(true)
	maker._save_to(path)
	maker._new_draft()
	maker._load_draft(path)
	_select_lane(maker, "rotation")
	maker.seek(0.25)
	var after: Dictionary = maker.current_clip()
	_verify("保存して読み直すと全キーと取っ手、途中の回転角を再現する",
		_matches_saved_clip(before, after) and absf(_angle(maker) - lerpf(-5.0, 25.0, 0.6875)) < 0.03)
	var edited: Dictionary = before.duplicate(true)
	var edited_key: Array = edited.tracks.chest.rotation[1]
	edited_key[3][0] += 1e-10
	_verify("再読込の比較で取っ手の数値の変化を検出する", not _matches_saved_clip(before, edited))
	edited_key[3][0] = before.tracks.chest.rotation[1][3][0]
	edited_key[3].pop_back()
	_verify("再読込の比較で取っ手の欠落を検出する", not _matches_saved_clip(before, edited))
	maker.seek(0.32)
	_verify("保存して読み直した槍先にも64%の伸びが残る", absf(_tip_ratio(maker) - 0.64) < 0.001)
	var parts := path.get_basename() + "_parts"
	for file in DirAccess.get_files_at(parts):
		DirAccess.remove_absolute(parts.path_join(file))
	DirAccess.remove_absolute(parts)
	DirAccess.remove_absolute(path)


# JSON の読み戻しで生じる64ビット浮動小数点の丸めだけを許容する。
# 辞書のキー、配列の長さと順番、値の型、文字列は完全に一致させる。
func _matches_saved_clip(before: Variant, after: Variant) -> bool:
	var value_type := typeof(before)
	if value_type != typeof(after):
		return false
	match value_type:
		TYPE_DICTIONARY:
			if before.size() != after.size():
				return false
			for key in before:
				if not after.has(key) or not _matches_saved_clip(before[key], after[key]):
					return false
		TYPE_ARRAY:
			if before.size() != after.size():
				return false
			for index in before.size():
				if not _matches_saved_clip(before[index], after[index]):
					return false
		TYPE_FLOAT:
			var scale := maxf(1.0, maxf(absf(before), absf(after)))
			return absf(before - after) <= JSON_FLOAT_TOLERANCE * scale
		_:
			return before == after
	return true


# まだキーのない帯と、手書き素材の単独キーでも値を変えずに扱える。
func _edge_lanes(maker: Maker, button: Button) -> void:
	maker._new_draft()
	maker._change_phase("motion")
	maker._select_clip("spear")
	maker.select_property("scale_x")
	button.pressed.emit()
	await _settle()
	var graph = maker.find_child("MotionValueGraph", true, false)
	var field := graph.find_child("MotionGraphValue", true, false) as SpinBox
	_verify("空の項目を表示してもキーを作らない", not field.editable and maker.lane_keys("scale_x").is_empty())
	graph.hide()
	await _settle()
	maker.current_clip().tracks["root"] = {"scale_x": [[0.3, -2.0]]}
	button.pressed.emit()
	await _settle()
	graph = maker.find_child("MotionValueGraph", true, false)
	var time_field := graph.find_child("MotionGraphTime", true, false) as SpinBox
	time_field.value = 0.4
	var keys := maker.lane_keys("scale_x")
	_verify("手書きの負倍率を持つ単独キーは、時刻だけ変えても倍率を保つ",
		keys.size() == 1 and is_equal_approx(keys[0][0], 0.4) and is_equal_approx(keys[0][1], -2.0))
	maker.current_clip().tracks.root.scale_x = [[0.50000001, 1.0], [0.50000002, 2.0], [0.50000003, 3.0]]
	graph.select_index(1)
	graph.set_key_point(1, 0.4, 2.0)
	keys = maker.lane_keys("scale_x")
	_verify("単精度では区別できない3キーも、中央を動かした後に昇順で保存できる",
		keys[0][0] < keys[1][0] and keys[1][0] < keys[2][0] and Rig.validate(maker.draft).is_empty())
	graph.hide()
	await _settle()


# 胸の描画行列から親の回転を差し引く。
func _angle(maker: Maker) -> float:
	var bones: Dictionary = maker.current_pose().bones
	var local: Transform2D = bones.hips.affine_inverse() * bones.chest
	return rad_to_deg(local.get_rotation())


# 伸びが0の穂先から照準点までの線分に、下見の穂先を投影する。
func _tip_ratio(maker: Maker) -> float:
	var spear: Dictionary = maker.current_pose().spear
	var rest: Vector2 = spear.origin + spear.heading * float(maker.current_clip().spear.tip_offset)
	var line: Vector2 = spear.target - rest
	return (Vector2(spear.tip) - rest).dot(line) / line.length_squared()


# 指定されたときだけ、実際のグラフ窓を描画した画像を残す。
func _picture(graph: Window, lane: String) -> void:
	var prefix := OS.get_environment("VAHREN_VALUE_GRAPH_CAPTURE")
	if prefix.is_empty():
		return
	await _settle()
	await RenderingServer.frame_post_draw
	_verify("値グラフの画面を保存する", graph.get_texture().get_image().save_png(prefix + "-" + lane + ".png") == OK)
