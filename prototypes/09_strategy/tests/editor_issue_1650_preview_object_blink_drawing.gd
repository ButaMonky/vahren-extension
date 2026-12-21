extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Menu := preload("res://scripts/strategy/cutscene_effect_menu.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Alpha := preload("res://scripts/strategy/cutscene_object_alpha_effects.gd")
const RATE := "effect_75_01"
const DUTY := "effect_75_02"
var successes := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	if value:
		successes += 1
	else:
		failures += 1
		print("失敗: ",label)

func find_leaf(menu: PopupMenu, title: String) -> Dictionary:
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child != null:
			var result := find_leaf(child,title)
			if not result.is_empty():
				return result
		elif menu.get_item_text(i) == title:
			return {"menu":menu,"index":i}
	return {}

func snapshot(canvas: Control, id: String) -> Dictionary:
	for item: Dictionary in canvas._pose.portraits:
		if item.id == id:
			return item.pose.duplicate(true)
	return {}

func opacity(canvas: Control, id: String) -> float:
	return float(snapshot(canvas,id).get("opacity",-1.0))

func track_figure() -> Dictionary:
	return {"id":"focus","kind":"frame_clip","layer":1,"start":0.0,"end":2.0,
		"figure":{"type":"四角形","rounded":false},
		"properties":{"x":900.0,"y":500.0,"scale":1.0,"figure_size":120.0,
			"figure_line":4000.0,"color":"#d0603080","opacity":0.5}}

func frame_is_invariant(board: Control, id: String, before: Dictionary, label: String) -> void:
	var shown := snapshot(board._canvas,id)
	shown.erase("opacity")
	check(shown == before, label+" pose RGB/geometry unchanged")
	check(board.time == .75 and board._canvas.seconds == .75 and not board._playing,
		label+" stopped public preview retains its clock")

func settle() -> void:
	await process_frame
	await process_frame

func exercise(png: bool, file: String) -> void:
	var label := "PNG" if png else "図形"
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":2.0,"layer_order":"free","tracks":[] if png else [track_figure()]})
	if png:
		board._import_dropped_media(PackedStringArray([ProjectSettings.globalize_path(file)]))
		await settle()
		check(board.shot.tracks.size()==1 and board._current().get("kind")== "portrait",label+" normal drop creates a still portrait")
	else:
		board.select_track(0)
	if board._current().is_empty():
		check(false,label+" track unavailable")
		board.free()
		return
	var id: String = board._current().id
	var menu := Menu.build(board,board._current())
	var leaf := find_leaf(menu,"点滅")
	var introduction := find_leaf(menu,"点滅して登場")
	check(not leaf.is_empty() and not introduction.is_empty() and (leaf.menu != introduction.menu or leaf.index != introduction.index),label+" two separate existing menu leaves")
	if leaf.is_empty():
		menu.free()
		board.free()
		return
	check(not (leaf.menu as PopupMenu).is_item_disabled(leaf.index),label+" existing point blink menu item enabled")
	(leaf.menu as PopupMenu).index_pressed.emit(leaf.index)
	menu.free()
	await settle()
	var track: Dictionary=board._current()
	var effects: Array=track.get("attached_effects",[])
	check(track.id==id and effects.size()==1 and effects[0].filter_name=="点滅" and effects[0].kind=="effect_band",label+" saved one correct attached effect")
	if effects.is_empty():
		board.free()
		return
	check(effects[0].properties == {RATE:1.0,DUTY:50.0,"effect_75_03":100.0,"effect_75_04":75.0},label+" four official EX defaults")
	var cue := board._fields.find_child("StoryPropertyValue_attached_0_"+DUTY,true,false) as SpinBox
	check(cue!=null and cue.value==50.0,label+" actual duty inspector field")
	if not cue:
		board.free()
		return
	var clean_view: Dictionary=board.shot.duplicate(true)
	board.seek(.25)
	var lit := opacity(board._canvas,id)
	var capture := snapshot(board._canvas,id)
	capture.erase("opacity")
	var band_a := float(Cuts.sample(board.shot,.25).portraits[0].pose.opacity)
	check(lit==band_a and lit>0.0,label+" lit state preserves sampled alpha")
	board.seek(.55)
	var middle := opacity(board._canvas,id)
	check(is_equal_approx(middle,band_a*0.4658666666666667),label+" EDIT_MIDDLE_ALPHA expected="+str(band_a*.4658666666666667)+" actual="+str(middle))
	board.seek(.75)
	var dark := opacity(board._canvas,id)
	check(is_zero_approx(dark),label+" EDIT_OFF_ALPHA expected=0 actual="+str(dark))
	check(Cuts.sample(board.shot,.75).portraits[0].pose.opacity==band_a and board.shot==clean_view,label+" underlying sample and document unchanged")
	frame_is_invariant(board,id,capture,label)
	var player := Canvas.new()
	root.add_child(player)
	player.present(board.shot)
	player.seek(.75)
	# AviUtl2 と同じく、ゲーム内の再生でも同じ点滅がかかる。
	check(is_zero_approx(opacity(player,id)),label+" shared/player canvas blinks the same")
	player.free()

	var h: int=board._history_position
	cue.value=100.0
	await settle()
	check(board._history_position==h+1 and board._current().attached_effects[0].properties[DUTY]==100.0,
		label+" actual EDIT once/history once")
	check(opacity(board._canvas,id)==band_a,label+" duty 100 at the same interior time is lit")
	check(board.undo_edit(),label+" existing Undo")
	await settle()
	check(is_zero_approx(opacity(board._canvas,id)),label+" EDIT_UNDO_ALPHA expected=0 actual="+str(opacity(board._canvas,id)))
	check(board._history_position==h and board.shot==clean_view,label+" Undo restores saved fields/one step")
	check(board.redo_edit(),label+" existing Redo")
	await settle()
	check(opacity(board._canvas,id)==band_a and board._history_position==h+1,label+" Redo restores equivalent preview/one step")
	frame_is_invariant(board,id,capture,label)
	print("BLINK_STATE ",label," alpha=",band_a,"/",lit,"/",middle,"/",dark," history=",h)
	board.free()
	await settle()


func effect(duty := 50.0, speed := 1.0) -> Dictionary:
	return {"kind":"effect_band","filter_name":"点滅","enabled":true,"filter_options":{},
		"properties":{RATE:speed,DUTY:duty,"effect_75_03":100.0,"effect_75_04":75.0}}


func two_tracks(left: Dictionary, right: Dictionary, with_right := true) -> Dictionary:
	return {"duration":2.0,"layer_order":"free","tracks":[left,right] if with_right else [left]}


func extra_cases() -> void:
	var base := track_figure()
	var frame: Control = load("res://scripts/strategy/cutscene_preview_canvas.gd").new()
	root.add_child(frame)
	var same := base.duplicate(true)
	same.attached_effects = [effect()]
	var work := two_tracks(same,{},false)
	frame.present(work)
	frame.seek(.55)
	var alpha := opacity(frame,"focus")
	var surfaces := frame.get_children().filter(func(n: Node) -> bool: return n is SubViewport).size()
	var frozen := work.duplicate(true)
	var unchanged := 0
	for i in range(350):
		var next: Dictionary=frame._sample_frame(frame.shot,.55,[],[],false,true)
		if not frame._apply_frame(next,frame._composition_resolution(next.count)):
			unchanged += 1
	check(unchanged==350 and work==frozen and opacity(frame,"focus")==alpha,
		"同じ時刻350回で描画更新なし、減衰を積み重ねない")
	check(frame.get_children().filter(func(n: Node) -> bool: return n is SubViewport).size()==surfaces
		and frame._composition_count==0,"点滅に合成面を追加しない")
	var shifted: Dictionary=frame._sample_frame(frame.shot,.7,[],[],false,true)
	var changed: bool=frame._apply_frame(shifted,frame._composition_resolution(shifted.count))
	check(is_zero_approx(opacity(frame,"focus")) and changed,"時間が変わると新しい透明度で描く")
	var split: Dictionary = Cuts.split_track(work,0,.4,"right_serial")
	check(split.problem.is_empty(),"既存の帯分割: "+String(split.problem))
	if split.problem.is_empty():
		var right: Dictionary = split.shot.tracks[1]
		check(Cuts.key_origin(right)==0.0,"右の帯も元の位相起点を保持")
		frame.present(split.shot)
		frame.seek(.55)
		check(is_equal_approx(opacity(frame,right.id),.2329333333333333),"分割後も同じ位相の画素αを準備")
	for p: Vector2 in [Vector2(0,0),Vector2(50,0),Vector2(100,0),Vector2(0,1),Vector2(100,1)]:
		var this := base.duplicate(true)
		this.attached_effects=[effect(p.x,p.y)]
		frame.present(two_tracks(this,{},false))
		frame.seek(.75)
		var want := 0.0 if p==Vector2(0,1) else .5
		check(is_equal_approx(opacity(frame,"focus"),want),"速度0・点滅割合の端点 "+str(p))
	for kind: String in ["disabled","separate","wait","framebuffer","group","mixed"]:
		var this := same.duplicate(true)
		var other := {}
		match kind:
			"disabled": this.attached_effects[0].enabled=false
			"separate": this.attached_effects[0].filter_name="点滅して登場"
			"group": other={"id":"controller","kind":"group_control","layer":2,"start":0.0,"end":1.0,"properties":{"layers":1.0}}
			"mixed": this.attached_effects.push_back(effect())
			"framebuffer": other={"id":"capture","kind":"frame_clip","layer":2,"start":0.25,"end":1.5,
				"frame_source":{"type":"frame_buffer","keep_alpha":true,"clear_buffer":false},"properties":{"x":1280.0,"y":540.0,"scale":1.0}}
		var scene := two_tracks(this,other,not other.is_empty())
		if kind=="wait":
			scene.markers=[{"kind":"stop","time":.5}]
		frame.present(scene)
		frame.seek(.75)
		# AviUtl2 では待ち・グループ制御・別の物・複数の点滅があっても同じ式でかかる。無効なものだけはかからない。
		var want := .5
		match kind:
			"separate": want = .5 * Alpha.blink_entry(1.0, 1.0, false, .75, 2.0)
			"disabled": want = .5
			_: want = 0.0
		check(is_equal_approx(opacity(frame,"focus"),want),kind+" 点滅は AviUtl2 と同じにかかる want="+str(want)+" actual="+str(opacity(frame,"focus")))
	var other := base.duplicate(true)
	other.id="fade";other.layer=2;other.end=1.0
	other.attached_effects=[{"kind":"effect_band","filter_name":"フェード","enabled":true,"filter_options":{},
		"properties":{"effect_57_01":1.0,"effect_57_02":0.0}}]
	frame.present(two_tracks(same,other))
	frame.seek(.75)
	check(is_zero_approx(opacity(frame,"focus")) and is_equal_approx(opacity(frame,"fade"),.375),
		"別帯の既存フェードと独立")
	frame._inside_composition=true
	frame.present(work)
	frame.seek(.75)
	check(is_zero_approx(opacity(frame,"focus")),"子画面の中の物にも点滅がかかる")
	frame.free()
	await settle()


func pixels(file: String) -> void:
	var probe := GDScript.new()
	probe.source_code = 'extends "res://scripts/strategy/cutscene_preview_canvas.gd"\nfunc draws_opaque_backdrop() -> bool:\n\treturn false\n'
	var loaded := probe.reload()==OK
	check(loaded,"internal transparent GPU-only canvas")
	if not loaded:
		return
	var figure := track_figure()
	var portrait := {"id":"png","kind":"portrait","source":file,"layer":1,"start":0.0,"end":2.0,
		"properties":{"x":900.0,"y":500.0,"scale":6.0,"opacity":.5}}
	for ext: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768)]:
		var vp := SubViewport.new()
		vp.transparent_bg=true
		vp.disable_3d=true
		vp.size=ext
		vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
		root.add_child(vp)
		var preview: Control = probe.new()
		vp.add_child(preview)
		preview.size=Vector2(ext)
		for t: Dictionary in [figure,portrait]:
			var has_hole: bool=t.id=="png"
			var label: String=t.id+" "+str(ext)
			var inside := Vector2(900,500) if not has_hole else Vector2(927,440)
			var hole := Vector2(700,310) if not has_hole else Vector2(876,428)
			var blank := await capture(preview,vp,{"duration":2.0,"layer_order":"free","tracks":[]},.25,inside,hole)
			var band := t.duplicate(true)
			band.attached_effects=[effect()]
			var doc := two_tracks(band,{},false)
			var on := await capture(preview,vp,doc,.25,inside,hole)
			var mid := await capture(preview,vp,doc,.55,inside,hole)
			var off := await capture(preview,vp,doc,.75,inside,hole)
			check(not (on.is_empty() or mid.is_empty() or off.is_empty() or blank.is_empty()),label+" actual viewport images")
			if on.is_empty() or mid.is_empty() or off.is_empty() or blank.is_empty():
				continue
			check(abs(on[0].a8-64)<=1 and abs(mid[0].a8-30)<=1 and off[0].a8==0,
				label+" gpu original half alpha 64→30→0")
			check(blank[0].a8==0 and blank[1].a8==0 and on[1].a8==0 and mid[1].a8==0 and off[1].a8==0,
				label+" hole/outside stays transparent")
			check(on[2]==blank[2]+1 and mid[2]==blank[2]+1 and off[2]<=blank[2]+1 and preview._composition_count==0,
				label+" existing drawing path, no extra surface")
			if on[0].a8>0 and mid[0].a8>0:
				var a: Color=on[0]
				var b: Color=mid[0]
				check(Vector3(a.r,a.g,a.b).distance_to(Vector3(b.r,b.g,b.b)*(a.a/b.a))<=.02,
					label+" RGB/alpha compositing no extra alpha multiplication")
			print("BLINK_DRAW ",label," rgba=", [on[0].to_html(true),mid[0].to_html(true),off[0].to_html(true)],
				" hole=", [on[1].a8,mid[1].a8,off[1].a8]," calls=", [blank[2],on[2],mid[2],off[2]])
		vp.free()
		await process_frame


