# 実際の追加メニューから、前段だけを取り込む描画の順序と透明度を検査する。
extends "res://tests/editor_issue_1645_frame_source.gd"

const SharedRender := preload("res://scripts/strategy/cutscene_canvas.gd")
const EditRender := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const PreviewStage := preload("res://scripts/strategy/cutscene_preview_stage.gd")
const RuntimeStoryView := preload("res://scripts/strategy/scenario_event_view.gd")
const Monitor := preload("res://scripts/strategy/cutscene_monitor_panel.gd")

# 透明画素も、入れ子扱いにせず本来のフレームバッファ経路で検査する。
class TransparentRoot extends SharedRender:
	func draws_opaque_backdrop() -> bool:
		return false


const SCENE := """{"duration":2,"layer_order":"free","tracks":[{"id":"before_alpha","kind":"frame_clip","layer":1,"start":0,"end":2,"figure":{"type":"四角形","rounded":false},"properties":{"x":560,"y":540,"scale":1,"figure_size":176,"figure_line":4000,"color":"#e02838ff","opacity":0.5}},{"id":"snapshot","kind":"frame_clip","layer":2,"start":0.25,"end":1.5,"frame_source":{"type":"frame_buffer","keep_alpha":true,"clear_buffer":false},"properties":{"x":1280,"y":540,"scale":1}},{"id":"after_overlap","kind":"frame_clip","layer":3,"start":0,"end":2,"figure":{"type":"四角形","rounded":false},"properties":{"x":880,"y":540,"scale":1,"figure_size":40,"figure_line":4000,"color":"#20e050ff","opacity":1}},{"id":"after_only","kind":"frame_clip","layer":4,"start":0,"end":2,"figure":{"type":"四角形","rounded":false},"properties":{"x":1200,"y":700,"scale":1,"figure_size":80,"figure_line":4000,"color":"#3030e0ff","opacity":1}}]}"""
const STAGE := Vector2(1920.0, 1080.0)
const SRC := Vector2i(560, 540)
const CLONE := Vector2i(928, 540)
const FORE := Vector2i(880, 540)
const BLUE := Vector2i(1200, 700)
const FORBIDDEN := Vector2i(1520, 700)
const NEUTRAL := Vector2i(120, 100)
const INNER_HOLE := Vector2i(1090, 495)
var gates_failed := 0
var controls := 0
var required := 0
var red_failures := 0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var sample_only := args.has("--frame-buffer-sample-only")
	var carrier_only := args.has("--frame-buffer-carrier-only")
	var logical_only := args.has("--frame-buffer-logic-only")
	if OS.get_environment("DOT6_FB_ISOLATED") != "1" or AudioServer.get_driver_name() != "Dummy":
		print("FB_INVALID isolation-or-audio")
		quit(2)
		return
	if args.has("--frame-buffer-guide-only"):
		await _guide_matrix()
		_finish_diag()
		return
	if args.has("--frame-buffer-scope-only"):
		await _check_preview_scope()
		_finish_diag()
		return
	if carrier_only:
		_check_carrier()
		_finish_diag()
		return
	if sample_only:
		var default_doc: Dictionary = JSON.parse_string(SCENE)
		var settings: Dictionary = default_doc.tracks[1].frame_source
		var over := _scene(settings)
		var empty := _scene({}, true)
		if _gate(SharedRender.Cuts.validate(over).is_empty() and SharedRender.Cuts.validate(empty).is_empty(), "sample-only valid schema"):
			var order := _ids(empty, 0.75)
			if _gate(order == ["before_alpha", "after_overlap", "after_only"] and _ids(over, 1.75) == order, "sample-only unchanged control"):
				_check_outcome(_ids(over, 0.75) == ["before_alpha", "snapshot", "after_overlap", "after_only"], "sample-only includes valid active framebuffer")
		_finish_diag()
		return
	if DisplayServer.get_name() == "headless":
		print("FB_INVALID renderer-unavailable")
		quit(2)
		return
	if args.has("--frame-buffer-guide-pixels-only"):
		await _check_guide_draw_partition()
		_finish_diag()
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var historical_failures: int = failed
	await _add_source(2, BUFFER)
	if not _gate(failed == historical_failures and _check_source(BUFFER, 2,
			{"type":"frame_buffer","keep_alpha":true,"clear_buffer":false}), "existing-ui-add"):
		_finish_diag()
		return
	# Transfer actual Inspector state, not just the desired direct dictionary, to three test variants.
	var keep := _option("KeepAlpha")
	var clear := _option("ClearBuffer")
	if not _gate(is_instance_valid(keep) and is_instance_valid(clear), "existing-ui-controls"):
		_finish_diag()
		return
	var values: Array[Dictionary] = []
	values.append(board._current().frame_source.duplicate(true))
	clear.button_pressed = true
	await _settle()
	values.append(board._current().frame_source.duplicate(true))
	keep.button_pressed = false
	await _settle()
	values.append(board._current().frame_source.duplicate(true))
	_gate(values[0] == {"type":"frame_buffer","keep_alpha":true,"clear_buffer":false}
		and values[1] == {"type":"frame_buffer","keep_alpha":true,"clear_buffer":true}
		and values[2] == {"type":"frame_buffer","keep_alpha":false,"clear_buffer":true}, "existing-ui-flags-transferred")
	board.hide()
	var no_buffer := _scene({}, true)
	var keep_over := _scene(values[0])
	var keep_clear := _scene(values[1])
	var unknown_off := _scene(values[2])
	for doc: Dictionary in [no_buffer, keep_over, keep_clear, unknown_off]:
		_gate(SharedRender.Cuts.validate(doc).is_empty(), "scene-validation")
	if gates_failed:
		_finish_diag()
		return
	var base_order := _ids(no_buffer, 0.75)
	_gate(base_order == ["before_alpha", "after_overlap", "after_only"], "other-bands-in-draw-order")
	_gate(_ids(keep_clear, 1.75) == base_order, "inactive-gate-unrelated-order")
	if gates_failed:
		_finish_diag()
		return
	for doc: Dictionary in [keep_over, keep_clear, unknown_off]:
		_check_outcome(_ids(doc, 0.75) == ["before_alpha", "snapshot", "after_overlap", "after_only"], "sample-carries-snapshot-in-order")
	if logical_only:
		_finish_diag()
		return
	for extent: Vector2i in [Vector2i(480, 270), Vector2i(960, 540)]:
		await _draw_suite(EditRender, "editor", extent, no_buffer, keep_over, keep_clear, unknown_off, false)
		if not gates_failed:
			await _draw_suite(SharedRender, "playback", extent, no_buffer, keep_over, keep_clear, unknown_off, false)
		if not gates_failed:
			await _draw_suite(SharedRender, "alpha-probe", extent, no_buffer, keep_over, keep_clear, unknown_off, true)
		if gates_failed:
			break
	_finish_diag()


