# #1650 設計中の専用試験。公開候補ではない。
# 窓ありの部品試験：既存連続キーと静止1縁の描画。Editorの履歴/保存・本編はこの試験の範囲外。
# 暫定呼出契約 submit_static(Texture2D, Dictionary, int) -> &"dirty"/&"same"/&"unsupported"。
extends SceneTree

class MeasuredStack:
	extends "res://scripts/strategy/cutscene_filters.gd"

	var pass_builds: int = 0
	var value_updates: int = 0

	func _new_pass(inner: SubViewport, shader: Shader) -> Dictionary:
		pass_builds += 1
		return super._new_pass(inner, shader)

	func update(time: float) -> void:
		value_updates += 1
		super.update(time)


signal sampled(receipt: Dictionary)

const STAGE_SIZE := Vector2i(232, 76)
const SOURCE_SIZE := Vector2i(48, 48)
const ANCHORS := [Vector2i(12, 12), Vector2i(88, 12), Vector2i(164, 12)]
const BANDS := [Rect2i(76, 0, 76, 76), Rect2i(152, 0, 80, 76)]
const RING := Vector2i(11, 23)
const OPAQUE := Vector2i(18, 18)
const HALF := Vector2i(5, 43)
const HOLE := Vector2i(28, 26)
const FAR := Vector2i(2, 3)
const STATIC_METHOD := &"submit_static"
const SAME_FRAMES := 350
const GATE_FRAME := 300

