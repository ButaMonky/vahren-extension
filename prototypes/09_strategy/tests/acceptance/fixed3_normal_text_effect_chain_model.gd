# Private #2443 logical comparison; no project saves, real screen or physical device.
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Preview := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const NativeChain := preload("res://scripts/strategy/cutscene_object_filter_chain.gd")

func _initialize() -> void:
	_run.call_deferred()


func _fx(title: String) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	return item


func _doc(enabled: bool, ordered: bool) -> Dictionary:
	var color := _fx("色調補正")
	color.properties["filter_00_06"] = 0.0
	color.enabled = enabled
	var solid := _fx("縁取り")
	solid.properties["effect_23_01"] = 9.0
	solid.properties["effect_23_02"] = 0.0
	solid.filter_options["縁色"] = "55aa22"
	solid.enabled = enabled
	var group := {"id":"text_group", "kind":Cuts.GROUP_CONTROL, "start":0.0, "end":2.0, "layer":2,
		"properties":{"x":24.0,"y":-16.0,"scale":1.25,"layers":3.0}}
	var caption := {"id":"normal_text", "kind":"text", "start":0.0, "end":2.0, "layer":4,
		"text_style":{"plain_default": true},
		"properties":{"text":"RGB sample","text_size":72.0,"x":420.0,"y":430.0,
			"color":"#cc663388","opacity":0.58},
		"attached_effects":[color,_fx("グロー"),solid]}
	var patterned := _fx("縁取り")
	patterned.filter_options["パターン画像"] = "res://data/strategy/assets/harbor_lantern_keeper.png"
	var before := {"id":"before_text", "kind":"text", "start":0.0, "end":2.0, "layer":3,
		"text_style":{"plain_default":true}, "attached_effects":[patterned],
		"properties":{"text":"Behind the target","text_size":48.0,"x":410.0,"y":425.0,"color":"#2465c0ff"}}
	var after := {"id":"after_text", "kind":"text", "start":0.0, "end":2.0, "layer":5,
		"text_style":{"plain_default":true},
		"properties":{"text":"In front of target","text_size":48.0,"x":430.0,"y":435.0,"color":"#aa3322ff"}}
	var control := {"id":"shape_guard","kind":"portrait","start":0.0,"end":2.0,"layer":6 if ordered else 1,
		"source":"res://data/strategy/assets/harbor_lantern_keeper.png",
		"properties":{"x":950.0,"y":630.0,"scale":0.3,"opacity":1.0},
		"attached_effects":[_fx("モザイク"),_fx("反転")]}
	var tracks := [group,before,caption,after,control] if ordered else [control,group,before,caption,after]
	return {"duration":2.0,"layer_order":"free","tracks":tracks}


func _orders(chain) -> Array:
	var out := []
	for row: Variant in chain._layout:
		if row is Array and not row.is_empty():
			out.append(row[0])
	return out


func _property_exists(object: Object, property: StringName) -> bool:
	for info: Dictionary in object.get_property_list():
		if StringName(info.name) == property:
			return true
	return false


func _text_model(canvas: Control) -> Dictionary:
	var pose: Dictionary = canvas.get("_pose")
	var titles := []
	var seen := {}
	for frame: Dictionary in pose.get("texts", []):
		titles.append(frame.id)
		seen[frame.id] = {"color":frame.pose.color, "matrix":frame.get("group_transform",Transform2D.IDENTITY)}
	return {"titles": titles,"data":seen}


func _check_hosts(canvas: Control, ordered: bool, active: bool) -> bool:
	if not ordered and not active:
		return canvas.get("_shared_text_band_layer") == null
	var mapping := "_ordered_painters" if ordered else "_shared_text_band_painters"
	var hosts: Dictionary = canvas.get(mapping)
	if not (hosts.has("before_text") and hosts.has("normal_text") and hosts.has("after_text")):
		return false
	var old: Control = hosts.before_text
	var own: Control = hosts.normal_text
	var next: Control = hosts.after_text
	var ranks := [old.z_index,own.z_index,next.z_index] if ordered else [old.get_index(),own.get_index(),next.get_index()]
	if not (ranks[0] < ranks[1] and ranks[1] < ranks[2]):
		return false
	if active:
		var outputs: Dictionary = canvas.get("_text_filter_outputs")
		return outputs.size() == 1 and outputs.has("normal_text") and outputs.normal_text.layer.get_parent() == own
	return true