# 描画のない環境でも、子画面と出力の所有・再利用・破棄は論理検査できる。
func _check_carrier() -> void:
	var doc: Dictionary = JSON.parse_string(SCENE)
	var canvas: Control = SharedRender.new()
	var stage := _mount_preview(root, canvas, Vector2i(480, 270), false)
	canvas.present(doc)
	canvas.seek(0.75)
	var captured := canvas.get("_frame_buffer_surface") as SubViewport
	var original := canvas.get("_frame_buffer_original") as TextureRect
	var shifted := canvas.get("_frame_buffer_copy") as TextureRect
	if _check_carrier_capture(canvas, captured, original, shifted):
		var first_rid := captured.get_viewport_rid()
		canvas.shot.tracks[1].frame_source.clear_buffer = true
		canvas.seek(0.8)
		_check_outcome(canvas.get("_frame_buffer_surface") == captured and captured.get_viewport_rid() == first_rid \
			and not original.visible and shifted.visible, "carrier reuses texture and hides only original on clear")
		canvas.seek(1.75)
		_check_outcome(canvas.get("_frame_buffer_surface") == null and captured.get_parent() == null \
			and original.get_parent() == null and shifted.get_parent() == null, "carrier retired outside range")
		canvas.seek(0.75)
		var reopened := canvas.get("_frame_buffer_surface") as SubViewport
		_check_outcome(reopened != null and reopened != captured, "carrier returns a new isolated surface after seek")
	var settings: Dictionary = doc.tracks[1].frame_source.duplicate(true)
	settings.keep_alpha = false
	canvas.present(_scene(settings))
	canvas.seek(0.75)
	_check_outcome(canvas.get("_frame_buffer_surface") == null, "unimplemented alpha-OFF uses existing ordinary drawing")
	stage.free()