var _stage: SubViewport
var _monitor: TextureRect
var _views: Array[TextureRect] = []
var _current: MeasuredStack
var _frame: int = 0
var _capture_tag: String = ""
var _capture_pixels: bool = true
var _pre_frame: int = -1
var _pre_modes: PackedInt32Array
var _ok: int = 0
var _ng: int = 0
var _finished: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("--static-contract"):
		await _contract()
		return
	var adapter: String = RenderingServer.get_video_adapter_name()
	if DisplayServer.get_name() == "headless" or adapter.is_empty() or adapter.containsn("dummy"):
		_setup_stop("rendered Window/adapter unavailable")
		return
	print("STATIC_ENV ", JSON.stringify({"display": DisplayServer.get_name(), "adapter": adapter}))
	create_timer(90.0).timeout.connect(_deadline)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_stage = SubViewport.new()
	_stage.size = STAGE_SIZE
	_stage.disable_3d = true
	_stage.transparent_bg = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_stage)
	_make_view_tree()
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_post_draw.connect(_post_draw)
	var original: Image = _glyph(false)
	var second: Image = _glyph(true)
	var initial_bytes: PackedByteArray = original.get_data()
	var source: ImageTexture = ImageTexture.create_from_image(original)
	var stock_source: ImageTexture = ImageTexture.create_from_image(original)
	var stock: MeasuredStack = _stack()
	var legacy: Dictionary = _border(2.0, 0.0, "#FFFFFF")
	legacy["keys"] = {"size": [[0.0, 2.0, "linear"], [1.0, 8.0, "linear"]]}
	stock.setup(stock_source, [legacy])
	var series: Array[Dictionary] = []
	var run_continuously: bool = true
	for time: float in [0.0, 0.5, 1.0, 0.0]:
		_before_frame("legacy_%s_%d" % [time, series.size()], stock, true)
		stock.update(time)
		_place(stock)
		var item: Dictionary = await sampled
		if not _valid_pair(item):
			_setup_stop("missing simultaneous legacy stage and native root ROI")
			return
		series.append(item)
		run_continuously = run_continuously and _all_mode(item.get("pre"), SubViewport.UPDATE_ALWAYS) and _all_mode(item.get("post"), SubViewport.UPDATE_ALWAYS)
	var faithful: bool = _not_same_pair(series[0], series[1]) and _not_same_pair(series[1], series[2]) and _same_pair(series[0], series[3])
	_check(run_continuously and faithful, "legacy keys: four real frames/untouched ALWAYS")
	var light: Dictionary = _flowing_light()
	var darkness: Dictionary = {"type": "fill", "properties": {"color": "#000000ff"}}
	stock.setup(null, [darkness, light], SOURCE_SIZE)
	var flowed: Array[Dictionary] = []
	var flow_alive: bool = true
	for time: float in [0.0, 0.4, 0.0]:
		_before_frame("flow_%s_%d" % [time, flowed.size()], stock, true)
		stock.update(time)
		_place(stock)
		var flow_frame: Dictionary = await sampled
		flow_alive = flow_alive and _all_mode(flow_frame.get("pre"), SubViewport.UPDATE_ALWAYS, 3)
		flow_alive = flow_alive and _all_mode(flow_frame.get("post"), SubViewport.UPDATE_ALWAYS, 3)
		flowed.append(flow_frame)
	_check(flow_alive and _not_same_pair(flowed[0], flowed[1]) and _same_pair(flowed[0], flowed[2]), "keyless generated light still changes with time on the legacy path")
	if _ng != 0:
		_finish()
		return

	var fixed: Dictionary = _border(5.0, 5.0, "#FFFFFF")
	var softened: Dictionary = _border(5.0, 15.0, "#FFFFFF")
	var blue: Dictionary = _border(5.0, 15.0, "#3672FB")
	var reference: Dictionary = await _reference(stock, stock_source, fixed, "stock_default")
	if not _valid_pair(reference) or not _pixel_controls(_image(reference)) or not _window_controls(_window_roi(reference)):
		_setup_stop("reference does not positively show ring, source, transparent hole and distinct backgrounds")
		return
	_check(true, "stock positive: alpha, hole, opaque source, ring and black/white backgrounds")
	var static_stack: MeasuredStack = _stack()
	if not static_stack.has_method(STATIC_METHOD):
		_check(false, "STATIC_API_REQUIRED: opt-in static submission absent on stock")
		_finish()
		return

	# 初回提出より先にpre/post監視を立てる。余分な await を挟まず最初の描画を採る。
	_before_frame("static_first", static_stack, true)
	var start: Variant = static_stack.call(STATIC_METHOD, source, fixed.duplicate(true), 1)
	_place(static_stack)
	var first: Dictionary = await sampled
	if not _fresh(first, reference, start):
		_check(false, "static first visible draw: expected full five-pass current-generation RGBA")
		_finish()
		return
	_check(true, "static first visible draw: all five and the current RGBA")
	_check(static_stack.pass_builds == 5 and static_stack.value_updates == 1, "static setup builds five, applies values once")
	var original_rids: Array[RID] = _rids(static_stack)
	var initial_frame: Dictionary = first
	var build_gate: int = static_stack.pass_builds
	var value_gate: int = static_stack.value_updates
	var all_same: bool = true
	var check_frames: Array[int] = []
	var last_post: int = int(first.get("serial", -1))
	for n: int in range(1, SAME_FRAMES + 1):
		var needs_pixels: bool = (n == GATE_FRAME or n == SAME_FRAMES)
		_before_frame("static_idle_%d" % n, static_stack, needs_pixels)
		var same: Variant = static_stack.call(STATIC_METHOD, source, fixed.duplicate(true), 1)
		var idle: Dictionary = await sampled
		var frame_no: int = int(idle.get("serial", -1))
		all_same = all_same and same == &"same" and frame_no == last_post + 1
		all_same = all_same and _all_mode(idle.get("pre"), SubViewport.UPDATE_DISABLED) and _all_mode(idle.get("post"), SubViewport.UPDATE_DISABLED)
		all_same = all_same and original_rids == _rids(static_stack) and static_stack.pass_builds == build_gate and static_stack.value_updates == value_gate
		if needs_pixels:
			check_frames.append(n)
			all_same = all_same and _same_pair(initial_frame, idle)
		last_post = frame_no
	_check(all_same and check_frames == [GATE_FRAME, SAME_FRAMES], "350 native frames: same; 300/350 RGBA; no rebuild/value apply/arm")

	# 同一paddingで閾値を跨ぐ。別の通常ALWAYS腕を描き直し、静止腕の最初の出力と照合。
	var soft_ref: Dictionary = await _reference(stock, stock_source, softened, "stock_soft")
	if not _valid_pair(soft_ref):
		_setup_stop("missing stock soft output")
		return
	_check(_not_same_pair(reference, soft_ref), "0.25px and 0.75px blur give distinguishable reference pictures")
	var old_apply: int = static_stack.value_updates
	_before_frame("static_soft_first", static_stack, true)
	var soft: Variant = static_stack.call(STATIC_METHOD, source, softened.duplicate(true), 1)
	_place(static_stack)
	var soft_first: Dictionary = await sampled
	_check(_fresh(soft_first, soft_ref, soft) and _rids(static_stack) == original_rids and static_stack.pass_builds == build_gate and static_stack.value_updates == old_apply + 1, "one blur change: same allocation and first visible frame exactly current")

	var blue_a_ref: Dictionary = await _reference(stock, stock_source, blue, "stock_a_blue")
	if not _valid_pair(blue_a_ref):
		_setup_stop("missing color-only reference")
		return
	_before_frame("static_a_only_color", static_stack, true)
	var new_color: Variant = static_stack.call(STATIC_METHOD, source, blue.duplicate(true), 1)
	_place(static_stack)
	var colored_a: Dictionary = await sampled
	_check(_fresh(colored_a, blue_a_ref, new_color) and _not_same_pair(colored_a, soft_ref) \
		and original_rids == _rids(static_stack) and static_stack.pass_builds == build_gate \
		and static_stack.value_updates == old_apply + 2, "one color change updates all only once on the same five RIDs")

	# 背景は描画を続けたまま表示を隠す。同Textureの入力世代だけを変えた復帰を最初から採点。
	var reference_source_b: ImageTexture = ImageTexture.create_from_image(second)
	var blue_ref: Dictionary = await _reference(stock, reference_source_b, blue, "stock_b_blue")
	var plain_ref: Dictionary = await _reference(stock, reference_source_b, {}, "stock_b_plain")
	if not _valid_pair(blue_ref) or not _valid_pair(plain_ref):
		_setup_stop("missing B, outlined or plain")
		return
	if not _not_same_pair(blue_ref, plain_ref) or not _not_same_pair(blue_ref, blue_a_ref):
		_setup_stop("re-entry controls cannot tell previous A, bare B and new B apart")
		return
	for view: TextureRect in _views:
		view.hide()
	_before_frame("hidden_control", static_stack, true)
	var hidden: Dictionary = await sampled
	_check(_valid_pair(hidden) and _transparent_at_anchor(_image(hidden), OPAQUE) and _hidden_window(_window_roi(hidden)), "hidden positive: same draw cleared both stage and window ROI")
	source.update(second)
	_before_frame("static_b_first_reentry", static_stack, true)
	var b: Variant = static_stack.call(STATIC_METHOD, source, blue.duplicate(true), 2)
	_place(static_stack)
	var b_first: Dictionary = await sampled
	_check(_fresh(b_first, blue_ref, b) and _not_same_pair(b_first, blue_a_ref) and _not_same_pair(b_first, plain_ref), "first visible re-entry is new B, never stale A/raw B/clear")
	_check(original_rids == _rids(static_stack) and static_stack.pass_builds == build_gate and static_stack.value_updates == old_apply + 3, "one source generation submitted once; five unchanged allocations")
	_before_frame("static_b_next_confirm", static_stack, true)
	var b_next: Dictionary = await sampled
	_check(_all_mode(b_next.get("pre"), SubViewport.UPDATE_DISABLED) and _all_mode(b_next.get("post"), SubViewport.UPDATE_DISABLED) and _same_pair(b_next, blue_ref), "next root frame is ultimately quiet, B still present")

	var wider: Dictionary = _border(6.0, 15.0, "#3672FB")
	var wider_ref: Dictionary = await _reference(stock, reference_source_b, wider, "stock_b_wider")
	_before_frame("static_b_width", static_stack, true)
	var width_result: Variant = static_stack.call(STATIC_METHOD, source, wider.duplicate(true), 2)
	_place(static_stack)
	var width_first: Dictionary = await sampled
	var wider_rids: Array[RID] = _rids(static_stack)
	_check(_fresh(width_first, wider_ref, width_result) and _not_same_pair(width_first, blue_ref) \
		and wider_rids != original_rids and static_stack.pass_builds == build_gate + 5 \
		and static_stack.value_updates == old_apply + 4, "one width/padding change reallocates exactly five once")

	var expanded: Image = Image.create_empty(SOURCE_SIZE.x + 3, SOURCE_SIZE.y, false, Image.FORMAT_RGBA8)
	expanded.fill(Color(0, 0, 0, 0))
	expanded.blit_rect(second, Rect2i(Vector2i.ZERO, SOURCE_SIZE), Vector2i.ZERO)
	var resized: ImageTexture = ImageTexture.create_from_image(expanded)
	var resized_ref: Dictionary = await _reference(stock, resized, wider, "stock_b_resized")
	_before_frame("static_b_extent", static_stack, true)
	var resized_result: Variant = static_stack.call(STATIC_METHOD, resized, wider.duplicate(true), 2)
	_place(static_stack)
	var resized_first: Dictionary = await sampled
	var resized_rids: Array[RID] = _rids(static_stack)
	_check(_fresh(resized_first, resized_ref, resized_result) and static_stack.output_size.x == resized.get_width() + static_stack.padding * 2 \
		and resized_rids != wider_rids and static_stack.pass_builds == build_gate + 10 \
		and static_stack.value_updates == old_apply + 5, "extent changes the allocation once without touching the old RIDs")

	var ordinary_ref: Dictionary = await _reference(stock, resized, {}, "stock_b_resized_plain")
	_before_frame("static_cancel_normal", static_stack, true)
	static_stack.setup(resized, [])
	_place(static_stack)
	var ordinary: Dictionary = await sampled
	var now_normal: Array[RID] = _rids(static_stack)
	_check(_same_pair(ordinary, ordinary_ref) and _all_mode(ordinary.get("post"), SubViewport.UPDATE_ALWAYS, 1) \
		and now_normal.size() == 1 and not resized_rids.has(now_normal[0]), "legacy setup releases its opt-in stages and shows ordinary source again")
	_before_frame("static_again_first", static_stack, true)
	var reenabled: Variant = static_stack.call(STATIC_METHOD, resized, wider.duplicate(true), 2)
	_place(static_stack)
	var renewed: Dictionary = await sampled
	_check(_fresh(renewed, resized_ref, reenabled) and _rids(static_stack) != resized_rids \
		and not _rids(static_stack).has(now_normal[0]), "re-enable uses new owned stages and exact first output")

	var off_seed: MeasuredStack = _stack()
	var zero_seed: MeasuredStack = _stack()
	var off: Dictionary = _border(5.0, 5.0, "#FFFFFF")
	off["enabled"] = false
	var zero: Dictionary = _border(0.0, 5.0, "#FFFFFF")
	var off_isolated: bool = _rejected_without_work(off_seed, source, off)
	var zero_isolated: bool = _rejected_without_work(zero_seed, source, zero)
	_check(not is_same(off_seed, zero_seed) and off_isolated and zero_isolated, "API guard only: independent disabled/zero seeds allocate no static stages")
	_check(_rejected_without_work(_stack(), source, legacy) and _rejected_without_work(_stack(), source, light), "static rejects keyed and keyless time-driven inputs")
	_check(original.get_data() == initial_bytes and stock_source.get_image().get_data() == initial_bytes and source.get_image().get_data() == second.get_data(), "input bytes only changed at explicit source replacement")
	_finish()