func _check_chain(canvas: Control, result: Dictionary) -> Dictionary:
	var outputs: Dictionary = canvas.get("_text_filter_outputs")
	if outputs.size() != 1 or not outputs.has("normal_text"):
		result.errors.append("only_target_normal_text_must_own_filtered_output")
		return {}
	var entry: Dictionary = outputs.normal_text
	var chain = entry.filters
	result.text_order = _orders(chain)
	result.alpha = entry.layer.self_modulate.a
	var roles := []
	var saturation := -1.0
	for pass_: Dictionary in chain._passes:
		roles.append(pass_.role)
		if pass_.role == "color":
			saturation = float(pass_.material.get_shader_parameter("saturation"))
	result.roles = roles
	# No media-center offset in stage-space glyph input; this is not a glyph position.
	if chain._center != Vector2.ZERO or chain._rect != Rect2():
		result.errors.append("ordinary_text_source_has_no_media_local_rect")
	if result.text_order != ["色調補正", "縁取り"] or roles != ["color", "stroke_x", "stroke"] or saturation != 0.0:
		result.errors.append("actual_existing_filter_order_or_parameters")
	if not is_equal_approx(result.alpha, 0.58) or not is_equal_approx(float(entry.drawing.pose.opacity),1.0) \
			or entry.drawing.pose.color != Color("#cc663388") or entry.layer.texture != chain.output \
			or entry.drawing.get("group_transform", Transform2D.IDENTITY) != Transform2D(Vector2(1.25, 0), Vector2(0, 1.25), Vector2(-216, -151)):
		result.errors.append("semi_transparent_ink_group_or_output_ownership")
	return {"root": weakref(chain.root), "chain": weakref(chain),
		"source":weakref(entry.surface), "layer":weakref(entry.layer)}


func _lens_geometry(canvas: Control) -> bool:
	var old: Transform2D = canvas.call("_stage_view")
	var t: float = canvas.get("seconds")
	canvas.set("editor_percent", 50)
	canvas.call("_on_resize")
	var now: Transform2D = canvas.call("_stage_view")
	var outputs: Dictionary = canvas.get("_text_filter_outputs")
	if not outputs.has("normal_text"):
		return false
	var layer: TextureRect = outputs.normal_text.layer
	return now.x.length() < old.x.length() and canvas.get("seconds") == t \
		and layer.position.is_equal_approx(now.origin) and layer.size.is_equal_approx(Vector2(1920,1080) * now.x.length())


func _set_rows_off(canvas: Control) -> void:
	# Keep the sampled time, author document and painter group; only the two supported rows turn OFF.
	var document: Dictionary = canvas.get("shot")
	for band: Dictionary in document.tracks:
		if band.id == "normal_text":
			for item: Dictionary in band.attached_effects:
				if item.filter_name in ["色調補正","縁取り"]:
					item.enabled = false


