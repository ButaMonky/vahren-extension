# #2443 / #228 c7858700979: in-memory cutscene, owned fixture PNG only.
# Does not run or change the protected parent's inherited _run.
extends "res://tests/cutscene_object_filters_shape.gd"

const ZERO_POINTS := [Vector2(935,565),Vector2(985,565),Vector2(935,615),
	Vector2(985,615),Vector2(905,565),Vector2(1340,590)]
const ZERO_FILE := "outline-zero-alpha.png"


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var profile := ProjectSettings.globalize_path("user://").simplify_path().replace("\\","/").trim_suffix("/")
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or args not in [PackedStringArray(["--expect-stock"]),PackedStringArray(["--expect-fixed"])] \
			or not profile.is_absolute_path() or not profile.contains("/run-outline-zero-") \
			or OS.get_environment("DOT3_OUTLINE_ZERO_PROFILE") != profile:
		_zero_hold("private real display and Dummy required")
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920,1080)
	root.content_scale_size = Vector2i(1920,1080)
	folder = "user://fixture-outline-zero"
	picture = ZERO_FILE
	var absolute := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(absolute) or DirAccess.make_dir_recursive_absolute(absolute) != OK:
		_zero_hold("fresh private source directory required")
		return
	var image := Image.create_empty(100,100,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(0,0,50,50),Color("#cc3333bf")) # .749 alpha: the stock hard seed.
	image.fill_rect(Rect2i(50,0,50,50),Color("#cc333366")) # .400 alpha: must not be changed.
	image.fill_rect(Rect2i(65,60,25,25),Color("#cc3333ff"))
	var path := folder.path_join(ZERO_FILE)
	if image.save_png(path) != OK:
		_zero_hold("owned source PNG creation failed")
		return
	image = null
	var source_hash := FileAccess.get_sha256(path)
	if source_hash.is_empty():
		_zero_hold("owned source PNG has no hash")
		return
	var observations := []
	var expected_old := args[0] == "--expect-stock"
	for script: Script in [Canvas,PreviewCanvas]:
		var route := "game_canvas" if script == Canvas else "editor_preview_canvas"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var data := await _zero_cases(route,expected_old)
		var owned_id := canvas.get_instance_id()
		canvas.present({"duration":2.0,"tracks":[]})
		canvas.queue_free()
		canvas = null
		for i in 2:
			await process_frame
			await RenderingServer.frame_post_draw
		data["canvas_retired"] = not is_instance_id_valid(owned_id)
		observations.append(data)
	if FileAccess.get_sha256(path) != source_hash or observations.size() != 2 \
			or observations.any(func(o: Dictionary) -> bool: return not o.get("ok",false) or not o.get("canvas_retired",false)):
		print("OUTLINE_ZERO_IDENTITY_HOLD ",JSON.stringify({"observations":observations}))
		quit(2)
		return
	print("OUTLINE_ZERO_IDENTITY ",JSON.stringify({"stock_expected":expected_old,"observations":observations,
		"source_sha256":source_hash,"rendered_pixels":true,"physical_mouse":false,"project_saved":false}))
	quit(1 if expected_old else 0)


func _zero_hold(reason: String) -> void:
	print("OUTLINE_ZERO_IDENTITY_HOLD ",reason)
	quit(2)


# Both before and after include a neutral color pass so the portrait already uses
# an offscreen surface with unchanged layout. Only the width-0 row is varied.
func _zero_doc(effect: Dictionary) -> Dictionary:
	var neutral := _effect("色調補正")
	var doc := _shot([neutral,effect])
	doc.layer_order = "free"
	doc.tracks[0].layer = 1
	doc.tracks.append({"id":"unchanged_blue","kind":Cuts.FRAME_CLIP,"layer":2,"start":0.0,"end":2.0,
		"figure":{"type":"四角形","rounded":false},
		"properties":{"x":1340.0,"y":590.0,"figure_size":100.0,"color":"#2465c0ff"}})
	return doc


func _zero_pixels(doc: Dictionary) -> Array[Color]:
	var problem := Cuts.validate(doc)
	if not problem.is_empty():
		return []
	canvas.present(doc)
	canvas.seek(0.5)
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		return []
	var view: Transform2D = canvas.call("_stage_view")
	var xf := root.get_final_transform() * canvas.get_global_transform_with_canvas() * view
	var extent := Rect2i(Vector2i.ZERO,image.get_size())
	var out: Array[Color] = []
	for point: Vector2 in ZERO_POINTS:
		var px := Vector2i((xf*point).round())
		if not extent.has_point(px):
			return []
		out.append(image.get_pixelv(px))
	return out


func _zero_gap(a: Color, b: Color) -> int:
	return maxi(maxi(absi(a.r8-b.r8),absi(a.g8-b.g8)),absi(a.b8-b.b8))


func _zero_cases(route: String, expected_old: bool) -> Dictionary:
	var effect := _effect("縁取り",{"effect_23_01":0.0,"effect_23_02":0.0},{"縁色":"00ff00"})
	effect.enabled = false
	var off := await _zero_pixels(_zero_doc(effect))
	effect.enabled = true
	var zero := await _zero_pixels(_zero_doc(effect))
	effect.properties["effect_23_01"] = 9.0
	var positive := await _zero_pixels(_zero_doc(effect))
	if off.size() != ZERO_POINTS.size() or zero.size() != off.size() or positive.size() != off.size():
		return {"ok":false,"route":route,"reason":"validation or physical crop"}
	var alpha_core_gap := _zero_gap(off[0],zero[0])
	var others := true
	for i in range(1,off.size()):
		others = others and _zero_gap(off[i],zero[i]) <= 3
	var positive_outside := positive[4].g-positive[4].r > 0.22 and positive[4].g-positive[4].b > 0.22 \
		and _zero_gap(off[4],positive[4]) >= 24
	var peer_ok := _zero_gap(off[5],Color("#2465c0")) <= 3 and _zero_gap(off[5],positive[5]) <= 3
	var same := alpha_core_gap >= 24 if expected_old else alpha_core_gap <= 3
	return {"ok":same and others and positive_outside and peer_ok,"route":route,
		"above_half_alpha_rgb_gap":alpha_core_gap,"below_half_hole_opaque_and_peer_unchanged":others,
		"positive_width_outside":positive_outside,"proved_untouched_blue":peer_ok,
		"off_core":off[0].to_html(),"zero_core":zero[0].to_html()}