# A side of the same fixture. Real Filters on Dummy is enough for the API/CPU contract;
# no RenderingServer pixels, window or completed render is claimed here.
func _contract() -> void:
	print("STATIC_CONTRACT_ONLY")
	var baseline: MeasuredStack = MeasuredStack.new()
	root.add_child(baseline)
	var source: ImageTexture = ImageTexture.create_from_image(_glyph(false))
	var fixed: Dictionary = _border(5.0, 5.0, "#FFFFFF")
	baseline.setup(source, [fixed.duplicate(true)])
	_check(baseline.pass_builds == 5 and baseline.value_updates == 1 and baseline.output_size == Vector2i(66, 66), "CPU control: official stock builds five passes")
	var stack: MeasuredStack = MeasuredStack.new()
	root.add_child(stack)
	if not stack.has_method(STATIC_METHOD):
		_check(false, "STATIC_API_REQUIRED: opt-in static submission absent on stock")
	else:
		var received: Variant = stack.call(STATIC_METHOD, source, fixed.duplicate(true), 1)
		var old: Array[RID] = _rids(stack)
		_check(received == &"dirty" and old.size() == 5 and stack.pass_builds == 5 and stack.value_updates == 1 and stack.output != null, "CPU: initial static parameters accepted once")
		var all_same: bool = true
		for _i: int in 350:
			var status: Variant = stack.call(STATIC_METHOD, source, fixed.duplicate(true), 1)
			all_same = all_same and status == &"same" and _rids(stack) == old
		_check(all_same and stack.pass_builds == 5 and stack.value_updates == 1, "CPU: 350 same submissions do not call setup/update, not 350 GPU frames")
		var fresh_color: Dictionary = _border(5.0, 5.0, "#3672FB")
		var now: Variant = stack.call(STATIC_METHOD, source, fresh_color, 1)
		_check(now == &"dirty" and _rids(stack) == old and stack.pass_builds == 5 and stack.value_updates == 2, "CPU: same-padding color change reuses the passes")
		var off: Dictionary = fixed.duplicate(true)
		off["enabled"] = false
		_check(stack.call(STATIC_METHOD, source, off, 1) == &"unsupported" and _rids(stack) == old \
			and stack.pass_builds == 5 and stack.value_updates == 2, "CPU: unsupported data leaves existing owner untouched")
		stack.setup(source, [])
		_check(_rids(stack).size() == 1 and stack.output_size == SOURCE_SIZE, "CPU: ordinary setup remains available after static")
	stack.queue_free()
	baseline.queue_free()
	await process_frame
	await process_frame
	_finish()