func _check_arm(script: Script, arm: String, ordered: bool) -> Dictionary:
	var canvas: Control = script.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var source := _doc(true, ordered)
	var result := {"errors": [], "mode": arm, "ordered":ordered}
	var admission := Cuts.validate(source)
	if not admission.is_empty():
		result.errors.append("fixture_validation: " + admission)
		canvas.free()
		return result
	canvas.present(source)
	canvas.seek(0.65)
	await process_frame
	var model := _text_model(canvas)
	if model.titles != ["before_text","normal_text","after_text"]:
		result.errors.append("base_text_band_order")
	if canvas.call("_draw_shared_dialogue") == ordered:
		result.errors.append("expected_shared_or_ordered_author_route")
	var base_outputs: Dictionary = canvas.get("_portrait_outputs")
	var control: Dictionary = base_outputs.get("shape_guard", {})
	if control.is_empty() or not control.has("filters"):
		result.errors.append("existing_shape_chain_absent")
	else:
		var shape = control.filters
		if _orders(shape) != ["モザイク", "反転"] or not is_equal_approx(float(shape._time), 0.65):
			result.errors.append("existing_shape_order_or_clock")
		result.shape_order = _orders(shape)
		result.shape_time = shape._time
		# Shipped 1217×1293 PNG is foot-anchored, so its center is not local zero.
		var png_half := Vector2(608.5,646.5)
		result.png_forwards_center = shape._center == Vector2(0.0,-646.5)
		result.png_forwards_half_size = shape._rect == Rect2(-png_half,png_half*2.0)
		if not result.png_forwards_center or not result.png_forwards_half_size:
			result.errors.append("existing_png_media_center_or_half_size")
		# #2463 preserves the official portrait duration through the common entry.
		# This uses the existing wipe progress resolver on CPU, not the wipe shader.
		var duration: float = float(shape._length)
		var wipe := _fx("ワイプ")
		wipe.properties["effect_58_01"] = 0.5
		wipe.properties["effect_58_02"] = 0.5
		var tail := NativeChain.wipe_progress(wipe,1.9,duration)
		var middle := NativeChain.wipe_progress(wipe,1.0,duration)
		if not is_equal_approx(duration,2.0) or not is_equal_approx(float(tail[0]),0.2) or not is_equal_approx(float(middle[0]),1.0):
			result.errors.append("existing_portrait_duration_or_wipe_out")
		result.shape_duration = duration
		result.official_wipe_progress = [middle[0],tail[0]]
	var installed := _property_exists(canvas, &"_text_filter_outputs")
	result.text_chain_implemented = installed
	if installed:
		if not _check_hosts(canvas, ordered, true):
			result.errors.append("text_crossing_relative_paint_order")
		var retired := _check_chain(canvas,result)
		result.lens = _lens_geometry(canvas)
		if not result.lens:
			result.errors.append("paused_lens_origin_size_or_clock")
		_set_rows_off(canvas)
		canvas.seek(0.65)
		for _i in 3:
			await process_frame
		var remaining: Dictionary = canvas.get("_text_filter_outputs")
		if not remaining.is_empty() or not _check_hosts(canvas, ordered, false) or _text_model(canvas) != model:
			result.errors.append("off_must_restore_shared_or_ordered_direct_paint")
		result.off_retired = not retired.is_empty()
		for w: WeakRef in retired.values():
			result.off_retired = result.off_retired and w.get_ref() == null
		if not result.off_retired:
			result.errors.append("old_output_source_or_chain_still_alive")
	canvas.present({"duration":2.0, "tracks":[]})
	canvas.free()
	await process_frame
	return result


func _sample_band(frames: Array, id: String) -> Dictionary:
	for band: Dictionary in frames:
		if band.id == id:
			return band
	return {}


func _motion_row() -> Dictionary:
	var fx := _fx("ランダム方向から登場")
	fx.properties["effect_60_01"] = 0.8
	fx.properties["effect_60_02"] = 0.0
	fx.properties["effect_60_03"] = 10.0
	fx.filter_options["加減速"] = false
	return fx


# Match #2468's +45/-45 light axes. Zero spin keeps facing=1 at an active time,
# so generated brightness is exactly 130 for either band and not a neutral control.
func _aim_motion_light(band: Dictionary) -> void:
	band.properties["rotation_x"] = 45.0
	band.properties["rotation_y"] = -45.0


func _brightnesses(items: Array) -> Array:
	var values := []
	for item: Dictionary in items:
		if item.filter_name == "色調補正":
			values.append(NativeChain.number(item, "filter_00_01"))
	return values


func _color_pass_brightnesses(chain) -> Array:
	var values := []
	for stage: Dictionary in chain._passes:
		if stage.role == "color":
			values.append(float(stage.material.get_shader_parameter("brightness")))
	return values


