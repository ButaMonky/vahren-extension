# #1650 の付加反転を、普通PNGと図形の既存操作・描画入口から確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Preview := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const MARK := "_preview_orientation_flip"
const CLIP_MARK := "_preview_rectangular_clip"
const H := "左右反転"
const V := "上下反転"
const AT := 0.5
const PATH := "user://orientation-flip-focused.png"
const HELP := "res://scripts/strategy/cutscene_preview_orientation_flip.gd"
const PNG_POINTS := [Vector2(16,12), Vector2(48,12), Vector2(16,36), Vector2(48,36)]
var passes := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, title: String) -> void:
	if ok:
		passes += 1
	else:
		failures += 1
		print("失敗: ", title)


func _effect(bits: int) -> Dictionary:
	var result := {"kind":"effect_band", "enabled":true}
	Attached.Filters.initialize(result,"反転")
	result.filter_options[H] = bool(bits & 1)
	result.filter_options[V] = bool(bits & 2)
	return result


func _fade() -> Dictionary:
	var result := {"kind":"effect_band", "enabled":true}
	Attached.Filters.initialize(result,"フェード")
	result.properties["effect_57_01"] = 1.0
	return result


func _figure(id: String, x: float, bits: int, shape := "三角形") -> Dictionary:
	return {"id":id, "kind":Cuts.FRAME_CLIP, "figure":{"type":shape}, "layer":2, "start":0.0, "end":2.0,
		"properties":{"x":x, "y":540.0, "scale":2.0, "opacity":0.5, "figure_size":64.0,
			"figure_line":4000.0, "color":"af458b80"}, "attached_effects":[] if bits == 0 else [_effect(bits)]}


func _image(bits: int, rotation := 0.0) -> Dictionary:
	return {"id":"png", "kind":"portrait", "layer":1, "start":0.0, "end":2.0, "source":PATH,
		"properties":{"x":720.0, "y":550.0, "scale":2.0, "opacity":0.5, "rotation":rotation},
		"attached_effects":[] if bits == 0 else [_effect(bits)]}


func _doc(tracks: Array) -> Dictionary:
	return {"duration":2.0, "layer_order":"free", "tracks":tracks}


func _mark(canvas: Control, index := 0) -> int:
	return int(canvas._pose.portraits[index].pose.get(MARK, 0))


func _at(canvas: Control, tracks: Array) -> void:
	canvas.present(_doc(tracks))
	canvas.seek(AT)


# PNGの既存取込、チェック、Undo/Redoの信号を通す。
func _editor() -> void:
	var board := Board.new()
	root.add_child(board)
	board.edit_shot(_doc([]))
	board._import_dropped_media(PackedStringArray([ProjectSettings.globalize_path(PATH)]))
	await process_frame
	await process_frame
	_check(board._current().get("kind") == "portrait", "普通PNGの既存ドロップ入口")
	if board._current().get("kind") != "portrait":
		board.free()
		return
	board.seek(AT)
	var original: Dictionary = board._canvas._pose.portraits[0].pose.duplicate(true)
	var tex: Texture2D = board._canvas._texture(board._canvas._pose.portraits[0].source)
	Attached.append(board,board._current(),"反転")
	await process_frame
	var horizontal := board._fields.find_child("StoryFilter_attached_0_"+H,true,false) as BaseButton
	var vertical := board._fields.find_child("StoryFilter_attached_0_"+V,true,false) as BaseButton
	_check(horizontal != null and vertical != null,"既存チェック欄")
	if horizontal != null and vertical != null:
		_check(_mark(board._canvas)==0 and not horizontal.button_pressed and not vertical.button_pressed,"既定は変更なし")
		horizontal.button_pressed = true
		await process_frame
		_check(_mark(board._canvas)==1, "停止中に左／右")
		vertical.button_pressed = true
		await process_frame
		_check(_mark(board._canvas)==3, "同時反転")
		var copy: Dictionary = board._canvas._pose.portraits[0].pose.duplicate()
		copy.erase(MARK)
		_check(copy==original and is_same(tex,board._canvas._texture(board._canvas._pose.portraits[0].source)),
			"元の姿勢とテクスチャ保持")
		_check(board.time==AT and board._canvas.seconds==AT and not board._playing,"時刻と停止を維持")
		_check(board.undo_edit(),"既存Undo")
		await process_frame
		_check(_mark(board._canvas)==1,"Undoは上下だけ解除")
		_check(board.redo_edit(),"既存Redo")
		await process_frame
		_check(_mark(board._canvas)==3,"Redoは再度両方")
	board.free()