func _flowing_light() -> Dictionary:
	# Same existing radial-streaks mechanism as tests/cutscene_filters_light.gd; scaled
	# into this fixture's 48px field. No key exists, but speed makes _time significant.
	return {"type": "radial_streaks", "enabled": true, "properties": {
		"count": 90, "inner": 7, "length_min": 6, "length_max": 22,
		"intensity": 150, "seed": 1, "speed": 1.0}, "keys": {}}


func _make_view_tree() -> void:
	for i: int in 2:
		var rect: ColorRect = ColorRect.new()
		rect.position = Vector2(BANDS[i].position)
		rect.size = Vector2(BANDS[i].size)
		rect.color = Color.BLACK if i == 0 else Color.WHITE
		_stage.add_child(rect)
	for anchor: Vector2i in ANCHORS:
		var view: TextureRect = TextureRect.new()
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_SCALE
		view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		view.position = Vector2(anchor)
		_stage.add_child(view)
		_views.append(view)
	_monitor = TextureRect.new()
	_monitor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_monitor.position = Vector2.ZERO
	_monitor.size = Vector2(STAGE_SIZE)
	_monitor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_monitor.texture = _stage.get_texture()
	root.add_child(_monitor)


func _stack() -> MeasuredStack:
	var stack: MeasuredStack = MeasuredStack.new()
	_stage.add_child(stack)
	return stack