# Use the real #2468 sampler, not a hand-built pose.object_effects dictionary.
# Its generated color must still reach the PNG chain, but not the new text chain.
func _motion_boundary(expect_stock: bool) -> Dictionary:
	var clock := 0.65
	var shot := _doc(true, false)
	var baseline: Dictionary = Cuts.sample(shot, clock, false)
	var shift := _fx("座標")
	shift.properties["effect_86_01"] = 37.0
	shift.properties["effect_86_02"] = -18.0
	var fade := _fx("透明度")
	fade.properties["effect_88_01"] = 25.0
	for band: Dictionary in shot.tracks:
		match String(band.id):
			"normal_text":
				band.attached_effects[0].properties["filter_00_01"] = 76.0
				_aim_motion_light(band)
				band.attached_effects.insert(1, _motion_row())
			"after_text":
				band.attached_effects = [shift, fade]
			"shape_guard":
				_aim_motion_light(band)
				band.attached_effects.append(_motion_row())
	var err := Cuts.validate(shot)
	if not err.is_empty():
		return {"ok":false,"error":"motion_fixture_validation: " + err}
	var canvas: Control = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	canvas.seek(clock)
	await process_frame
	var pose: Dictionary = canvas.get("_pose")
	var base_target: Dictionary = _sample_band(baseline.texts, "normal_text")
	var base_peer: Dictionary = _sample_band(baseline.texts, "after_text")
	var target: Dictionary = _sample_band(pose.texts, "normal_text")
	var peer: Dictionary = _sample_band(pose.texts, "after_text")
	var picture: Dictionary = _sample_band(pose.portraits, "shape_guard")
	var report := {"ok":false,"motion_produced_text_color":false,"source_color_rows":[],
		"text_chain_colors":[],"text_chain_order":[],"neighbor_motion_preserved":false,
		"target_motion_preserved":false,"picture_motion_preserved":false}
	if not [base_target.is_empty(),base_peer.is_empty(),target.is_empty(),peer.is_empty(),picture.is_empty()].has(true):
		var target_brightnesses := _brightnesses(NativeChain.effects(target))
		var picture_brightnesses := _brightnesses(NativeChain.effects(picture))
		report.source_color_rows = target_brightnesses
		report.motion_produced_text_color = target.pose.has("object_effects") and target_brightnesses.size() == 2 \
			and is_equal_approx(float(target_brightnesses[0]),76.0) and is_equal_approx(float(target_brightnesses[1]),130.0)
		report.target_motion_preserved = not is_equal_approx(float(target.pose.scale),float(base_target.pose.scale)) \
			and not Vector2(target.pose.x,target.pose.y).is_equal_approx(Vector2(base_target.pose.x,base_target.pose.y))
		report.neighbor_motion_preserved = is_equal_approx(float(peer.pose.x) - float(base_peer.pose.x),37.0) \
			and is_equal_approx(float(peer.pose.y) - float(base_peer.pose.y),-18.0) \
			and is_equal_approx(float(peer.pose.opacity),float(base_peer.pose.opacity) * 0.75) \
			and not peer.pose.has("object_effects")
		var picture_outputs: Dictionary = canvas.get("_portrait_outputs")
		if picture_outputs.has("shape_guard") and picture_outputs.shape_guard.has("filters"):
			var picture_chain = picture_outputs.shape_guard.filters
			report.picture_motion_preserved = picture.pose.has("object_effects") and picture_brightnesses.size() == 1 \
				and is_equal_approx(float(picture_brightnesses[0]),130.0) \
				and _orders(picture_chain) == ["モザイク","反転","色調補正"] \
				and _color_pass_brightnesses(picture_chain) == picture_brightnesses \
				and is_equal_approx(float(picture_chain._length),2.0) and is_equal_approx(float(picture_chain._time),clock)
		var selection_ok := not _property_exists(canvas, &"_text_filter_outputs") and expect_stock
		if not expect_stock:
			var outputs: Dictionary = canvas.get("_text_filter_outputs")
			if outputs.size() == 1 and outputs.has("normal_text"):
				var entry: Dictionary = outputs.normal_text
				report.text_chain_colors = _color_pass_brightnesses(entry.filters)
				report.text_chain_order = _orders(entry.filters)
				selection_ok = report.text_chain_colors == [76.0] and report.text_chain_order == ["色調補正","縁取り"] \
					and Vector2(entry.drawing.pose.x,entry.drawing.pose.y).is_equal_approx(Vector2(target.pose.x,target.pose.y)) \
					and is_equal_approx(float(entry.drawing.pose.scale),float(target.pose.scale)) \
					and is_equal_approx(entry.layer.self_modulate.a,float(target.pose.opacity))
		report.ok = selection_ok and report.motion_produced_text_color and report.neighbor_motion_preserved \
			and report.target_motion_preserved and report.picture_motion_preserved
	canvas.present({"duration":2.0, "tracks":[]})
	canvas.free()
	await process_frame
	return report