func _conditions() -> void:
	var c := Preview.new()
	root.add_child(c)
	c.size = Vector2(1920,1080)
	for b in range(4):
		_at(c,[_image(b)])
		_check(_mark(c)==b,"通常PNGの判定 "+str(b))
		_at(c,[_figure("figure",920,b)])
		_check(_mark(c)==b,"通常図形の判定 "+str(b))
	for region_name: String in ["グロー", "矩形", "白黒"]:
		var fx := {"id":"other", "kind":Cuts.REGION_GLOW, "layer":3, "start":0.0, "end":2.0,
			"region":{"x":1400.0,"y":650.0,"width":300.0,"height":210.0},
			"properties":{"strength":100.0,"radius":12.0,"threshold":25.0,"feather":0.0}}
		if region_name == "矩形":
			var clip := {"kind":"effect_band","enabled":true}
			Attached.Filters.initialize(clip,"クリッピング")
			clip.properties["filter_07_03"] = 4.0
			var second := _figure("clipped",1200,0)
			second.attached_effects = [clip]
			_at(c,[_image(1),second])
			_check(_mark(c)==1 and _mark(c,1)==0 and c._pose.portraits[1].pose.has(CLIP_MARK),
				"別帯の矩形調整あり、両画面の印は独立")
		else:
			if region_name == "白黒":
				fx.kind=Cuts.REGION_GRAYSCALE
			_at(c,[_image(1),fx])
			_check(_mark(c)==0,region_name+"特殊合成は従来表示")
			if region_name=="グロー":
				_check(is_instance_valid(c._glow_scene),"既存発光の描画経路は有効")
	var fading := _figure("fading",1260,0)
	fading.attached_effects = [_fade()]
	_at(c,[_image(1),fading])
	_check(_mark(c)==1 and _mark(c,1)==0 and is_equal_approx(c._pose.portraits[1].pose.opacity,0.25),
		"別帯は従来のフェードだけ")
	for label: String in ["無効", "RGB", "色相", "透明度", "型", "項目欠落", "複数", "背景", "別合成"]:
		var t := _image(1)
		var fx: Dictionary = t.attached_effects[0]
		match label:
			"無効": fx.enabled=false
			"RGB": fx.filter_options["輝度反転"]=true
			"色相": fx.filter_options["色相反転"]=true
			"透明度": fx.filter_options["透明度反転"]=true
			"型": fx.filter_options[H]=1
			"項目欠落": fx.filter_options.erase(V)
			"複数": t.attached_effects.append(_fade())
			"背景": t=_figure("bg",720,1,"背景")
			"別合成": t["blend"]="add"
		# 壊れた外部値は他の正式試験でも拒否を確認。描画入口の保護も別に検査する。
		var doc := _doc([t])
		if label in ["型","項目欠落"]:
			_check(not Cuts.validate(doc).is_empty(),label+"は既存検査で拒否")
			continue
		_at(c,[t])
		_check(_mark(c)==0,label+"は変更なし")
	var track := _image(3)
	_at(c,[track])
	var changed := 0
	var children := c.get_child_count()
	for i in range(350):
		var sample: Dictionary = c._sample_frame(c.shot,AT,[],[],false,true)
		changed += int(c._apply_frame(sample,c._composition_resolution(sample.count)))
	_check(changed==0 and children==c.get_child_count(),"静止350・描画追加0・子の個数維持")
	print("FLIP_IDLE requested=350 updates=",changed," children=",children)
	_check(track.attached_effects[0] == _effect(3) and not track.properties.has(MARK),"元の作品を書き換えない")
	var shared := preload("res://scripts/strategy/cutscene_canvas.gd").new()
	root.add_child(shared)
	shared.size = c.size
	_at(shared,[track])
	_check(_mark(shared)==0,"共有Canvasでは変えない")
	shared.free()
	c.free()


# 同じGPU付加経路は除外しつつ、通常プレビューは実際の透明Viewportで採取する。
func _capture(c: Control, v: SubViewport, tracks: Array, points: Array) -> Array:
	_at(c, tracks)
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	var image := v.get_texture().get_image()
	if image == null or image.is_empty():
		return []
	var view: Transform2D = c._stage_view()
	var colors: Array[Color] = []
	for at: Vector2 in points:
		colors.append(image.get_pixelv(Vector2i((view * at).round())))
	return [colors,v.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)]


