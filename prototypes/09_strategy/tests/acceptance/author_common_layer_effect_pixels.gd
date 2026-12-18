# Private #2443 acceptance: actual render, ordinary [+], ON/OFF; no project I/O.
extends "res://tests/editor_issue_1650_story_ordinary_png_fade.gd"

const COMMON_COLOR := "色調補正"
const COMMON_SHADOW := "ドロップシャドウ"
const COMMON_OUTLINE := "縁取り"
const TARGET_CROP := Rect2(300,300,440,315)
const SHADOW_CROP := Rect2(588,424,145,136)
const SOURCE_INK_CROP := Rect2(484,478,28,25)
const OUTLINE_LEFT_CROP := Rect2(423,410,18,88)
const OUTLINE_RIGHT_CROP := Rect2(559,410,18,88)
const OPPOSITE_CROP := Rect2(326,416,82,146)
const NEIGHBOR_CROP := Rect2(1192,451,56,44)
const CASES := [
	{"id":"cc_image","kind":"portrait","at":0.3,"effect":COMMON_COLOR,"group":"色調整"},
	{"id":"cc_text","kind":"text","at":1.3,"effect":COMMON_COLOR,"group":"色調整"},
	{"id":"cc_figure","kind":"frame_clip","at":2.3,"effect":COMMON_COLOR,"group":"色調整"},
	{"id":"cc_shadow","kind":"portrait","at":3.3,"effect":COMMON_SHADOW,"group":"装飾"},
	{"id":"cc_outline","kind":"portrait","at":4.3,"effect":COMMON_OUTLINE,"group":"装飾"},
]

var _common_probe_step := ""
var _common_probe_detail: Dictionary = {}


func _mark_common_probe(step: String) -> void:
	_common_probe_step = step
	_common_probe_detail = {}


func _common_probe_pixel(image: Image) -> String:
	return image.get_pixel(image.get_width() >> 1,image.get_height() >> 1).to_html() if not image.is_empty() else ""