# One model-only figure phase; the protected render fixture remains untouched.
# Derive bounds from the authored rectangle (175 x ratio 80% = 140), and the
# shader origin from its non-zero stage position, not Canvas's object_rect().
func _figure_geometry() -> Dictionary:
	var tint := _fx("色調補正")
	tint.properties["filter_00_05"] = 80.0
	tint.properties["filter_00_06"] = 0.0
	var outline := _fx("縁取り")
	outline.properties["effect_23_01"] = 9.0
	outline.properties["effect_23_02"] = 0.0
	var position := Vector2(671.0,583.0)
	var band := {"id":"figure_geometry","kind":Cuts.FRAME_CLIP,"layer":1,"start":0.15,"end":2.15,
		"figure":{"type":"四角形","rounded":false},
		"properties":{"x":position.x,"y":position.y,"figure_size":175.0,"figure_ratio":20.0,
			"scale":0.65,"rotation":17.0,"opacity":1.0,"color":"#cc6633ff"},
		"attached_effects":[tint,outline]}
	var scene := {"duration":2.5,"layer_order":"free","tracks":[band]}
	var validation := Cuts.validate(scene)
	if not validation.is_empty():
		return {"ok":false,"validation":validation}
	var canvas: Control = Preview.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(scene)
	canvas.seek(0.65)
	await process_frame
	var outputs: Dictionary = canvas.get("_portrait_outputs")
	var entry: Dictionary = outputs.get("figure_geometry",{})
	var result := {"ok":false,"has_filters":entry.has("filters")}
	if entry.has("filters"):
		var chain = entry.filters
		var half := Vector2(70.0,87.5)
		var basis := Vector2((entry.surface as SubViewport).size) / Vector2(1920,1080)
		var theta := deg_to_rad(17.0)
		var expected_x := basis * Vector2(cos(theta),sin(theta))*0.65
		var expected_y := basis * Vector2(-sin(theta),cos(theta))*0.65
		var origin := basis * position
		var geometry := false
		var independent_fields := false
		for stage: Dictionary in chain._passes:
			var material: ShaderMaterial = stage.material
			if stage.role == "stroke":
				var got_origin: Vector2 = material.get_shader_parameter("from_object_origin")
				var got_x: Vector2 = material.get_shader_parameter("from_object_x")
				var got_y: Vector2 = material.get_shader_parameter("from_object_y")
				geometry = got_origin.is_equal_approx(origin) and got_x.is_equal_approx(expected_x) \
					and got_y.is_equal_approx(expected_y)
			if stage.role == "color":
				independent_fields = float(material.get_shader_parameter("luminance")) == 80.0 \
					and float(material.get_shader_parameter("saturation")) == 0.0
		result["nonzero_stage_origin_and_axes"] = geometry
		result["local_center_and_half_size"] = chain._center == Vector2.ZERO and chain._rect == Rect2(-half,half*2.0)
		result["time_and_length"] = is_equal_approx(float(chain._time),0.50) and is_equal_approx(float(chain._length),2.0)
		result["separate_color_fields"] = independent_fields
		result["ok"] = geometry and result.local_center_and_half_size and result.time_and_length \
			and independent_fields and _orders(chain) == ["色調補正","縁取り"]
	canvas.present({"duration":2.5,"tracks":[]})
	canvas.free()
	await process_frame
	return result