func _check_carrier_capture(canvas: Control, target: SubViewport, original: TextureRect, shifted: TextureRect) -> bool:
	if target == null or original == null or shifted == null:
		_check_outcome(false, "carrier operation creates one target and two output references")
		return false
	var prefix: Control = target.get_child(0)
	var before: Array = prefix._pose.order
	var after: Array = canvas._frame_buffer_draw_pose.order
	_check_outcome(target.transparent_bg and original.texture == shifted.texture and target.size == Vector2i(480, 270)
		and original.visible and shifted.visible and is_equal_approx(shifted.position.x - original.position.x, 80.0),
		"carrier operation creates one target and two output references")
	_check_outcome(before.size() == 1 and before[0].id == "before_alpha" and after.size() == 2
		and after[0].id == "after_overlap" and after[1].id == "after_only", "carrier draws previous content only")
	return true


# 実際の編集・再生の枠だけが動作し、ゲーム・集計は従来面のままと確かめる。
func _check_preview_scope() -> void:
	root.gui_embed_subwindows = true
	var doc: Dictionary = JSON.parse_string(SCENE)
	_check_concurrent_control(doc)
	_gate(SharedRender.Cuts.validate(doc).is_empty(), "valid")
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board._panel_layout._set_open("player", true)
	board.edit_shot(doc.duplicate(true))
	await process_frame
	board.seek(0.75)
	await process_frame
	_gate(board._scene_player.is_visible_in_tree() and is_equal_approx(board._canvas.seconds, 0.75) and is_equal_approx(board._scene_player.surface.seconds, 0.75), "positive actual editor/player both entered")
	_check_outcome(board._canvas.get("_frame_buffer_surface") != null and board._scene_player.surface.get("_frame_buffer_surface") != null, "capture both actual preview roles")
	var story := RuntimeStoryView.new()
	root.add_child(story)
	story._canvas.present(doc.duplicate(true))
	story._canvas.seek(0.75)
	_check_outcome(not story._canvas.editor_backdrop and story._canvas.get("_frame_buffer_surface") == null and _ids_on(story._canvas) == ["before_alpha", "after_overlap", "after_only"], "actual event renderer unaffected")
	story.free()
	var histogram := Monitor.HistogramSurface.new()
	var histogram_passthrough := SubViewport.new()
	histogram_passthrough.size = Vector2i(480, 270)
	histogram.editor_backdrop = true
	histogram.size = Vector2(480, 270)
	histogram_passthrough.add_child(histogram)
	root.add_child(histogram_passthrough)
	histogram.present(doc.duplicate(true))
	histogram.seek(0.75)
	_check_outcome(histogram.get("_frame_buffer_surface") == null and _ids_on(histogram) == ["before_alpha", "after_overlap", "after_only"], "histogram does not opt in via editor backdrop")
	histogram_passthrough.free()
	var transparent := TransparentRoot.new()
	var stage := _mount_preview(root, transparent, Vector2i(480, 270), true)
	transparent.present(doc.duplicate(true))
	transparent.seek(0.75)
	_check_outcome(not transparent.draws_opaque_backdrop() and not transparent._inside_composition and transparent.get("_frame_buffer_surface") != null, "transparent root still captures")
	stage.free()


