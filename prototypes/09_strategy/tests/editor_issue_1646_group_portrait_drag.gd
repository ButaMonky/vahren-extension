# #1646 比較9：立ち絵を実際のガイドで動かし、表示座標・書き戻し・履歴・対象範囲を分けて確かめる。
extends "res://tests/editor_cutscene_object_guide.gd"

const ProbeGuide := preload("res://scripts/strategy/cutscene_object_guide.gd")
const PROBE_ID := "comparison9_portrait_extra"
const SOURCE := "comparison9-extra-memory.png"

var _probe_texture: ImageTexture


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1366, 768)
	root.content_scale_size = Vector2i(1366, 768)
	var im := Image.create_empty(180, 180, false, Image.FORMAT_RGBA8)
	im.fill(Color.CORAL)
	_probe_texture = ImageTexture.create_from_image(im)
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work._show_aux_bars(true)
	_guide = _work._object_guide
	await _case("親なし", false, 0, false, 50, Vector2(40, 0), PLAYHEAD, true)
	await _case("親Xゼロ", true, 0, true, 100, Vector2(40, 0), PLAYHEAD, true)
	for offset: int in [40, -40]:
		for keyed: bool in [false, true]:
			for zoom: int in [50, 100]:
				await _case("単発・同値対照", true, offset, keyed, zoom, Vector2(offset, 0), PLAYHEAD, true)
	for offset: int in [100, -100]:
		for keyed: bool in [false, true]:
			for zoom: int in [50, 100]:
				await _case("連続移動", true, offset, keyed, zoom, Vector2(40 * signi(offset), 0), PLAYHEAD, false)
	for offset: int in [100, -100]:
		for keyed: bool in [false, true]:
			await _case("縦のみ", true, offset, keyed, 50 if keyed else 100, Vector2(0, 40 * signi(offset)), PLAYHEAD, false)
	await _case("現在キー前", true, 40, true, 50, Vector2(40, 0), PLAYHEAD - 1.0 / 60.0, true)
	await _case("現在キー後", true, -40, true, 100, Vector2(-40, 0), PLAYHEAD + 1.0 / 60.0, true)
	await _case("自動キー新設は既存どおり", true, 40, true, 50, Vector2(40, 0), PLAYHEAD + 0.017, true, "auto-key")
	await _case("段なし旧作品と非表示", true, 40, true, 50, Vector2(40, 0), PLAYHEAD, true, "legacy-hidden")
	await _case("押下から始動の間に時刻だけ変わる", true, 40, false, 50, Vector2(40, 0), PLAYHEAD, true, "seek-before-motion")
	await _case("別窓は既存どおり", true, -40, false, 50, Vector2(-40, 0), PLAYHEAD, true, "detached")
	await _case("link-off", true, 100, true, 50, Vector2(40, 0), PLAYHEAD, true, "link-off")
	await _case("時間外の親", true, -100, false, 100, Vector2(-40, 0), PLAYHEAD, false, "time-out")
	await _case("斜め", true, 100, true, 50, Vector2(40, 20), PLAYHEAD, false)
	_work.free()
	await process_frame
	print("比較9 立ち絵ドラッグ 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))


# 確定したタイムライン時刻で、実際の表示側と、新規に評価したポーズを別々に観測する。
func _coordinates(frames: Array) -> Vector2:
	for frame: Dictionary in frames:
		if frame.id == PROBE_ID:
			return Vector2(frame.pose.x, frame.pose.y)
	return Vector2.INF


# 1つ目の移動イベントが最終位置に来る。置き換え前の無変更判定と偶然同値になる入力を落とさないか見る。
func _viewport_click(view: Viewport, at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	view.push_input(e, true)


func _one_event_drag(first: Vector2, last: Vector2, after_press := Callable()) -> void:
	var snap: bool = _guide.get("snap_enabled")
	_guide.set("snap_enabled", false)
	var start := _screen(first)
	var end := _screen(last)
	var view := _guide.get_viewport()
	_viewport_click(view, start, true)
	if after_press.is_valid():
		after_press.call()
	var event := InputEventMouseMotion.new()
	event.position = end
	event.global_position = end
	event.relative = end - start
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	view.push_input(event, true)
	_viewport_click(view, end, false)
	_guide.set("snap_enabled", snap)


func _local_xy(track: Dictionary, keyed: bool, key_index := 1) -> Vector2:
	return Vector2(float(track.keys.x[key_index][1]) if keyed else float(track.properties.x), float(track.properties.y))


# 軸毎に変えてよい正確な保存位置を限定し、その他の作品データは丸ごと対照にする。
func _patch_only(before: Dictionary, target: int, keyed: bool, displacement: Vector2, xy: Vector2) -> Dictionary:
	var expected := before.duplicate(true)
	var member: Dictionary = expected.tracks[target]
	if not is_zero_approx(displacement.x):
		if keyed:
			member.keys.x[1][1] = xy.x
		else:
			member.properties.x = xy.x
	if not is_zero_approx(displacement.y):
		member.properties.y = xy.y
	return expected


func _case(label: String, grouped: bool, offset: int, keyed: bool, percent: int, delta: Vector2, requested_at: float, single: bool, exclusion := "") -> void:
	# 一枚絵の立ち絵は X・Y が絵の中央。足元を前と同じ y=640 に置くため、絵の高さ180×拡大率1÷2 だけ上げる。
	var band := {"id": PROBE_ID, "kind":"portrait", "layer":2, "start":0.0, "end":4.0,
		"source":SOURCE, "properties":{"x":960.0, "y":640.0 - 180.0 * 0.5, "scale":1.0}}
	if keyed:
		band.keys = {"x":[[0.0,900.0,"linear"],[1.25,960.0,"linear"],[2.5,1020.0,"linear"]]}
	if exclusion == "link-off":
		band.heading = {"link":false}
	var tracks: Array = []
	if grouped:
		tracks.append({"id":"parent_group", "kind":"group_control", "layer":1,
			"start":0.0, "end":0.75 if exclusion == "time-out" else 4.0,
			"properties":{"x":float(offset), "layers":1.0}})
	if exclusion == "legacy-hidden":
		tracks[0].erase("layer")
		tracks[0].properties.layers = 2.0
		band.erase("layer")
		tracks.append({"id":"hidden_intermediate", "kind":"text", "start":0.0, "end":4.0, "text":"非表示"})
	tracks.append(band)
	_shot = {"duration":4.0, "layer_order":"free", "tracks":tracks,
		"markers":[{"name":"合図", "time":1.8}, {"name":"クリック待ち", "time":2.6, "kind":"stop", "preview_wait":1.0}]}
	_work.edit_shot(_shot)
	if exclusion == "legacy-hidden":
		_work._preview_hidden_ids["hidden_intermediate"] = true
		_work._refresh_track_preview()
	if exclusion == "detached":
		_work._panel_layout._detach("preview")
		await process_frame
		_guide.get_window().size = Vector2i(1060, 680)
		await process_frame
	var target := _index(PROBE_ID)
	_work.select_track(target)
	_work.seek(requested_at)
	_work._set_preview_percent(percent)
	var auto_key := exclusion == "auto-key"
	_work._object_auto_key = auto_key
	await process_frame
	await process_frame
	_work._canvas._textures[SOURCE] = _probe_texture
	_work._sync_object_guide(_work._current())
	await process_frame
	var guide := _guide as ProbeGuide
	var shown := _item(PROBE_ID)
	var tag := "%s:%d:%s:%d" % [label, offset, "key" if keyed else "fixed", percent]
	if not _check(guide != null and guide.visible and shown.has("quad") and _selected_id() == PROBE_ID
			and _work._canvas.editor_percent == percent and _work._object_auto_key == auto_key
			and (_guide.get_viewport() != _work.get_viewport()) == (exclusion == "detached"),
			tag + " 編集画面、選択、手動キーが有効"):
		return
	# 絵の中央は中心座標の点（回転のアンカー）なので、本体は中央から真下へ外した絵の上をつかむ。
	# 親のない一枚だけの選択では XYZ回転の円（画面で半径16px）が当たるので、50%表示でも円の外になるよう絵の高さの35%だけ外す。
	var start: Vector2 = _center(shown) + (shown.quad[3] - shown.quad[0]) * 0.35
	if not _check(guide._anchor_at(start).is_empty() and guide.hit_test(start) == PackedStringArray([PROBE_ID]),
			tag + " アンカー外の立ち絵に実際に当たる"):
		return
	var basis: Transform2D = shown.world
	var stretch := _guide.get_viewport().get_stretch_transform().x.length()
	var raw_at: float = _work.time
	# AviUtl2 2.1.21a の実機と同じく、本体のドラッグはすべてのキーに同じ量を足す（中間点は増やさない）。
	var key_index := 1
	var saved_before := _local_xy(_shot.tracks[target], keyed, key_index)
	var shown_before := _coordinates(_work._canvas._pose.portraits)
	var sample_before := _coordinates(Cuts.sample(_shot, raw_at).portraits)
	var direct_before := _coordinates(Cuts.sample({"duration":4.0, "layer_order":"free", "tracks":[band]}, raw_at).portraits)
	var is_blocked := false
	var active_offset := 0 if exclusion in ["link-off", "time-out"] else offset
	var preserve_legacy := exclusion in ["auto-key", "legacy-hidden", "detached", "seek-before-motion"]
	var edit_at := raw_at + 1.0 / 60.0 if exclusion == "seek-before-motion" else raw_at
	var equal_front: bool = shown_before.is_equal_approx(sample_before) and shown.position.is_equal_approx(sample_before)
	if not _check(is_equal_approx(basis.x.x * stretch, float(percent) / 100.0)
			and is_equal_approx(raw_at, requested_at) and equal_front and
			shown_before.is_equal_approx(direct_before + Vector2(active_offset, 0)),
			tag + " 下見とガイド、倍率、キー時刻が一致"):
		return
	var portrait_frame: Dictionary = {}
	for item: Dictionary in _work._canvas._pose.portraits:
		if item.id == PROBE_ID:
			portrait_frame = item
			break
	if not _check(not portrait_frame.is_empty() and not portrait_frame.has("figure")
			and portrait_frame.track.get("attached_effects", []).is_empty()
			and not portrait_frame.pose.has("_preview_tint"), tag + " 図形・付加効果・下見の着色なし"):
		return
	var before := _shot.duplicate(true)
	var before_hist := _history()
	var before_dirty := _work.is_edit_dirty()
	var actual_input := basis.basis_xform(delta)
	var pressed: Array[bool] = []
	var delivered_motion: Array[Vector2] = []
	var proposals: Array[Vector2] = []
	var mark_click := func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			pressed.append(event.pressed)
		elif event is InputEventMouseMotion and bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			delivered_motion.append(event.relative)
	# 今のコマが中間点ちょうどのときは、本体と同じ所に重なった区間の枠をつかむ（AviUtl2 の解析：
	# 同じ印どうしは番号の小さい中間点の枠が勝つ）。そのときはその中間点の X と、Y の値だけを動かす。
	var grabbed_sections: Array[float] = []
	var mark_values := func(changes: Array[Dictionary]):
		for item: Dictionary in changes:
			if item.id != PROBE_ID:
				continue
			if item.has("section_time"):
				grabbed_sections.append(float(item.section_time))
				proposals.append(shown_before + Vector2(float(item.shift.x), float(item.shift.y)))
			elif item.values.has("x") and item.values.has("y"):
				proposals.append(Vector2(item.values.x, item.values.y))
	guide.gui_input.connect(mark_click)
	guide.values_changed.connect(mark_values)
	if single:
		var after_press := Callable()
		if exclusion == "seek-before-motion":
			after_press = func():
				_work.seek(edit_at)
				_check(_work.time == edit_at and shown_before.is_equal_approx(_coordinates(_work._canvas._pose.portraits)),
					tag + " 押下後のシークで位置は変えない")
		_one_event_drag(start, start + actual_input, after_press)
	else:
		_move_drag(start, start + actual_input)
	guide.gui_input.disconnect(mark_click)
	guide.values_changed.disconnect(mark_values)
	print("INPUT_TRACE ", tag, " buttons=", pressed, " motions=", delivered_motion.size(), " proposals=", proposals.size())
	# 解放時にも同じ終点で _drag_to が呼ばれる。
	if not _check(pressed == [true, false] and delivered_motion.size() == (1 if single else 3)
			and proposals.size() == (2 if single else 4),
			tag + " 押下・移動・解放と通知を実入力経路で確認"):
		return
	var proposed: Vector2 = proposals.back()
	_check(proposed.is_equal_approx(shown_before + delta), tag + " ガイドが表示座標を通知する")
	var track: Dictionary = _shot.tracks[target]
	var saved_after := _local_xy(track, keyed, key_index)
	if keyed and not _check(track.keys.x.size() == 3, tag + " キー（中間点）は増やさない"):
		return
	var shown_after := _coordinates(_work._canvas._pose.portraits)
	var sample_after := _coordinates(Cuts.sample(_shot, edit_at).portraits)
	var expected_saved := saved_before if is_blocked else saved_before + delta
	var expected_delta := Vector2.ZERO if is_blocked else delta
	# 限定外は動きを改善したかではなく、既存の保存値と移動量を保つかの対照。
	if preserve_legacy and not keyed:
		expected_saved.x = proposed.x
		expected_delta.x = proposed.x + active_offset - shown_before.x
	var expected_keyed_model := {}
	if keyed:
		# キーの値は押した時点の値に動かした量を足すので、親の移動の有無に関わらず同じ。
		expected_keyed_model = _patch_only(before, target, false, Vector2(0, delta.y), saved_before + delta)
		if not grabbed_sections.is_empty():
			_check(grabbed_sections.all(func(at: float) -> bool: return is_equal_approx(at, float(band.keys.x[key_index][0]))),
				tag + " 中間点ちょうどのコマでは、その中間点の枠をつかむ")
			expected_keyed_model = _patch_only(before, target, true, delta, saved_before + delta)
		elif not is_zero_approx(delta.x):
			for key: Array in expected_keyed_model.tracks[target].keys.x:
				key[1] = snappedf(float(key[1]) + delta.x, 0.001)
		expected_delta = _coordinates(Cuts.sample(expected_keyed_model, edit_at).portraits) - shown_before
	var coincident_x := not is_zero_approx(delta.x) and is_equal_approx(expected_saved.x, shown_before.x) and not is_blocked
	print("EXTRA_CASE ", tag, " time=", raw_at, " raw_before=", saved_before, " stage_before=", shown_before,
		" input_px=", actual_input * stretch, " proposed=", proposed, " raw_after=", saved_after,
		" stage_after=", shown_after, " stage_delta=", shown_after - shown_before,
		" wanted_raw=", expected_saved, " wanted_stage_delta=", expected_delta, " same_boundary_x=", coincident_x,
		" history_delta=", _history() - before_hist)
	_check(shown_after.is_equal_approx(sample_after), tag + " 下見と独立した再サンプルが一致")
	_check(saved_after.is_equal_approx(expected_saved), tag + " 作品に保存した元の座標")
	_check((shown_after - shown_before).is_equal_approx(expected_delta), tag + " 下見上の正しい移動量")
	_check(_work.time == edit_at and _selected_id() == PROBE_ID, tag + " 編集開始後の時刻と選択を維持")
	if is_blocked:
		_check(_shot == before and _history() == before_hist and _work.is_edit_dirty() == before_dirty,
			tag + " 隣接キー、履歴、変更フラグを変更しない")
	else:
		var only_actual: Dictionary
		if keyed:
			only_actual = expected_keyed_model
		else:
			only_actual = _patch_only(before, target, keyed, delta, saved_after)
		_check(_shot == only_actual, tag + " 指定した軸とキー以外は作品を変えない")
		var edited := _history() == before_hist + 1 and _work.is_edit_dirty()
		var can_undo := _work.undo_edit()
		var undone_pose := _coordinates(Cuts.sample(_work.shot, edit_at).portraits)
		_check(edited and can_undo and _history() == before_hist and _work.shot == before
			and _work.time == edit_at and _selected_id() == PROBE_ID and _work.is_edit_dirty() == before_dirty
			and undone_pose.is_equal_approx(shown_before),
			tag + " 1回のUndoで作品、下見、選択、時刻、変更フラグを復元")
	if exclusion == "detached":
		_work._panel_layout._integrate("preview")
		await process_frame
	elif exclusion == "legacy-hidden":
		_work._preview_hidden_ids.erase("hidden_intermediate")
		_work._refresh_track_preview()