func _run() -> void:
	var profile: String = ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var role: String = OS.get_environment("DOT4_A_PIXEL_ROLE")
	if role not in ["old","new"] or OS.get_environment("DOT4_A_PIXEL_PROFILE") != profile \
			or not profile.is_absolute_path() or not profile.contains("/run-common-a-pixel-") \
			or DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or FileAccess.file_exists("user://cutscene_effect_defaults.cfg") or not _no_saves():
		_fade_hold("A actual framebuffer, independent profile, no save operations")
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366,768)
	root.content_scale_size = root.size
	var art := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	art.fill(Color.TRANSPARENT)
	art.fill_rect(Rect2i(3,3,58,58),Color("#df4429ff"))
	art.fill_rect(Rect2i(12,12,12,14),Color.TRANSPARENT)
	art.fill_rect(Rect2i(27,11,20,26),Color("#f14735a8"))
	# Private source fixture only, not a Save/Open operation or an existing scenario.
	var image_file: String = "user://common-a-swatch.png"
	if FileAccess.file_exists(image_file) or art.save_png(image_file) != OK:
		_fade_hold("new transparent PNG source")
		return
	var image_sha := FileAccess.get_sha256(image_file)
	# Load the editor only during the actual test; check-only must not retain its resources.
	var board_script := ResourceLoader.load("res://scripts/strategy/cutscene_editor.gd") as GDScript
	var board := board_script.new() as Control if board_script != null else null
	board_script = null
	if board == null:
		_fade_hold("ordinary Board script")
		return
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene := {"duration":5.5,"layer_order":"free","tracks":[
		_common_figure("cc_background",1,0.0,5.5,Vector2(960,540),"背景","#ddddddff",100.0),
		_common_figure("cc_neighbor",2,0.0,5.5,Vector2(1220,480),"四角形","#2465c0ff",140.0)]}
	for i: int in CASES.size():
		var entry: Dictionary = CASES[i]
		var from := floorf(float(entry.at))
		var track: Dictionary = {"id":entry.id,"kind":entry.kind,"layer":i+3,"start":from,"end":from+0.75}
		if entry.kind == "portrait":
			track.source = image_file
			track.properties = {"x":500.0,"y":520.0,"scale":2.0,"opacity":1.0 if entry.effect in [COMMON_SHADOW,COMMON_OUTLINE] else 0.9}
		elif entry.kind == "text":
			track.properties = {"text":"RGB sample","x":500.0,"y":460.0,"text_size":80.0,"outline_size":0.0,"color":"#bd4836ff"}
		else:
			track = _common_figure(entry.id,i+3,from,from+0.75,Vector2(510,475),"円","#db4235ff",145.0)
		scene.tracks.append(track)
	if not FadeCuts.validate(scene).is_empty():
		_fade_hold("new sample schema")
		return
	board.call("edit_shot",scene)
	await process_frame
	var receipts: Dictionary = {}
	for i: int in CASES.size():
		var entry: Dictionary = CASES[i]
		_stage_tag = "real plus, visible pixels, OFF, other band: "+String(entry.id)
		board.call("select_track",i+2)
		board.call("seek",float(entry.at))
		var proof: Dictionary = await _common_case(board,entry,role == "new")
		if proof.is_empty():
			print("COMMON_A_FIRST_FAILURE ",JSON.stringify({"case":entry.id,"role":role,
				"step":_common_probe_step,"detail":_common_probe_detail}))
			_fade_hold(_stage_tag)
			return
		receipts[entry.id] = proof
	var chain: Dictionary = {}
	if role == "new":
		_stage_tag = "same PNG ordinary plus: colour + shadow + OFF row + outline"
		chain = await _common_chain_case(board)
		if chain.is_empty():
			_fade_hold(_stage_tag)
			return
		_stage_tag = "same PNG guard: existing unsupported active and empty OFF"
		if not await _common_existing_guard(board):
			_fade_hold(_stage_tag)
			return
		chain["legacy_active_blocked_off_preserved"] = true
	# End the ordinary editor session and let its real Canvas drop the last
	# presentation before deleting Nodes or beginning engine shutdown.
	var canvas := board.get("_canvas") as Control
	if not is_instance_valid(canvas):
		_fade_hold("owned Board has no Canvas to retire")
		return
	var owned_ids := PackedInt64Array([board.get_instance_id(),canvas.get_instance_id()])
	for child: Node in board.find_children("*","SubViewport",true,false):
		owned_ids.append(child.get_instance_id())
	for popup: Node in board.find_children("StoryInspectorMenu","PopupMenu",true,false):
		owned_ids.append(popup.get_instance_id())
	art = null
	board.call("end_edit_session")
	canvas.call("present",{"duration":1.0,"tracks":[]})
	await process_frame
	await RenderingServer.frame_post_draw
	board.queue_free()
	canvas = null
	board = null
	# Wait for real post-draw fences after the queued deletion. Do not conceal
	# static engine/product ownership or accept any exit-time diagnostics.
	for _frame: int in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	await process_frame
	RenderingServer.force_sync()
	for id: int in owned_ids:
		if is_instance_id_valid(id):
			_fade_hold("owned Board, Canvas, viewport and menu retired")
			return
	if FileAccess.get_sha256(image_file) != image_sha or not _no_saves():
		_fade_hold("owned Board retired and source untouched")
		return
	print("COMMON_A_PIXEL ",JSON.stringify({"role":role,"samples":receipts,"same_png_chain":chain,"png_sha":image_sha,"pixels":true,
		"save":false,"registered":false,"physical_mouse":false,"retired":true}))
	quit(0 if role == "new" else 1)

func _common_figure(id: String, layer: int, begin: float, end: float, center: Vector2,
		shape: String, ink: String, extent: float) -> Dictionary:
	return {"id":id,"kind":"frame_clip","layer":layer,"start":begin,"end":end,
		"figure":{"type":shape,"rounded":false},
		"properties":{"x":center.x,"y":center.y,"scale":1.0,"figure_size":extent,"color":ink}}