# 描画しない取込帯は、制御があるときの既存の帯順や切り抜きに参加しない。
func _check_concurrent_control(doc: Dictionary) -> void:
	var grouped := doc.duplicate(true)
	grouped.tracks[0].heading = {"camera":false, "link":false, "light":true, "upper":false}
	grouped.tracks[2].layer = 4
	grouped.tracks[3].layer = 5
	grouped.tracks[1].layer = 3
	grouped.tracks.insert(1, {"id":"group", "kind":"group_control", "layer":2, "start":0.0,
		"end":2.0, "properties":{"x":0.0, "layers":1.0}})
	var without := grouped.duplicate(true)
	without.tracks.remove_at(2)
	var own_problem := SharedRender.Cuts.validate(grouped)
	var control_problem := SharedRender.Cuts.validate(without)
	if _gate(own_problem.is_empty() and control_problem.is_empty(),
			"group and clip control valid: %s // %s" % [own_problem, control_problem]):
		var at := 0.75
		var grouped_pose: Dictionary = SharedRender.Cuts.sample(grouped, at)
		var ordinary_pose: Dictionary = SharedRender.Cuts.sample(without, at)
		_check_outcome(grouped_pose.order == ordinary_pose.order and grouped_pose.get("clip_masks", []) == ordinary_pose.get("clip_masks", []),
			"group/clip existing order without an invisible capture")
		grouped.tracks[1].properties.layers = 2.0
		without.tracks[1].properties.layers = 2.0
		var active := SharedRender.Cuts.sample(grouped, at)
		var control := SharedRender.Cuts.sample(without, at)
		_gate(control.get("clip_masks", []) == [{"masks":["before_alpha"], "targets":["after_overlap"]}],
			"group/clip positive control has a real target")
		_check_outcome(active.order == control.order and active.get("clip_masks", []) == control.get("clip_masks", []),
			"group/clip real target stays unchanged")


# 既存の編集ガイドは元の物だけを選び、取り込んだコピーを別の帯にしない。
func _guide_matrix() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366, 768)
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board._object_guide_mode.button_pressed = true
	var settings := {"type":"frame_buffer", "keep_alpha":true, "clear_buffer":false}
	var original := _scene({}, true)
	var over := _scene(settings)
	settings.clear_buffer = true
	var clear := _scene(settings)
	settings.keep_alpha = false
	var unsupported := _scene(settings)
	var baseline := await _guide_state(original, 0.75)
	if not _gate(baseline.visible and baseline.src == PackedStringArray(["before_alpha"]) and baseline.after == PackedStringArray(["after_overlap"])
			and baseline.clone.is_empty() and baseline.handles, "ordinary real selection positive"):
		print("FB_OBSERVE ordinary ", baseline)
		return
	var next := await _guide_state(over, 0.75)
	_check_outcome(next.src == baseline.src and next.handles, "clear-off preserves visible prefix hit and handles")
	_check_outcome(next.after == baseline.after and next.clone.is_empty(), "clear-off suffix remains hittable; copy is not a band")
	var erased := await _guide_state(clear, 0.75)
	_check_outcome(erased.src.is_empty() and not erased.handles and erased.after == baseline.after and erased.clone.is_empty(),
		"clear-on removes only prefix editing geometry")
	var off := await _guide_state(unsupported, 0.75)
	_check_outcome(off == baseline, "alpha-off fallback keeps all ordinary geometry")
	var expired := await _guide_state(over, 1.75)
	_check_outcome(expired == baseline, "outside buffer band keeps ordinary geometry")
	board.seek(0.75)
	await process_frame
	var rewound := _guide_now()
	_check_outcome(rewound == baseline, "moving backward restores prefix geometry without duplicating it")
	board.select_track(2)
	var view: Transform2D = board._canvas._stage_view()
	_gate(board._current().get("id") == "after_overlap", "suffix is selected before click")
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = view * Vector2(SRC)
		board._object_guide._gui_input(click)
	_check_outcome(board._current().get("id") == "before_alpha", "guide click selects the original band")