func capture(preview: Control, vp: SubViewport, doc: Dictionary, at: float, inside: Vector2, hole: Vector2) -> Array:
	preview.present(doc)
	preview.seek(at)
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	if not image or image.is_empty() or image.get_size()!=vp.size or preview.get_viewport()!=vp:
		return []
	var view: Transform2D=preview.get_global_transform_with_canvas()*preview._stage_view()
	var a:=Vector2i((view*inside).round())
	var b:=Vector2i((view*hole).round())
	var bounds:=Rect2i(Vector2i.ZERO,image.get_size())
	if a==b or not bounds.has_point(a) or not bounds.has_point(b):
		return []
	return [image.get_pixelv(a),image.get_pixelv(b),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)]


func glow_model() -> void:
	var frame: Control = load("res://scripts/strategy/cutscene_preview_canvas.gd").new()
	root.add_child(frame)
	var band := track_figure()
	band.attached_effects = [effect()]
	var flash := {"id":"glow","kind":"region_glow","layer":2,"start":0.0,"end":1.0,
		"region":{"x":0.0,"y":0.0,"width":1920.0,"height":1080.0},
		"properties":{"strength":70.0,"threshold":45.0}}
	var scene := two_tracks(band,flash)
	frame.present(scene)
	frame.seek(.75)
	check(frame._has_glow(frame._pose.glow_regions) and is_equal_approx(opacity(frame,"focus"),.5),
		"実発光が有効な場面では点滅を重ねない")
	await settle()
	frame.present({"duration":2.0,"layer_order":"free","tracks":[]})
	await settle()
	frame.queue_free()
	await settle()