func _common_case(board: Control, entry: Dictionary, candidate: bool) -> Dictionary:
	var canvas := board.get("_canvas") as Control
	var before_model: Dictionary = board.get("shot").duplicate(true)
	_mark_common_probe("initial-draw")
	var before: Dictionary = await _common_capture(canvas)
	if before.is_empty() or not _blue_peer(before.peer):
		if not before.is_empty():
			var sampled: Array = []
			var pose: Dictionary = canvas.get("_pose")
			for row: Dictionary in pose.get("portraits",[]):
				if row.get("id") == "cc_neighbor":
					sampled.append({"id":row.id,"debug_pose":str(row.get("pose",{}))})
			_common_probe_detail.merge({"reason":"blue-neighbor-not-observed","center_rgba":_common_probe_pixel(before.peer),
				"peer_size":str(before.peer.get_size()),"sampled_neighbors":sampled},true)
		return {}
	# The official OLD 934d catalog already creates these records. Its expected
	# red is only the missing paint; a private gray menu is not an alternate OLD.
	_mark_common_probe("ordinary-plus")
	var admission := await _common_menu(board,entry)
	if admission != 1:
		_common_probe_detail["result"] = admission
		return {}
	_mark_common_probe("ordinary-plus-created-row")
	var current: Dictionary = board.call("_current")
	var rows: Array = current.get("attached_effects",[])
	if current.id != entry.id or rows.size() != 1 or rows[0].filter_name != entry.effect:
		_common_probe_detail = {"actual_id":current.get("id",""),"row_count":rows.size(),"expected_title":entry.effect,
			"first_title":rows[0].get("filter_name","") if not rows.is_empty() else ""}
		return {}
	var is_shadow: bool = entry.effect == COMMON_SHADOW
	var is_outline: bool = entry.effect == COMMON_OUTLINE
	var is_color: bool = entry.effect == COMMON_COLOR
	var key: String = "effect_25_01" if is_shadow else ("effect_23_01" if is_outline else "filter_00_06")
	var value: float = 85.0 if is_shadow else (9.0 if is_outline else 0.0)
	_mark_common_probe("first-value-control:"+key)
	if not await _common_value(board,key,value):
		return {}
	_mark_common_probe("draw-after-first-value")
	var on: Dictionary = await _common_capture(canvas)
	if on.is_empty() or on.peer.get_data() != before.peer.get_data():
		if not on.is_empty():
			_common_probe_detail = {"reason":"neighbor-changed","before":_common_probe_pixel(before.peer),"after":_common_probe_pixel(on.peer)}
		return {}
	var old_visible: bool = not candidate and entry.kind == "frame_clip" and is_color
	var expected_paint: bool = candidate or old_visible
	var witness := 0
	_mark_common_probe("visual-comparison")
	if not expected_paint:
		if on.target.get_data() != before.target.get_data():
			_common_probe_detail = {"reason":"old-target-unexpected-change","before":_common_probe_pixel(before.target),
				"after":_common_probe_pixel(on.target)}
			return {}
	elif is_shadow:
		if on.ink.get_data() != before.ink.get_data() or on.opposite.get_data() != before.opposite.get_data():
			return {}
		witness = _common_changed_pixels(before.cast,on.cast,-1)
	elif is_outline:
		if on.ink.get_data() != before.ink.get_data():
			return {}
		var left := _common_changed_pixels(before.outline_left,on.outline_left,1)
		var right := _common_changed_pixels(before.outline_right,on.outline_right,1)
		if left < 12 or right < 12:
			return {}
		witness = left+right
	else:
		witness = _common_changed_pixels(before.target,on.target,0)
	if expected_paint and witness < 12:
		_common_probe_detail = {"reason":"insufficient-effect-pixels","observed":witness,"minimum":12}
		return {}
	# Leave saturation at zero; luminance must remain independently adjustable.
	var luma: Dictionary = {}
	if is_color:
		for luma_value: float in [80.0,120.0]:
			_mark_common_probe("luminance-control:"+str(luma_value))
			if not await _common_value(board,"filter_00_05",luma_value):
				return {}
			var saved: Dictionary = board.call("_current")
			if not is_equal_approx(float(saved.attached_effects[0].properties.filter_00_06),0.0):
				_common_probe_detail = {"reason":"stored-saturation-changed","stored":saved.attached_effects[0].properties.filter_00_06}
				return {}
			_mark_common_probe("luminance-draw:"+str(luma_value))
			var lit: Dictionary = await _common_capture(canvas)
			if lit.is_empty() or lit.peer.get_data() != before.peer.get_data():
				return {}
			if not candidate:
				# 934d's figure preview does not implement luminance. Its default-option guard
				# also cancels the still-saved saturation once luminance is no longer 100.
				if lit.target.get_data() != before.target.get_data():
					return {}
				luma[str(int(luma_value))] = 0
				continue
			var count := _common_luma_pixels(before.target,on.target,lit.target,luma_value > 100.0)
			if count < 12:
				return {}
			luma[str(int(luma_value))] = count
	_mark_common_probe("off-control")
	var head := board.find_child("StoryEffectHeading_attached_0",true,false) as Control
	var eye := head.get_node_or_null("StoryHeadingVisible") as BaseButton if head != null else null
	if eye == null or eye.disabled or not eye.is_visible_in_tree():
		return {}
	eye.pressed.emit()
	await process_frame
	_mark_common_probe("off-draw/model")
	var off: Dictionary = await _common_capture(canvas)
	current = board.call("_current")
	var unchanged: Dictionary = board.get("shot").duplicate(true)
	_by_id(unchanged.tracks,entry.id).erase("attached_effects")
	if off.is_empty() or off.target.get_data() != before.target.get_data() or off.peer.get_data() != before.peer.get_data() \
			or current.attached_effects[0].enabled or unchanged != before_model:
		return {}
	return {"changed_pixels":witness,"luminance_pixels":luma,"off_back_to_source":true,"peer_unchanged":true,
		"shadow_ink_and_opposite_unchanged":is_shadow and expected_paint,
		"outline_both_sides_silhouette":is_outline and expected_paint,"stock_no_paint":not expected_paint,
		"stock_luma_drops_grayscale":old_visible,"other_tracks_unchanged":true}