func _guide_state(doc: Dictionary, at: float) -> Dictionary:
	board.edit_shot(doc.duplicate(true))
	board.select_track(0)
	board.seek(at)
	await process_frame
	await process_frame
	return _guide_now()

func _guide_now() -> Dictionary:
	var guide := board._object_guide
	var view: Transform2D = board._canvas._stage_view()
	return {"visible":guide.is_visible_in_tree(), "src":guide.hit_test(view * Vector2(SRC)),
		"after":guide.hit_test(view * Vector2(FORE)), "clone":guide.hit_test(view * Vector2(CLONE)),
		"handles":not guide.handle_points("before_alpha").is_empty()}

# 後段が空（通常描画に戻り得る場合）でも、操作枠の前段を二重に描かない。
func _check_guide_draw_partition() -> void:
	var settings := {"type":"frame_buffer", "keep_alpha":true, "clear_buffer":false}
	var ordinary := _scene({}, true)
	var over := _scene(settings)
	settings.clear_buffer = true
	var clear := _scene(settings)
	ordinary.tracks = ordinary.tracks.slice(0, 1)
	over.tracks = over.tracks.slice(0, 2)
	clear.tracks = clear.tracks.slice(0, 2)
	for extent: Vector2i in [Vector2i(480, 270), Vector2i(960, 540)]:
		var view := SubViewport.new()
		view.size = extent
		view.disable_3d = true
		view.transparent_bg = true
		root.add_child(view)
		var canvas := TransparentRoot.new()
		_mount_preview(view, canvas, extent, true)
		var reference := await _rgba(view, canvas, ordinary, 0.75)
		if not _gate(reference != null and not reference.is_empty() and reference.get_size() == extent
				and _alpha(_point(reference, SRC), 0.5) and _alpha(_point(reference, CLONE), 0.0), "guide-pixels ordinary half alpha"):
			view.queue_free()
			return
		var visible := await _rgba(view, canvas, over, 0.75)
		var cleared := await _rgba(view, canvas, clear, 0.75)
		var seed := _point(reference, SRC)
		_check_outcome(_near(_point(visible, SRC), seed) and _near(_point(visible, CLONE), seed),
			"guide geometry is not drawn twice without suffix")
		_check_outcome(_alpha(_point(cleared, SRC), 0.0) and _near(_point(cleared, CLONE), seed),
			"clearing still removes previous visible source without suffix")
		view.queue_free()
		await process_frame


# ピクセル用の子画面にも、実際に両パネルが使う下見枠を取り付ける。
func _mount_preview(owner: Node, canvas: Control, extent: Vector2i, transparent: bool) -> PreviewStage:
	var stage := PreviewStage.new()
	stage.size = Vector2(extent)
	stage.self_modulate.a = 0.0 if transparent else 1.0
	canvas.editor_backdrop = true
	stage.mount(canvas)
	owner.add_child(stage)
	stage.sync_clip()
	return stage


func _ids_on(canvas: Control) -> Array:
	return canvas._pose.order.map(func(item: Dictionary) -> String: return String(item.id))


func _scene(settings: Dictionary, omit := false) -> Dictionary:
	var shot: Dictionary = JSON.parse_string(SCENE)
	if omit:
		shot.tracks.remove_at(1)
	else:
		shot.tracks[1].frame_source = settings.duplicate(true)
	return shot


func _ids(shot: Dictionary, at: float) -> Array:
	var order: Array = SharedRender.Cuts.sample(shot, at).order
	return order.map(func(item: Dictionary) -> String: return String(item.id))


func _rgba(view: SubViewport, canvas: Control, doc: Dictionary, at: float) -> Image:
	canvas.present(doc.duplicate(true))
	canvas.seek(at)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i: int in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var out := view.get_texture().get_image()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return out


