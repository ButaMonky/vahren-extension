# #1650 の矩形切り抜きの独立対照。描画先の接続・実画素は別の実行で検査する。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const FigureRenderer := preload("res://scripts/strategy/cutscene_figure.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const MARK := "_preview_rectangular_clip"
const PATH := "res://scripts/strategy/cutscene_preview_rectangular_clip.gd"
const FOUR := ["filter_07_01", "filter_07_02", "filter_07_03", "filter_07_04"]
const EXAMPLE := Vector4(3, 5, 4, 2)
const SHAPE_CUT := Vector4(0, 0, 4, 0)
const SHAPE_POINTS: Array[Vector2] = [Vector2(868, 530), Vector2(900, 530), Vector2(1054, 446)]
var engine: Script

var hits := 0
var misses := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		hits += 1
	else:
		misses += 1
		print("失敗: ", label)


func _effect(edges: Vector4) -> Dictionary:
	var properties := {}
	for i in range(4):
		properties[FOUR[i]] = edges[i]
	return {"kind":"effect_band", "filter_name":"クリッピング", "enabled":true,
		"filter_options":{"中心の位置を変更":false}, "properties":properties}


func _check_values() -> void:
	var item := _effect(EXAMPLE)
	_check(engine.enabled_edges([item]) == EXAMPLE, "上下左右の順")
	_check(engine.enabled_edges([_effect(Vector4.ZERO)]) == Vector4.ZERO, "既定値")
	_check(engine.enabled_edges([]) == Vector4.ZERO, "効果なし")
	_check(engine.enabled_edges([item, item]) == Vector4.ZERO, "複数は対象外")
	for label: String in ["無効", "独立の帯", "斜め", "中心変更", "中心設定なし", "不正値", "小数",
			"文字", "非有限", "値欠落", "範囲外", "辞書なし"]:
		var other := item.duplicate(true)
		match label:
			"無効": other.enabled = false
			"独立の帯": other.kind = "filter_object"
			"斜め": other.filter_name = "斜めクリッピング"
			"中心変更": other.filter_options["中心の位置を変更"] = true
			"中心設定なし": other.erase("filter_options")
			"不正値": other.properties[FOUR[1]] = -1.0
			"小数": other.properties[FOUR[2]] = 1.25
			"文字": other.properties[FOUR[1]] = "5"
			"非有限": other.properties[FOUR[3]] = INF
			"値欠落": other.properties.erase(FOUR[0])
			"範囲外": other.properties[FOUR[0]] = 4001
			"辞書なし": other.properties = []
		_check(engine.enabled_edges([other]) == Vector4.ZERO, label+" は描画へ渡さない")
	_check(item == _effect(EXAMPLE), "元データ不変")


func _check_geometry() -> void:
	var source := Rect2(17, 31, 20, 16)
	var drawing := Rect2(-10, -16, 20, 16)
	var kept: Dictionary = engine.slice(source, drawing, EXAMPLE)
	_check(kept.get("source") == Rect2(21, 34, 14, 8), "アトラスのオフセットと四辺")
	_check(kept.get("destination") == Rect2(-6, -13, 14, 8), "元の足元と配置")
	_check(engine.slice(source, drawing, Vector4.ZERO) == {"source":source, "destination":drawing}, "0辺は恒等")
	for edges: Vector4 in [Vector4(16,0,0,0),Vector4(0,0,19,1),Vector4(9,8,0,0),
			Vector4(0,0,-1,2),Vector4(2,INF,0,0)]:
		_check(engine.slice(source,drawing,edges).is_empty(), "全消しまたは不正 " + str(edges))
	_check(engine.slice(Rect2(), drawing, EXAMPLE).is_empty(), "寸法のない元を拒否")
	_check(engine.slice(source, Rect2(), EXAMPLE).is_empty(), "寸法のない描画先を拒否")
	for size_px: Vector2 in [Vector2(20,16),Vector2(21,17),Vector2(19,9)]:
		for foot: Vector2 in [size_px*0.5,size_px*Vector2(0.5,1.0)]:
			for scale_xy: Vector2 in [Vector2.ONE,Vector2(2.0,1.5)]:
				var src := Rect2(Vector2(17,31),size_px)
				var dest := Rect2(-foot*scale_xy, size_px*scale_xy)
				var kept_src := Rect2(src.position+Vector2(4,3),size_px-Vector2(6,8))
				var piece: Dictionary = engine.slice(src,dest,EXAMPLE)
				_check(piece.get("source") == kept_src, "アトラスを外れない")
				var draw_box: Rect2 = piece.get("destination", Rect2())
				var rotate := Transform2D(PI/2, Vector2(9,2))
				_check((rotate*draw_box.position).is_equal_approx(rotate*((Vector2(4,3)-foot)*scale_xy)),
					"非対称の切断後も回転する元の支点を変えない")
				_check(draw_box.size.is_equal_approx(kept_src.size*scale_xy), "切っても残りを伸ばさない")