# Only new text allocations are counted exactly. The optional existing PNG retains its #2460 estimate.
func _budget(canvas: Control, mixed_image: bool) -> Dictionary:
	var doc := _doc(true, false)
	var rows: Array = doc.tracks
	if not mixed_image:
		rows.remove_at(0)
	var first_text: Dictionary = rows.filter(func(track: Dictionary) -> bool: return track.id == "normal_text")[0]
	var second := first_text.duplicate(true)
	second.id = "another_loaded_text"
	second.layer = 7
	second.properties.y = 700.0
	rows.append(second)
	var err := Cuts.validate(doc)
	if not err.is_empty():
		return {"error":"budget_fixture_validation: " + err}
	canvas.present(doc)
	canvas.seek(0.65)
	await process_frame
	var plan := 9 if mixed_image else 8
	var count: int = canvas.get("_composition_count")
	var fx: Dictionary = canvas.get("_text_filter_outputs")
	var actual_text_units := 0
	var expected_size := Vector2i((Vector2(1920,1080) * sqrt(4.0 / float(plan))).floor())
	var size_ok := fx.size() == 2
	for e: Dictionary in fx.values():
		var touches: Array = e.filters._viewports
		actual_text_units += 1 + touches.size()
		if e.surface.size != expected_size:
			size_ok = false
		for step: SubViewport in touches:
			if step.size != expected_size:
				size_ok = false
	# Turn off the two supported rows on both text bands without destroying the scene or the PNG.
	for row: Dictionary in canvas.get("shot").tracks:
		if row.id in ["normal_text", "another_loaded_text"]:
			for item: Dictionary in row.attached_effects:
				if item.filter_name in ["色調補正","縁取り"]:
					item.enabled = false
	canvas.seek(0.65)
	await process_frame
	var returned: int = canvas.get("_composition_count")
	var remaining: Dictionary = canvas.get("_text_filter_outputs")
	var off_ok := returned == (1 if mixed_image else 0) and remaining.is_empty()
	return {"mixed_image":mixed_image,"plan":plan,"count":count,"expected_text_units":8,
		"actual_text_units":actual_text_units,"expected_size":[expected_size.x,expected_size.y],
		"all_text_surfaces_sized_to_budget":size_ok,"after_off_count":returned,
		"ok": count == plan and actual_text_units == 8 and size_ok and off_ok}


func _check_budgets() -> Array:
	var canvas: Control = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var results := [await _budget(canvas, false), await _budget(canvas, true)]
	canvas.present({"duration":2.0, "tracks":[]})
	canvas.free()
	await process_frame
	return results


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or args not in [PackedStringArray(["--expect-stock"]), PackedStringArray(["--expect-text-chain"])]:
		print("A_TEXT_CHAIN_HOLD invalid headless model invocation")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	await process_frame
	var old := args[0] == "--expect-stock"
	var arms := [await _check_arm(Canvas, "game", false), await _check_arm(Preview, "preview", false),
		await _check_arm(Canvas, "game", true), await _check_arm(Preview, "preview", true)]
	for r: Dictionary in arms:
		if not r.errors.is_empty() or r.text_chain_implemented == old:
			print("A_TEXT_CHAIN_HOLD ", JSON.stringify({"arms":arms,"model_only":true}))
			quit(2)
			return
	var budgets := [] if old else await _check_budgets()
	if not old and (budgets.size() != 2 or budgets.any(func(row: Dictionary) -> bool: return not row.get("ok", false))):
		print("A_TEXT_CHAIN_HOLD ", JSON.stringify({"arms":arms,"budgets":budgets,"model_only":true}))
		quit(2)
		return
	var motion := await _motion_boundary(old)
	if not motion.get("ok", false):
		print("A_TEXT_CHAIN_HOLD ", JSON.stringify({"arms":arms,"budgets":budgets,"motion_boundary":motion,"model_only":true}))
		quit(2)
		return
	var figure := await _figure_geometry()
	if not figure.get("ok",false):
		print("A_TEXT_CHAIN_HOLD ", JSON.stringify({"arms":arms,"figure_geometry":figure,"model_only":true}))
		quit(2)
		return
	print("A_TEXT_CHAIN_MODEL ", JSON.stringify({"arms":arms,"budgets":budgets,"motion_boundary":motion,
		"figure_geometry":figure,"expected_missing_text_chain":old,
		"model_only":true,"rendered_pixels":false,"physical_audio":false,"project_save":false}))
	quit(1 if old else 0)