func _point(image: Image, point: Vector2i) -> Color:
	var pixel := Vector2i(Vector2(point) * Vector2(image.get_size()) / STAGE)
	return image.get_pixelv(pixel)


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= 0.025 and absf(a.g - b.g) <= 0.025 and absf(a.b - b.b) <= 0.025 and absf(a.a - b.a) <= 0.025


func _alpha(a: Color, wanted: float) -> bool:
	return absf(a.a - wanted) <= 0.025


func _draw_suite(renderer: Script, role: String, extent: Vector2i, base_doc: Dictionary,
		over_doc: Dictionary, clear_doc: Dictionary, off_doc: Dictionary, raw: bool) -> void:
	var label := "%s %s" % [role, extent]
	var view := SubViewport.new()
	view.size = extent
	view.disable_3d = true
	view.transparent_bg = raw
	var canvas: Control = TransparentRoot.new() if raw else renderer.new()
	root.add_child(view)
	_mount_preview(view, canvas, extent, raw)
	var base := await _rgba(view, canvas, base_doc, 0.75)
	if not _gate(base != null and not base.is_empty() and base.get_size() == extent, label + " render-positive"):
		view.queue_free()
		return
	var absent := _point(base, CLONE)
	var seed := _point(base, SRC)
	var painted := _point(base, FORE)
	var blue := _point(base, BLUE)
	var origin_control := _near(absent, _point(base, NEUTRAL)) and not _near(seed, absent) \
			and painted.g > painted.r + 0.20 and blue.b > blue.g + 0.20
	if raw:
		origin_control = origin_control and _alpha(absent, 0.0) and _alpha(seed, 0.5) and _alpha(painted, 1.0)
	if not _gate(origin_control, label + " colors-and-raw-alpha-positive"):
		view.queue_free()
		return
	var over := await _rgba(view, canvas, over_doc, 0.75)
	var clear := await _rgba(view, canvas, clear_doc, 0.75)
	var off := await _rgba(view, canvas, off_doc, 0.75)
	var ended := await _rgba(view, canvas, clear_doc, 1.75)
	canvas.seek(0.75)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i: int in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var rewound := view.get_texture().get_image()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for image: Image in [over, clear, off, ended, rewound]:
		if not _gate(image != null and not image.is_empty() and image.get_size() == extent, label + " subsequent-target"):
			view.queue_free()
			return
	for image: Image in [over, clear]:
		_check_outcome(_near(_point(image, FORE), painted) and _near(_point(image, BLUE), blue)
			and _near(_point(image, FORBIDDEN), _point(base, FORBIDDEN)), label + " no-later-B/G-capture")
	_check_outcome(_near(_point(over, SRC), seed) and _near(_point(over, CLONE), seed),
		label + " capture only earlier half-alpha, clear OFF")
	_check_outcome(_near(_point(clear, SRC), absent) and _near(_point(clear, CLONE), seed),
		label + " clear exact earlier input, keep translated copy")
	var samples := [SRC, CLONE, FORE, BLUE, FORBIDDEN]
	_check_outcome(samples.all(func(p: Vector2i) -> bool: return _near(_point(ended, p), _point(base, p))),
		label + " outside-band shows ordinary scene")
	_check_outcome(samples.all(func(p: Vector2i) -> bool: return _near(_point(rewound, p), _point(clear, p))),
		label + " in-band replay does not retain stale image")
	print("FB_ALPHA_OFF_OBSERVE ", label, " ", _point(off, CLONE), " hole ", _point(off, INNER_HOLE))
	view.queue_free()
	await process_frame


func _gate(ok: bool, detail: String) -> bool:
	controls += 1
	if not ok:
		gates_failed += 1
		print("FB_INVALID ", detail)
	return ok


func _check_outcome(ok: bool, detail: String) -> void:
	required += 1
	if not ok:
		red_failures += 1
		print("FB_MISSING ", detail)


func _finish_diag() -> void:
	print("FB_RESULT control=", controls - gates_failed, "/", controls, " needed=", required - red_failures, "/", required)
	if is_instance_valid(board):
		board.free()
	quit(2 if gates_failed else 1 if red_failures else 0)