# Windowsの入力を使わず、PNG取込と既存の付加エフェクトの操作入口を同じ順で通す。
func _editor_baseline(wired: bool) -> void:
	var work := Workbench.new()
	root.add_child(work)
	var sample := Image.create_empty(20, 16, false, Image.FORMAT_RGBA8)
	sample.fill(Color8(175, 69, 139, 128))
	sample.fill_rect(Rect2i(7, 7, 3, 3), Color(0, 0, 0, 0))
	var file := "user://rectangular-clip-independent.png"
	_check(sample.save_png(file) == OK, "半透明と穴のある私的PNG")
	work.edit_shot({"duration": 2.0, "layer_order": "free", "tracks": []})
	work._import_dropped_media(PackedStringArray([ProjectSettings.globalize_path(file)]))
	await process_frame
	await process_frame
	var track: Dictionary = work._current()
	_check(track.get("kind") == "portrait", "通常PNGドロップは背景でなく静止立ち絵")
	if track.get("kind") != "portrait":
		work.free()
		return
	var id: String = track.id
	work.seek(1.0)
	var original: Dictionary = work._canvas._pose.portraits[0].pose.duplicate(true)
	Attached.append(work, track, "クリッピング")
	await process_frame
	await process_frame
	var top := work._fields.find_child("StoryPropertyValue_attached_0_" + FOUR[0], true, false) as SpinBox
	_check(top != null, "既存の上の数値欄")
	if top == null:
		work.free()
		return
	_check(top.min_value == 0.0 and top.max_value == 4000.0 and top.step == 1.0 and top.value == 0.0,
		"以前と同じ既定と範囲")
	_check(work._current().attached_effects.size() == 1, "既存付加経路に一個だけ追加")
	top.value = 3.0
	await process_frame
	await process_frame
	var current: Dictionary = work._current()
	_check(current.id == id and current.attached_effects[0].properties[FOUR[0]] == 3.0,
		"値は帯に登録され、対象を入れ替えない")
	var current_pose: Dictionary = work._canvas._pose.portraits[0].pose.duplicate(true)
	if wired:
		_check(current_pose.get(MARK, Vector4.ZERO) == Vector4(3, 0, 0, 0), "停止中の欄変更を追加入力なしで反映する")
		current_pose.erase(MARK)
	else:
		_check(not current_pose.has(MARK), "未接続の前段階では切り抜きなし")
	_check(current_pose == original, "元の位置、RGB、既存不透明度は維持")
	_check(work.time == 1.0 and work._canvas.seconds == 1.0 and not work._playing,
		"値の変更でシークや再生を発生させない")
	if wired:
		_check(work.undo_edit(), "既存のUndo")
		await process_frame
		_check(not work._canvas._pose.portraits[0].pose.has(MARK), "Undo角度は元のまま切り抜きだけを解除")
		_check(work.redo_edit(), "既存のRedo")
		await process_frame
		_check(work._canvas._pose.portraits[0].pose.get(MARK, Vector4.ZERO) == Vector4(3, 0, 0, 0),
			"Redoで切り抜きを元に戻す")
		var base: Dictionary = work.shot.duplicate(true)
		var next := base.duplicate(true)
		next.tracks[0].attached_effects[0].filter_options["中心の位置を変更"] = true
		work._canvas.present(next)
		work._canvas.seek(1.0)
		_check(not work._canvas._pose.portraits[0].pose.has(MARK), "中心変更ONは描画対象外")
		next.tracks[0].attached_effects[0] = _effect(Vector4.ZERO)
		work._canvas.present(next)
		work._canvas.seek(1.0)
		_check(not work._canvas._pose.portraits[0].pose.has(MARK), "上下左右が0は従来どおり")
		next.tracks[0].attached_effects[0] = _effect(Vector4(3, 0, -1, 0))
		work._canvas.present(next)
		work._canvas.seek(1.0)
		_check(not work._canvas._pose.portraits[0].pose.has(MARK), "正規モデルから外れた負値は描画しない")
	work.free()
	await process_frame
	await process_frame