func _common_value(board: Control, key: String, value: float, row := 0) -> bool:
	var spin := board.find_child("StoryPropertyValue_attached_%d_%s" % [row,key],true,false) as SpinBox
	if spin == null or not spin.is_visible_in_tree() or not spin.editable:
		_common_probe_detail = {"reason":"value-control-unavailable","key":key,"row":row,"exists":spin!=null,
			"visible":spin.is_visible_in_tree() if spin!=null else false,"editable":spin.editable if spin!=null else false}
		return false
	spin.value = value
	await process_frame
	var current: Dictionary = board.call("_current")
	var rows: Array = current.get("attached_effects",[])
	var matching := rows.size() > row and is_equal_approx(float(rows[row].properties[key]),value)
	if not matching:
		_common_probe_detail = {"reason":"value-not-stored","key":key,"row_count":rows.size(),"expected":value,
			"actual":rows[row].properties.get(key) if rows.size()>row else null}
	return matching

func _common_capture(canvas: Control) -> Dictionary:
	if canvas == null or not canvas.is_visible_in_tree():
		_common_probe_detail = {"reason":"canvas-unavailable","exists":canvas!=null}
		return {}
	# The first completed draw makes the static shared surface ready. The next
	# draw contains the final Canvas output requested by the ready callback.
	for _draw_index: int in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		_common_probe_detail = {"reason":"root-image-empty","window":str(root.size),"viewport":str(root.get_visible_rect())}
		return {}
	var stage_logical: Transform2D = canvas.get_global_transform_with_canvas() * canvas.call("_stage_view")
	var viewport_final: Transform2D = canvas.get_viewport().get_final_transform()
	# Root image is physical pixels; project every existing canvas-space ROI once.
	var stage := viewport_final * stage_logical
	var target := Rect2i(stage * TARGET_CROP)
	var peer := Rect2i(stage * NEIGHBOR_CROP)
	var frame := Rect2i(Vector2i.ZERO,img.get_size())
	# The former logical-only point is diagnostic evidence, never a grading location.
	var logical_only: Vector2i = Vector2i(stage_logical * NEIGHBOR_CROP.get_center())
	_common_probe_detail = {"image":str(frame),"target":str(target),"peer":str(peer),
		"canvas":str(canvas.get_global_rect()),"viewport":str(root.get_visible_rect()),"stage_physical":str(stage),
		"stage_logical":str(stage_logical),"viewport_final":str(viewport_final),"logical_only_peer_point":str(logical_only),
		"logical_only_peer_rgba":img.get_pixelv(logical_only).to_html() if frame.has_point(logical_only) else ""}
	if target.size.x < 40 or target.size.y < 40 or peer.size.x < 4 or not frame.encloses(target) or not frame.encloses(peer):
		_common_probe_detail["reason"] = "first-image-ROI"
		return {}
	var capture: Dictionary = {"target":img.get_region(target),"peer":img.get_region(peer)}
	for entry: Array in [["cast",SHADOW_CROP],["ink",SOURCE_INK_CROP],["opposite",OPPOSITE_CROP],
			["outline_left",OUTLINE_LEFT_CROP],["outline_right",OUTLINE_RIGHT_CROP]]:
		var zone: Rect2i = Rect2i(stage * Rect2(entry[1]))
		if not frame.encloses(zone) or not zone.has_area():
			_common_probe_detail = {"reason":"extra-image-ROI","region":String(entry[0]),"rect":str(zone),"image":str(frame)}
			return {}
		capture[String(entry[0])] = img.get_region(zone)
	return capture