func _place(stack: MeasuredStack) -> void:
	for i: int in _views.size():
		var view: TextureRect = _views[i]
		view.texture = stack.output
		view.position = Vector2(ANCHORS[i]) - Vector2.ONE * stack.padding
		view.size = Vector2(stack.output_size)
		view.show()


func _reference(stack: MeasuredStack, source: Texture2D, spec: Dictionary, tag: String) -> Dictionary:
	_before_frame(tag, stack, true)
	stack.setup(source, [] if spec.is_empty() else [spec.duplicate(true)])
	_place(stack)
	var proof: Dictionary = await sampled
	return proof


func _rejected_without_work(seed: MeasuredStack, source: Texture2D, spec: Dictionary) -> bool:
	var initially_empty: bool = _rids(seed).is_empty() and seed.output == null and seed.pass_builds == 0 and seed.value_updates == 0
	var rejected: Variant = seed.call(STATIC_METHOD, source, spec, 2)
	return initially_empty and rejected == &"unsupported" and _rids(seed).is_empty() \
		and seed.pass_builds == 0 and seed.value_updates == 0 and seed.output == null


func _border(size: float, blur: float, color: String) -> Dictionary:
	return {"type": "border", "enabled": true, "properties": {"size": size, "blur": blur, "color": color}, "keys": {}}


func _glyph(replaced: bool) -> Image:
	var img: Image = Image.create_empty(SOURCE_SIZE.x, SOURCE_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(14, 14, 26, 24), Color(0.08, 0.76, 0.32, 1.0) if replaced else Color(0.80, 0.16, 0.22, 1.0))
	img.fill_rect(Rect2i(21, 20, 15, 13), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(14, 20, 1, 8), Color(0.8, 0.25, 0.05, 0.5))
	# Half-alpha island separated from the opaque shape and from the closed hole.
	img.fill_rect(Rect2i(4, 42, 3, 3), Color(0.75, 0.22, 0.35, 0.5))
	return img


func _before_frame(tag: String, stack: MeasuredStack, want_pixels: bool) -> void:
	_current = stack
	_capture_tag = tag
	_capture_pixels = want_pixels
	_pre_frame = -1