func _figure_track() -> Dictionary:
	return {"id": "test_shape", "kind": "frame_clip", "layer": 1, "start": 0.0, "end": 2.0,
		"figure": {"type": "四角形", "rounded": true}, "properties": {"x": 960.0, "y": 540.0,
		"scale": 2.0, "opacity": 0.5, "figure_size": 96.0, "figure_line": 4000.0, "color": "af458b80"}}


# 左だけを削る図形ケースでは、右上の透明画素が切り抜き後の範囲内に残る。
func _check_rounded_fixture() -> void:
	var size := Vector2(96, 96)
	var source := Rect2(Vector2.ZERO, size)
	var destination := Rect2(Vector2(864, 444), size * 2.0)
	var remaining: Dictionary = engine.slice(source, destination, SHAPE_CUT)
	var retained: Rect2 = remaining.get("destination", Rect2())
	_check(not retained.has_point(SHAPE_POINTS[0]) and retained.has_point(SHAPE_POINTS[1])
		and retained.has_point(SHAPE_POINTS[2]), "角丸の対照点は切り抜き後の表示領域に残る")
	var outline := FigureRenderer._outline("四角形", size, true)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96"><path fill="#af458b" fill-opacity="0.501961" d="%s"/></svg>' % outline
	var image := Image.new()
	_check(image.load_svg_from_string(svg) == OK, "既存輪郭の検査画像を作る")
	if image.is_empty():
		return
	var known_alpha: Array[int] = []
	for point: Vector2 in SHAPE_POINTS:
		known_alpha.append(image.get_pixelv(Vector2i((point - destination.position) / 2.0)).a8)
	_check(known_alpha == [128, 128, 0], "切る所と残る辺の元α128、残る角丸の元α0")
	print("RECT_CLIP_ROUNDED_SOURCE alpha=", known_alpha, " retains_corner=", retained.has_point(SHAPE_POINTS[2]))


func _figure_and_idle() -> void:
	var target := _figure_track()
	target.attached_effects = [_effect(EXAMPLE)]
	var document := {"duration": 2.0, "layer_order": "free", "tracks": [target]}
	var work := Workbench.new()
	root.add_child(work)
	work.edit_shot(document)
	work.seek(1.0)
	var canvas: Control = work._canvas
	await process_frame
	await process_frame
	var samples: Array = canvas._pose.get("portraits", [])
	_check(samples.size() == 1, "通常図形が構成される")
	if samples.size() == 1:
		_check(samples[0].get("pose", {}).get(MARK, Vector4.ZERO) == EXAMPLE, "角丸を持つ通常図形の切り抜き")
		_check(target.attached_effects == [_effect(EXAMPLE)] and not target.properties.has(MARK), "保存する姿勢は不変")
		var changes := 0
		var children := canvas.get_child_count()
		for i in range(350):
			var frame: Dictionary = canvas._sample_frame(canvas.shot, 1.0, [], [], false, true)
			changes += int(canvas._apply_frame(frame, canvas._composition_resolution(frame.count)))
		_check(changes == 0 and canvas.get_child_count() == children, "停止が続く限り再描画や子の追加なし")
		print("RECT_CLIP_IDLE requests=350 updates=", changes, " children=", canvas.get_child_count())
	samples = []
	work.queue_free()
	await process_frame
	await process_frame


func _capture(c: Control, surface: SubViewport, document: Dictionary, samples: Array[Vector2]) -> Array:
	c.present(document)
	c.seek(1.0)
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	var raw := surface.get_texture().get_image()
	if raw == null or raw.is_empty():
		return []
	var view: Transform2D = c._stage_view()
	var colors: Array[Color] = []
	for at: Vector2 in samples:
		colors.append(raw.get_pixelv(Vector2i((view * at).round())))
	return [colors, surface.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)]