func _blue_peer(img: Image) -> bool:
	var px := img.get_pixel(img.get_width() >> 1,img.get_height() >> 1)
	return px.b - px.r > 0.15

func _common_luma_pixels(source: Image, neutral: Image, paint: Image, brighter: bool) -> int:
	if source.get_size() != paint.get_size() or neutral.get_size() != paint.get_size() \
			or source.get_format() != paint.get_format() or neutral.get_format() != paint.get_format():
		return -1
	var changed := 0
	for y: int in source.get_height():
		for x: int in source.get_width():
			if source.get_pixel(x,y).r-source.get_pixel(x,y).b <= 0.18:
				continue
			var before := neutral.get_pixel(x,y)
			if (absf(before.r-before.b)+absf(before.g-before.b)) >= 0.05:
				continue
			var after := paint.get_pixel(x,y)
			if (absf(after.r-after.b)+absf(after.g-after.b)) >= 0.09:
				return -1
			var delta := after.get_luminance() - before.get_luminance()
			if (delta > 0.015 and brighter) or (delta < -0.015 and not brighter):
				changed += 1
	return changed

func _common_changed_pixels(old: Image, paint: Image, silhouette: int) -> int:
	if old.get_size() != paint.get_size() or old.get_format() != paint.get_format():
		return -1
	var changed := 0
	for y: int in old.get_height():
		for x: int in old.get_width():
			var before := old.get_pixel(x,y)
			var after := paint.get_pixel(x,y)
			if silhouette != 0:
				if maxf(absf(before.r-before.g),absf(before.g-before.b)) < 0.025 \
						and before.r > 0.65 and minf(silhouette*(after.r-before.r),\
							minf(silhouette*(after.g-before.g),silhouette*(after.b-before.b))) > 0.035:
					changed += 1
			elif before.r-before.b > 0.18 and (absf(after.r-after.b)+absf(after.g-after.b)) < 0.09 \
					and maxf(absf(before.r-after.r),absf(before.b-after.b)) > 0.15:
				changed += 1
	return changed