func _pre_draw() -> void:
	_frame += 1
	if _capture_tag.is_empty():
		return
	_pre_frame = _frame
	_pre_modes = _modes(_current)


func _post_draw() -> void:
	if _capture_tag.is_empty() or _pre_frame != _frame:
		return
	var stage_pixels: Image = _stage.get_texture().get_image() if _capture_pixels else null
	var window_pixels: Image = _capture_window_roi() if _capture_pixels else null
	var receipt: Dictionary = {"tag": _capture_tag, "serial": _frame, "pre": _pre_modes, "post": _modes(_current),
		"image": stage_pixels, "window_roi": window_pixels}
	if _capture_pixels and _valid_pair(receipt):
		_print_native_frame(receipt, stage_pixels, window_pixels)
	_capture_tag = ""
	sampled.emit(receipt)


func _capture_window_roi() -> Image:
	if _monitor.get_parent() != root or not _monitor.is_visible_in_tree() or not root.visible:
		return null
	if _monitor.size != Vector2(STAGE_SIZE) or _monitor.get_global_transform_with_canvas() != Transform2D.IDENTITY \
		or root.get_final_transform() != Transform2D.IDENTITY:
		return null
	var full: Image = root.get_texture().get_image()
	if full == null or full.is_empty() or full.get_width() < STAGE_SIZE.x or full.get_height() < STAGE_SIZE.y:
		return null
	if full.get_format() != Image.FORMAT_RGBA8 and full.get_format() != Image.FORMAT_RGB8:
		return null
	return full.get_region(Rect2i(Vector2i.ZERO, STAGE_SIZE))


func _digest(pixels: Image) -> String:
	var ctx: HashingContext = HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK or ctx.update(pixels.get_data()) != OK:
		return ""
	return ctx.finish().hex_encode()


func _points(pixels: Image) -> Array:
	var points: Array = []
	for anchor: Vector2i in ANCHORS:
		for offset: Vector2i in [RING, OPAQUE, HALF, HOLE, FAR]:
			var pt: Vector2i = anchor + offset
			var c: Color = pixels.get_pixelv(pt)
			points.append([pt.x, pt.y, c.r8, c.g8, c.b8, c.a8])
	return points


func _print_native_frame(receipt: Dictionary, stage_pixels: Image, window_pixels: Image) -> void:
	var owned_ids: Array[int] = []
	for id: RID in _rids(_current):
		owned_ids.append(id.get_id())
	print("STATIC_FRAME ", JSON.stringify({"tag": receipt.get("tag"), "serial": receipt.get("serial"),
		"pre": Array(receipt.get("pre")), "post": Array(receipt.get("post")), "rids": owned_ids,
		"size": [stage_pixels.get_width(), stage_pixels.get_height()], "format": stage_pixels.get_format(),
		"builds": _current.pass_builds, "applies": _current.value_updates,
		"stage_sha256": _digest(stage_pixels), "stage_xy_rgba": _points(stage_pixels),
		"window_roi": [0, 0, STAGE_SIZE.x, STAGE_SIZE.y], "window_format": window_pixels.get_format(),
		"window_sha256": _digest(window_pixels), "window_xy_rgba": _points(window_pixels)}))


func _rids(stack: MeasuredStack) -> Array[RID]:
	var nodes: Array[Node] = stack.find_children("*", "SubViewport", true, false)
	var valid: Array[RID] = []
	for node: Node in nodes:
		var view: SubViewport = node as SubViewport
		if view != null and view.is_inside_tree() and not view.is_queued_for_deletion():
			valid.append(view.get_viewport_rid())
	return valid


func _modes(stack: MeasuredStack) -> PackedInt32Array:
	var modes: PackedInt32Array = PackedInt32Array()
	for id: RID in _rids(stack):
		modes.append(RenderingServer.viewport_get_update_mode(id))
	return modes


func _all_mode(raw: Variant, want: int, count: int = 5) -> bool:
	if not raw is PackedInt32Array or raw.size() != count:
		return false
	for observed: int in raw:
		if observed != want:
			return false
	return true


func _image(receipt: Dictionary) -> Image:
	var img: Image = receipt.get("image") as Image
	if img == null or img.is_empty() or img.get_size() != STAGE_SIZE or img.get_format() != Image.FORMAT_RGBA8:
		return null
	return img