# 不透明下地を外した専用下見を使用。暗さではなく実際の元α・切り抜き・描画回数を比較する。
func _draw_pair(probe: Script, track: Dictionary, samples: Array[Vector2], shape: bool) -> void:
	var before := {"duration": 2.0, "layer_order": "free", "tracks": [track]}
	var after := before.duplicate(true)
	after.tracks[0].attached_effects = [_effect(SHAPE_CUT if shape else EXAMPLE)]
	var gone := before.duplicate(true)
	gone.tracks[0].attached_effects = [_effect(Vector4(4000, 0, 0, 0))]
	var blank := {"duration": 2.0, "layer_order": "free", "tracks": []}
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		var surface := SubViewport.new()
		surface.size = extent
		surface.transparent_bg = true
		surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(surface)
		var canvas: Control = probe.new()
		surface.add_child(canvas)
		canvas.size = Vector2(extent)
		var fixed := await _capture(canvas, surface, blank, samples)
		var raw := await _capture(canvas, surface, before, samples)
		var clipped := await _capture(canvas, surface, after, samples)
		var empty := await _capture(canvas, surface, gone, samples)
		var label := ("図形 " if shape else "PNG ") + str(extent)
		var snapshots := not fixed.is_empty() and not raw.is_empty() and not clipped.is_empty() and not empty.is_empty()
		_check(snapshots, label + " 空基準・元・切り抜き・全消しの描画取得")
		if snapshots:
			var full: Array[Color] = raw[0]
			var cut: Array[Color] = clipped[0]
			var blank_rgba: Array[Color] = fixed[0]
			var gone_rgba: Array[Color] = empty[0]
			_check(blank_rgba.all(func(c: Color) -> bool: return c.a8 == 0), label + " 空基準は透明")
			_check(full[0].a8 >= 60 and cut[0].a8 == 0, label + " 削った左辺は透明")
			_check(full[1].a8 >= 60 and full[1] == cut[1], label + " 残る画素はRGBA不変")
			_check(full[2].a8 == 0 and cut[2].a8 == 0, label + " 残る領域内の元の穴または角丸は透明")
			if not shape:
				var side_labels := ["右", "上", "下"]
				for i: int in range(3, 6):
					_check(full[i].a8 >= 60 and cut[i].a8 == 0, label + " 削った" + side_labels[i - 3] + "辺は透明")
			_check(gone_rgba == blank_rgba, label + " 全消しは空基準と同じRGBA")
			_check(raw[1] == fixed[1]+1 and clipped[1] == fixed[1]+1 and empty[1] == fixed[1],
				label + " 空基準に対し元と切り抜き各1命令、全消し0命令")
			print("RECT_CLIP_DRAW ", label, " alpha=", full.map(func(c: Color) -> int: return c.a8),
				" => ", cut.map(func(c: Color) -> int: return c.a8), " calls=", [raw[1], clipped[1], empty[1]], " blank=", fixed[1])
		surface.free()
		await process_frame


func _pixels() -> void:
	# GPU試験だけで使い、モデルの検査には別のCanvasを読み込まない。
	var probe := GDScript.new()
	probe.source_code = 'extends "res://scripts/strategy/cutscene_preview_canvas.gd"\n' \
		+ 'func draws_opaque_backdrop() -> bool:\n\treturn false\n'
	var status := probe.reload()
	_check(status == OK, "透明な内部描画面の試験用Canvasを読み込む")
	if status != OK:
		return
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	var file := "user://rectangular-clip-private-render.png"
	var img := Image.create_empty(20, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color8(175, 69, 139, 128))
	img.fill_rect(Rect2i(7, 7, 3, 3), Color(0, 0, 0, 0))
	_check(img.save_png(file) == OK, "透過と穴のある画像を個別に用意")
	var portrait := {"id": "test_png", "kind": "portrait", "source": file, "layer": 1, "start": 0.0, "end": 2.0,
		"properties": {"x": 960.0, "y": 540.0, "scale": 6.0, "opacity": 0.5}}
	await _draw_pair(probe, portrait, [Vector2(912, 471), Vector2(939, 471), Vector2(951, 495),
		Vector2(1017, 471), Vector2(939, 453), Vector2(939, 525)], false)
	await _draw_pair(probe, _figure_track(), SHAPE_POINTS, true)


func _run() -> void:
	_check(ResourceLoader.exists(PATH), "切り抜き補助関数がある")
	if misses == 0:
		engine = load(PATH)
		_check(engine != null, "補助関数を読み込める")
		if engine != null:
			_check_values()
			_check_geometry()
	var args := OS.get_cmdline_user_args()
	var wired := "--editor-wired" in args
	if "--editor-baseline" in args or wired:
		await _editor_baseline(wired)
	if "--figures" in args:
		_check_rounded_fixture()
		await _figure_and_idle()
	if "--pixels" in args:
		if DisplayServer.get_name() == "headless":
			print("RECT_CLIP_INSUFFICIENT_RENDERER")
			quit(2)
			return
		await _pixels()
	await process_frame
	print("RECT_CLIP_HELPER_SUMMARY pass=",hits," fail=",misses)
	quit(int(misses > 0))