func _common_menu(board: Control, entry: Dictionary) -> int:
	var inspector: Variant = board.get("_inspector")
	var plus := inspector.get("effects") as Button if inspector != null else null
	if plus == null or plus.disabled or not plus.is_visible_in_tree():
		_common_probe_detail = {"reason":"plus-unavailable","exists":plus!=null,
			"disabled":plus.disabled if plus!=null else false,"visible":plus.is_visible_in_tree() if plus!=null else false}
		return -1
	plus.pressed.emit()
	await process_frame
	var menu: PopupMenu
	for popup: PopupMenu in root.find_children("StoryInspectorMenu","PopupMenu",true,false):
		if popup.visible and not popup.is_queued_for_deletion():
			if menu != null:
				_common_probe_detail = {"reason":"multiple-visible-inspector-menus"}
				return -1
			menu = popup
	if menu == null:
		_common_probe_detail = {"reason":"named-popup-not-visible"}
		return -1
	var branch := _index(menu,String(entry.group))
	var child := menu.get_node_or_null(menu.get_item_submenu(branch)) as PopupMenu if branch >= 0 else null
	if child == null:
		_common_probe_detail = {"reason":"missing-group","wanted":entry.group,"branch":branch}
		return -1
	var slot := _effect_label_including_disabled(child,String(entry.effect))
	if slot < 0:
		_common_probe_detail = {"reason":"missing-or-ambiguous-effect","wanted":entry.effect,"entries":child.item_count}
		return -1
	var enabled := not child.is_item_disabled(slot)
	if not enabled:
		_common_probe_detail = {"reason":"effect-disabled","wanted":entry.effect,"menu_item_id":child.get_item_id(slot)}
	child.index_pressed.emit(slot)
	menu.hide()
	await process_frame
	return int(enabled)

# The inherited _index intentionally skips disabled items. Here observing a
# disabled ordinary menu leaf, and its rejected signal, is a required control.
func _effect_label_including_disabled(menu: PopupMenu, label: String) -> int:
	var index := -1
	for i: int in menu.item_count:
		if menu.get_item_text(i) == label:
			if index >= 0:
				return -1
			index = i
	return index


# Do not alter the five P0 comparisons above. Use that same Board, plus its
# existing image colour row saved OFF by _common_case. Nothing is saved to a project.
func _common_chain_case(board: Control) -> Dictionary:
	board.call("select_track",2)
	board.call("seek",0.3)
	var canvas := board.get("_canvas") as Control
	var original: Dictionary = await _common_capture(canvas)
	if original.is_empty() or not await _common_eye(board,0,true):
		return {}
	var colour: Dictionary = await _common_capture(canvas)
	if colour.is_empty() or _common_changed_pixels(original.target,colour.target,0)<12 \
			or colour.peer.get_data() != original.peer.get_data() or await _common_menu(board,CASES[3]) != 1:
		return {}
	if not await _common_value(board,"effect_25_01",85.0,1):
		return {}
	var shadow: Dictionary = await _common_capture(canvas)
	if shadow.is_empty() or shadow.ink.get_data()!=colour.ink.get_data() \
			or shadow.peer.get_data()!=colour.peer.get_data() or shadow.opposite.get_data()!=colour.opposite.get_data():
		return {}
	var shadow_pixels := _common_changed_pixels(colour.cast,shadow.cast,-1)
	if shadow_pixels < 12 or not await _common_eye(board,1,false):
		return {}
	var after_shadow_off: Dictionary = await _common_capture(canvas)
	if after_shadow_off.is_empty() or after_shadow_off.target.get_data()!=colour.target.get_data() \
			or after_shadow_off.peer.get_data()!=colour.peer.get_data():
		return {}
	# Existing OFF shadow is preserved while a third row is added. Its disabled
	# state must not be silently copied into, or switched by, the new operation.
	var before_outline: Dictionary = board.call("_current").duplicate(true)
	if await _common_menu(board,CASES[4]) != 1 or not await _common_value(board,"effect_23_01",9.0,2):
		return {}
	var current: Dictionary = board.call("_current")
	var rows: Array = current.get("attached_effects",[])
	if rows.size()!=3 or rows[0]!=before_outline.attached_effects[0] or rows[1]!=before_outline.attached_effects[1] \
			or rows[0].properties.filter_00_06!=0.0 or rows[1].enabled or rows[2].filter_name!=COMMON_OUTLINE:
		return {}
	var outline: Dictionary = await _common_capture(canvas)
	if outline.is_empty() or outline.ink.get_data()!=colour.ink.get_data() or outline.peer.get_data()!=colour.peer.get_data():
		return {}
	var left := _common_changed_pixels(colour.outline_left,outline.outline_left,1)
	var right := _common_changed_pixels(colour.outline_right,outline.outline_right,1)
	if left<12 or right<12 or not await _common_eye(board,2,false):
		return {}
	var after_outline_off: Dictionary = await _common_capture(canvas)
	if after_outline_off.is_empty() or after_outline_off.target.get_data()!=colour.target.get_data() \
			or after_outline_off.peer.get_data()!=colour.peer.get_data():
		return {}
	return {"compatible_active_shape_with_colour":true,"shadow_pixels":shadow_pixels,
		"outline_left_pixels":left,"outline_right_pixels":right,
		"off_rows_preserved":true,"peer_unchanged":true}