func _pixel_controls(image: Image) -> bool:
	var rgb_t: Color = image.get_pixelv(ANCHORS[0] + RING)
	var rgb_b: Color = image.get_pixelv(ANCHORS[1] + FAR)
	var rgb_w: Color = image.get_pixelv(ANCHORS[2] + FAR)
	var a_mid: Color = image.get_pixelv(ANCHORS[0] + HALF)
	var a_core: Color = image.get_pixelv(ANCHORS[0] + OPAQUE)
	var blend_b: Color = image.get_pixelv(ANCHORS[1] + HALF)
	var blend_w: Color = image.get_pixelv(ANCHORS[2] + HALF)
	return rgb_t.a > 0.4 and a_core.a > 0.99 and a_mid.a > 0.2 and a_mid.a < 0.99 \
		and _transparent_at_anchor(image, HOLE) and _transparent_at_anchor(image, FAR) \
		and rgb_b.r < 0.05 and rgb_w.r > 0.95 and blend_b.a > 0.99 and blend_w.a > 0.99 and blend_w.r - blend_b.r > 0.025


func _transparent_at_anchor(image: Image, offset: Vector2i) -> bool:
	return image.get_pixelv(ANCHORS[0] + offset).a < 0.01


func _window_roi(receipt: Dictionary) -> Image:
	var img: Image = receipt.get("window_roi") as Image
	return img if img != null and img.get_size() == STAGE_SIZE else null


func _window_controls(win: Image) -> bool:
	var black_far: Color = win.get_pixelv(ANCHORS[1] + FAR)
	var white_far: Color = win.get_pixelv(ANCHORS[2] + FAR)
	var center: Color = win.get_pixelv(ANCHORS[0] + OPAQUE)
	var black_ring: Color = win.get_pixelv(ANCHORS[1] + RING)
	var black_half: Color = win.get_pixelv(ANCHORS[1] + HALF)
	var white_half: Color = win.get_pixelv(ANCHORS[2] + HALF)
	return black_far.r < 0.05 and white_far.r > 0.95 and center.r > center.g + 0.25 \
		and black_ring.r8 - black_far.r8 >= 4 and black_half.g8 - black_far.g8 >= 4 \
		and white_far.g8 - white_half.g8 >= 4 and white_half.g8 - black_half.g8 >= 4


func _hidden_window(win: Image) -> bool:
	return win.get_pixelv(ANCHORS[0] + OPAQUE) == win.get_pixelv(ANCHORS[0] + FAR) \
		and win.get_pixelv(ANCHORS[1] + OPAQUE) == win.get_pixelv(ANCHORS[1] + FAR) \
		and win.get_pixelv(ANCHORS[2] + OPAQUE) == win.get_pixelv(ANCHORS[2] + FAR)


func _valid_pair(receipt: Dictionary) -> bool:
	return _image(receipt) != null and _window_roi(receipt) != null


func _same_pair(a: Dictionary, b: Dictionary) -> bool:
	return _same(_image(a), _image(b)) and _same(_window_roi(a), _window_roi(b))


func _not_same_pair(a: Dictionary, b: Dictionary) -> bool:
	return _not_same(_image(a), _image(b)) and _not_same(_window_roi(a), _window_roi(b))


func _fresh(proof: Dictionary, expected: Dictionary, response: Variant) -> bool:
	return response == &"dirty" and _all_mode(proof.get("pre"), SubViewport.UPDATE_ONCE) \
		and _all_mode(proof.get("post"), SubViewport.UPDATE_DISABLED) and _same_pair(proof, expected)


func _same(a: Image, b: Image) -> bool:
	return a != null and b != null and a.get_format() == b.get_format() and a.get_data() == b.get_data()


func _not_same(a: Image, b: Image) -> bool:
	return a != null and b != null and a.get_format() == b.get_format() and a.get_data() != b.get_data()


func _check(ok: bool, label: String) -> void:
	if ok:
		_ok += 1
		print("STATIC_PASS ", label)
	else:
		_ng += 1
		print("NG: STATIC_CASE ", label)


func _deadline() -> void:
	if not _finished:
		_setup_stop("time budget exceeded; no derived pass")


func _setup_stop(detail: String) -> void:
	_finished = true
	printerr("STATIC_SETUP_STOP ", detail)
	quit(3)


func _finish() -> void:
	_finished = true
	print("静止フィルタ専用：成功 %d 件、失敗 %d 件" % [_ok, _ng])
	quit(0 if _ng == 0 else 1)
