# 複数の帯を選んで右の設定欄の数値を変えると、選んだ同じ種類の帯すべてに反映する（#1563、AviUtl2 の説明書どおり）。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _x(board: Control, index: int) -> float:
	return float(board.shot.tracks[index].properties.x)


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	for i in 4:
		board.add_short_text()
		var track: Dictionary = board._current()
		track.properties.text = ["夜明け", "港町", "出航", "別"][i]
		track.properties.x = 300.0 + i * 300.0
	board.add_track("background")
	var before := board.shot.duplicate(true)
	board.edit_shot(before.duplicate(true))
	board.seek(0.4)
	await _settle()
	var count: int = board.shot.tracks.size()
	var background := count - 1
	board._select_band(background, false)
	board._select_band(0, true)
	board._select_band(1, true)
	board._select_band(2, true)
	await _settle()
	var current: Dictionary = board._current()
	var first: int = board.shot.tracks.find(current)
	_check(board._band_selection.size() == 4 and board._property_rows.has("x"), "4本を選んで X の行が出る（今の帯 %d）" % first)
	var others := [0, 1, 2].filter(func(i: int) -> bool: return i != first)
	var bg_before: Dictionary = board.shot.tracks[background].duplicate(true)
	# 値を入れると、選んだテキストすべてが同じ X になる。選んでいない帯・別の種類は変わらない。
	var row: Control = board._property_rows.x.input
	row.value_changed.emit(123.0)
	await _settle()
	var stored := _x(board, first)
	_check(is_equal_approx(stored, board._panel_input(board.shot.tracks[first], "x", 123.0)), "今の帯は入れた値 %s" % stored)
	_check(others.all(func(i: int) -> bool: return is_equal_approx(_x(board, i), stored)), "選んだテキストは同じ値 %s" % [[_x(board, 0), _x(board, 1), _x(board, 2)]])
	_check(is_equal_approx(_x(board, 3), 1200.0), "選んでいない帯は変わらない")
	_check(board.shot.tracks[background] == bg_before, "別の種類の帯は変わらない")
	_check(board.undo_edit() and board.shot == before, "一度で全部戻る")
	await _settle()
	# 施錠した帯には書かない。
	board.shot.tracks[others[0]].locked = true
	board._property_rows.x.input.value_changed.emit(50.0)
	await _settle()
	_check(is_equal_approx(_x(board, others[0]), float(before.tracks[others[0]].properties.x)), "施錠した帯は変わらない")
	_check(is_equal_approx(_x(board, others[1]), _x(board, first)), "施錠していない帯は変わる")
	board.undo_edit()
	board.shot.tracks[others[0]].erase("locked")
	await _settle()
	# キーがある帯：再生位置にキーがあればそのキーを書き換える。キーが無い時刻は自動キーの決まりに従う。
	var keyed: Dictionary = board.shot.tracks[others[0]]
	keyed["keys"] = {"x": [[0.4 - float(keyed.start), 10.0, "linear"], [2.0, 20.0, "linear"]]}
	var plain: Dictionary = board.shot.tracks[others[1]]
	plain["keys"] = {"x": [[2.0, 30.0, "linear"]]}
	board._object_auto_key = false
	board._changed("試験の準備：キーを置く")
	board._rebuild()
	await _settle()
	var snapshot: Dictionary = board.shot.duplicate(true)
	board._property_rows.x.input.value_changed.emit(77.0)
	await _settle()
	var target: Dictionary = board.shot.tracks[others[0]]
	_check(target.keys.x.size() == 2 and is_equal_approx(float(target.keys.x[0][1]), _x(board, first)) and float(target.keys.x[1][1]) == 20.0, "再生位置のキーだけ書き換える %s" % [target.keys.x])
	_check(board.shot.tracks[others[1]].keys.x == [[2.0, 30.0, "linear"]], "自動キーが切ならキーの無い時刻には書かない")
	_check(board._track_status.text.contains("1 本は"), "書かなかった帯を知らせる")
	board.undo_edit()
	_check(board.shot == snapshot, "キーのある帯もまとめて戻る")
	board._object_auto_key = true
	board.shot.tracks[others[1]].keys.x = [[2.0, 30.0, "linear"]]
	board._property_rows.x.input.value_changed.emit(66.0)
	await _settle()
	_check(board.shot.tracks[others[1]].keys.x.size() == 2, "自動キーが入なら再生位置にキーを足す")
	board.undo_edit()
	await _settle()
	# 拡大率も、帯ごとの保存の値に直して書く。
	board._select_band(background, false)
	board._select_band(0, true)
	board._select_band(1, true)
	await _settle()
	if board._property_rows.has("scale"):
		board._property_rows.scale.input.value_changed.emit(250.0)
		await _settle()
		var a: Dictionary = board.shot.tracks[0].properties
		var b: Dictionary = board.shot.tracks[1].properties
		_check(is_equal_approx(float(a.get("scale", -1)), float(b.get("scale", -2))) and float(a.get("scale", 0)) > 1.0, "拡大率も同じ値 %s %s" % [a.get("scale"), b.get("scale")])
		board.undo_edit()
		await _settle()
	# 音声バッファと普通の音声は混ぜない（音量の単位が違う）。
	board.add_track("audio")
	var sound: Dictionary = board._current()
	board.add_track("audio")
	var buffer: Dictionary = board._current()
	buffer["clear_audio_buffer"] = true
	_check(board._selected_number_targets(buffer, "volume").is_empty(), "選んでいないなら相手なし")
	board._band_selection = {sound.id: true, buffer.id: true}
	_check(board._selected_number_targets(buffer, "volume").is_empty() and board._selected_number_targets(sound, "volume").is_empty(), "音声バッファと普通の音声は互いに書かない")
	# 区間の端（始まり・終わり）も、区間のある選んだ帯にまとめて書く。
	board._select_band(background, false)
	board._select_band(2, true)
	board._select_band(0, true)
	board._select_band(1, true)
	for i in 3:
		var t: Dictionary = board.shot.tracks[i]
		t["keys"] = {"x": [[0.0, 10.0 * i, "linear"], [float(t.end) - float(t.start), 100.0 + i, "linear"]]}
	board.shot.tracks[2].keys.x = [[0.0, 5.0, "linear"]]
	board._changed("試験の準備：区間を置く")
	board.seek(0.4)
	board._rebuild()
	await _settle()
	var now: int = board.shot.tracks.find(board._current())
	var mate := 1 if now == 0 else 0
	if now == 2:
		_check(false, "区間のある帯が今の帯になる準備")
	var ready: Dictionary = board.shot.duplicate(true)
	var end_field: Control = board._property_rows.x.input.pair.get_child(1)
	end_field.value_changed.emit(555.0)
	await _settle()
	var mine: float = float(board.shot.tracks[now].keys.x[1][1])
	_check(is_equal_approx(float(board.shot.tracks[mate].keys.x[1][1]), mine) and float(board.shot.tracks[mate].keys.x[0][1]) == 10.0 * mate,
		"終わりの値だけがそろう %s" % [board.shot.tracks[mate].keys.x])
	_check(board.shot.tracks[2].keys.x == [[0.0, 5.0, "linear"]] and board._track_status.text.contains("区間が無い"), "区間の無い帯は変えずに知らせる")
	board.undo_edit()
	_check(board.shot == ready, "区間の一括も一度で戻る")
	await _settle()
	# 1本だけ選んでいるときは今までどおり今の帯だけ。
	board._select_band(0, false)
	await _settle()
	var single: Dictionary = board.shot.duplicate(true)
	board._property_rows.x.input.value_changed.emit(400.0)
	await _settle()
	var changed := 0
	for i in board.shot.tracks.size():
		if board.shot.tracks[i] != single.tracks[i]:
			changed += 1
	_check(changed == 1, "1本だけのときは今の帯だけ（%d 本）" % changed)
	print("設定欄の一括変更 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