func _common_eye(board: Control, index: int, expected: bool) -> bool:
	var heading := board.find_child("StoryEffectHeading_attached_%d" % index,true,false) as Control
	var eye := heading.get_node_or_null("StoryHeadingVisible") as BaseButton if heading!=null else null
	if eye==null or eye.disabled or not eye.is_visible_in_tree():
		return false
	eye.pressed.emit()
	await process_frame
	var selected: Dictionary = board.call("_current")
	var rows: Array = selected.get("attached_effects",[])
	return rows.size()>index and rows[index].enabled==expected

func _common_existing_guard(board: Control) -> bool:
	var seed: Dictionary = board.get("shot").duplicate(true)
	# It is a valid historical row on an existing PNG, but not in the common three.
	var older := {"kind":FadeAttached.Filters.EFFECT,"enabled":true}
	FadeAttached.Filters.initialize(older,"グラデーション")
	_by_id(seed.tracks,"cc_image")["attached_effects"] = [older]
	board.call("edit_shot",seed)
	board.call("select_track",2)
	board.call("seek",0.3)
	await process_frame
	var before: Dictionary = board.get("shot").duplicate(true)
	if await _common_menu(board,CASES[3])!=0 or board.get("shot")!=before:
		return false
	# A direct request cannot bypass the same guard.
	var target: Dictionary = board.call("_current")
	var history := int(board.call("get_edit_history").get("position",-1))
	FadeAttached.append(board,target,COMMON_SHADOW)
	if board.get("shot")!=before or int(board.call("get_edit_history").get("position",-2))!=history:
		return false
	if not await _common_eye(board,0,false):
		return false
	var inactive: Dictionary = board.call("_current").duplicate(true).attached_effects[0]
	if await _common_menu(board,CASES[3])!=1:
		return false
	var current: Dictionary = board.call("_current")
	var rows: Array = current.get("attached_effects",[])
	if rows.size()!=2 or rows[0]!=inactive or rows[0].enabled or rows[1].filter_name!=COMMON_SHADOW:
		return false
	# Four enabled editing rows are the budget; OFF old rows are not consumed.
	# Use the same ordinary [+] also here: the official OLD need not expose any candidate API.
	var bounded: Dictionary = board.get("shot").duplicate(true)
	var target_rows: Array = _by_id(bounded.tracks,"cc_image").attached_effects
	for _n: int in 3:
		target_rows.append(rows[1].duplicate(true))
	board.call("edit_shot",bounded)
	board.call("select_track",2)
	board.call("seek",0.3)
	await process_frame
	var four_on: Dictionary = board.get("shot").duplicate(true)
	if await _common_menu(board,CASES[4])!=0 or board.get("shot")!=four_on or not await _common_eye(board,1,false):
		return false
	var three_on: Dictionary = board.get("shot").duplicate(true)
	var old_rows: Array = _by_id(three_on.tracks,"cc_image").attached_effects
	if await _common_menu(board,CASES[4])!=1:
		return false
	var after: Dictionary = board.get("shot").duplicate(true)
	var new_rows: Array = _by_id(after.tracks,"cc_image").attached_effects
	if new_rows.size()!=old_rows.size()+1 or new_rows.back().filter_name!=COMMON_OUTLINE or not new_rows.back().enabled:
		return false
	new_rows.pop_back()
	return after==three_on