func run() -> void:
	var flags := OS.get_cmdline_user_args()
	var draw := flags == PackedStringArray(["--pixels"])
	var glow := flags == PackedStringArray(["--glow-model"])
	if (not flags.is_empty() and not draw and not glow) or preload("res://scripts/strategy/cutscene_scene_values.gd").RATE_DEFAULT!=60.0 \
			or (draw and (DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" \
				or RenderingServer.get_current_rendering_method()!="gl_compatibility")):
		print("BLINK_STOP: invalid mode, project clock or GPU renderer")
		quit(3)
		return
	root.gui_embed_subwindows=true
	var file := "user://dot3-blink-private-%d.png" % OS.get_process_id()
	var img := Image.create_empty(24,20,false,Image.FORMAT_RGBA8)
	img.fill(Color8(175,69,139,128))
	img.fill_rect(Rect2i(7,7,3,3),Color.TRANSPARENT)
	check(img.save_png(file)==OK,"generated real private alpha PNG")
	if draw:
		await pixels(file)
		await glow_model()
	elif glow:
		await glow_model()
	else:
		await exercise(false,file)
		await exercise(true,file)
		await extra_cases()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for i in range(6):
		await process_frame
	print("点滅の編集下見 成功 %d 件、失敗 %d 件" % [successes,failures])
	quit(0 if failures==0 else 1)