# αは直接読み、元の異なる四点のRGBAが軸ごとの順番だけ入れ替わることを確かめる。
func _pixels() -> void:
	var gauge := GDScript.new()
	gauge.source_code = 'extends "res://scripts/strategy/cutscene_preview_canvas.gd"\n' \
		+ 'func draws_opaque_backdrop() -> bool:\n\treturn false\n'
	_check(gauge.reload()==OK,"描画試験用透明な下見")
	if not gauge.can_instantiate():
		return
	for extent: Vector2i in [Vector2i(1920,1080), Vector2i(1366,768)]:
		var v := SubViewport.new()
		v.size=extent
		v.transparent_bg=true
		v.render_target_update_mode=SubViewport.UPDATE_DISABLED
		root.add_child(v)
		var c: Control = gauge.new()
		v.add_child(c)
		c.size=Vector2(extent)
		for rotation: float in [0.0,90.0]:
			var points: Array[Vector2] = []
			for pos: Vector2 in PNG_POINTS:
				points.append(Vector2(720,550)+(2.0*(pos-Vector2(32,48))).rotated(deg_to_rad(rotation)))
			var blank: Array = await _capture(c,v,[],points)
			var base: Array = await _capture(c,v,[_image(0,rotation)],points)
			_check(not blank.is_empty() and not base.is_empty(),"PNGの対照画素")
			if base.is_empty() or blank.is_empty():
				continue
			var alpha: Array = base[0].map(func(pixel: Color) -> int: return pixel.a8)
			_check(alpha[0] >= 60 and alpha[0] <= 68 and alpha[1] >= 125 \
				and alpha[2] >= 28 and alpha[2] <= 36 and alpha[3] == 0 and base[1] == blank[1]+1,
				"PNG元の異なる各α・空より一描画")
			for bits in [1,2,3]:
				var after: Array = await _capture(c,v,[_image(bits,rotation)],points)
				var expected: Array[Color] = []
				for i in range(4):
					expected.append(base[0][i ^ bits])
				_check(not after.is_empty() and after[0]==expected and after[1]==blank[1]+1,
					"PNGのRGBAを正しい軸へ・描画追加なし")
				if not after.is_empty():
					print("FLIP_PNG ",extent," angle=",rotation," bits=",bits," alpha=",alpha," -> ",
						after[0].map(func(pixel: Color) -> int: return pixel.a8)," draw=",after[1]," blank=",blank[1])
		var points := [Vector2(884,500),Vector2(884,578)]
		var blank: Array = await _capture(c,v,[],points)
		var before: Array = await _capture(c,v,[_figure("triangle",920,0)],points)
		var after: Array = await _capture(c,v,[_figure("triangle",920,2)],points)
		_check(not blank.is_empty() and not before.is_empty() and not after.is_empty(),"三角形の空と実画素")
		if not blank.is_empty() and not before.is_empty() and not after.is_empty():
			_check(before[0][0].a8==0 and before[0][1].a8>=60 and before[0][1].a8<=68, "三角形は上だけ透明")
			_check(after[0]==[before[0][1],before[0][0]] and after[1]==before[1] and before[1]==blank[1]+1,
				"図形の上下のRGBAを反転・描画一回")
			print("FLIP_FIGURE ",extent," alpha=",[before[0][0].a8,before[0][1].a8]," -> ",
				[after[0][0].a8,after[0][1].a8]," draw=",after[1]," blank=",blank[1])
		var fade := _figure("fade",1280,0)
		fade.attached_effects=[_fade()]
		var sample := [Vector2(1280,550)]
		var plain := fade.duplicate(true)
		plain.attached_effects=[]
		var fade_full: Array = await _capture(c,v,[_image(0),plain],sample)
		var fade_base: Array = await _capture(c,v,[_image(0),fade],sample)
		var fade_after: Array = await _capture(c,v,[_image(1),fade],sample)
		_check(not fade_full.is_empty() and not fade_base.is_empty() and not fade_after.is_empty() \
			and fade_full[0][0].a8==64 and fade_base[0][0].a8==32 and fade_after==fade_base,
			"別帯の既存フェードはα64→32、反転で変わらない")
		v.free()
		await process_frame


func _run() -> void:
	var png := Image.create_empty(64,48,false,Image.FORMAT_RGBA8)
	png.fill_rect(Rect2i(0,0,32,24),Color8(175,69,139,128))
	png.fill_rect(Rect2i(32,0,32,24),Color8(58,87,215,255))
	png.fill_rect(Rect2i(0,24,32,24),Color8(15,180,42,64))
	png.fill_rect(Rect2i(32,24,32,24),Color8(255,3,91,0))
	_check(png.save_png(PATH)==OK,"αの異なるPNG")
	await _editor()
	_conditions()
	if ResourceLoader.exists(HELP):
		var lib: Script = load(HELP)
		_check(lib.axes([_effect(3)])==3 and lib.axes([_effect(3),_effect(1)])==0,"純粋な軸の判定")
		var broken := _effect(1)
		broken.filter_options[H]="true"
		_check(lib.axes([broken])==0 and lib.axes(null)==0,"直接来た不正な値も通さない")
		var rect := Rect2(-7,-19,14,19)
		var flip: Transform2D = lib.reflection(rect,3)
		_check(flip*rect.position==rect.end and (flip*flip).is_equal_approx(Transform2D.IDENTITY),
			"足位置を持つ元の範囲内だけ反転")
	if "--pixels" in OS.get_cmdline_user_args():
		if DisplayServer.get_name()=="headless":
			print("FLIP_RENDERER_MISSING")
			quit(2)
			return
		await _pixels()
	await process_frame
	print("FLIP_SUMMARY pass=",passes," fail=",failures)
	quit(int(failures != 0))
