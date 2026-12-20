# 「一部を白黒にする」の入力を時刻停止中に変え、実際の下見とコピー範囲を調べる。
# 画素と測定は描画付きで行い、ヘッドレスでは操作・履歴・描画要求だけを確認する。
extends "res://tests/editor_issue_1650_preview_solid_brightness.gd"

const Preview := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const DEF := Rect2(320,240,335,230)
const GRAY_POINTS: Array[Vector2] = [
	Vector2(440,360), Vector2(960,360), Vector2(960,650), Vector2(1300,650),
	Vector2(1770,810), Vector2(1901,1054), Vector2(760,480), Vector2(210,160),
	Vector2(960,815), Vector2(915,655), Vector2(1115,655), Vector2(1540,655)]
const FIELD_NAMES := ["X","Y","Width","Height"]
const FIELD_KEYS := ["x","y","width","height"]
const AT := 1.0
const WARM := 8
const BLOCK := 24

# 通常の編集画面とは別に、αを直接測る面だけ下地の不透明色を外す。
class ClearProbe extends Preview:
	var dirty_calls := 0
	var draws := 0
	func draws_opaque_backdrop() -> bool:
		return false
	func _draw() -> void:
		draws += 1
		super._draw()
	func _apply_frame(f: Dictionary,r: Vector2i,force:=false) -> bool:
		var result := super._apply_frame(f,r,force)
		dirty_calls += int(result)
		return result

var size_target := Vector2i(1920,1080)
var want_pixels := true
var bench := false
var state_count := 0
var stale_count := 0
var rgba_count := 0
var colored_references := 0
var board_surface: SubViewport
var gray_canvas: Playback
var off_colors: Array[Color]=[]

func _settle_board() -> void:
	await process_frame
	await process_frame
	await process_frame

func _field(i: int) -> SpinBox:
	return host._fields.find_child("Grayscale"+FIELD_NAMES[i],true,false) as SpinBox

func _use_fields(box: Rect2) -> void:
	var values := [box.position.x,box.position.y,box.size.x,box.size.y]
	for i in values.size():
		var field := _field(i)
		if _check_field(field,FIELD_NAMES[i]):
			field.value = values[i]
	await _settle_board()

func _check_field(field: SpinBox, name: String) -> bool:
	var found := is_instance_valid(field) and field.is_visible_in_tree()
	_check(found,"実入力の存在 "+name)
	return found

func _alpha_gray(c: Color) -> Color:
	var y := c.r*0.2126+c.g*0.7152+c.b*0.0722
	return Color(y,y,y,c.a)

func _close_rgba(a: Color,b: Color) -> bool:
	return absi(a.r8-b.r8)<=2 and absi(a.g8-b.g8)<=2 and absi(a.b8-b.b8)<=2 and absi(a.a8-b.a8)<=1

func _screen_box(c: Playback, box: Rect2) -> Rect2:
	return c._stage_view()*Rect2(Vector2.ZERO,c.FRAME).intersection(box)

func _pick(c: Playback, img: Image, point: Vector2) -> Color:
	if img==null or img.is_empty():
		return Color(-1,-1,-1,-1)
	var span := c.get_viewport().get_visible_rect().size
	var p := c.get_global_transform_with_canvas()*c._stage_view()*point * (Vector2(img.get_size())/span)
	return img.get_pixelv(Vector2i(p.round())) if Rect2(Vector2.ZERO,Vector2(img.get_size())).has_point(p.round()) else Color(-1,-1,-1,-1)

func _paint(target: SubViewport) -> Image:
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	return target.get_texture().get_image()

func _colors(img: Image) -> Array[Color]:
	var out: Array[Color]=[]
	_check(img!=null and not img.is_empty() and img.get_size()==size_target,"内部ビューポート実画素 "+str(size_target))
	for p: Vector2 in GRAY_POINTS:
		var c:=_pick(gray_canvas,img,p)
		_check(c.a>=0,"サンプルは表示パネル内 "+str(p))
		out.append(c)
	return out

func _rgba(c: Color) -> Array[int]:
	return [c.r8,c.g8,c.b8,c.a8]

func _probe_rect(label: String, box: Rect2, active: bool, initial:=false) -> void:
	state_count+=1
	var should_draw := _screen_box(gray_canvas,box)
	var r: ColorRect = gray_canvas._grayscale_rect
	var back: BackBufferCopy = gray_canvas._grayscale_buffer
	var copy_pixels := (board_surface.get_final_transform()*gray_canvas.get_global_transform_with_canvas()*should_draw).grow(2.0)
	var logical_stage := board_surface.get_visible_rect()
	var display_xf := gray_canvas.get_global_transform_with_canvas()*gray_canvas._stage_view()
	_check(GRAY_POINTS.all(func(point: Vector2) -> bool: return logical_stage.has_point(display_xf*point)),
		label+" 計測点は画面内")
	var live := r.visible==active and back.copy_mode==(BackBufferCopy.COPY_MODE_RECT if active else BackBufferCopy.COPY_MODE_DISABLED)
	var aligned := not active or (Rect2(r.position,r.size).is_equal_approx(should_draw) and back.rect.is_equal_approx(copy_pixels))
	if not aligned:
		stale_count+=1
	_check(live,label+" ON/OFFとコピー不変")
	_check(aligned,label+" 停止したまま矩形とコピー追従")
	_check(host.time==AT and gray_canvas.seconds==AT and host.selected==1,label+" 時刻/選択が不変")
	_check(Board.Cuts.validate(host.shot).is_empty(),label+" 作品検証")
	if want_pixels:
		var cs:=_colors(await _paint(board_surface))
		var codes: Array=[]
		var region := Rect2(Vector2.ZERO,Vector2(1920,1080)).intersection(box)
		for i: int in cs.size():
			var expected := _alpha_gray(off_colors[i]) if active and region.has_point(GRAY_POINTS[i]) else off_colors[i]
			_check(_close_rgba(cs[i],expected),"%s 固定サンプル%d %s→%s"%[label,i,_rgba(cs[i]),_rgba(expected)])
			rgba_count+=1
			codes.append(_rgba(cs[i]))
		print("GRAY_RGBA ",label," ",codes," rect=",str(box))
	if initial:
		_check(aligned,"最初は旧版も正常に表示する")

func _setup() -> bool:
	board_surface=SubViewport.new()
	board_surface.size=size_target
	board_surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(board_surface)
	host=Board.new()
	board_surface.add_child(host)
	host.position=Vector2.ZERO
	host.size=Vector2(size_target)
	host.edit_shot({"duration":4.0,"layer_order":"free",
		"tracks":[_square("cream",1,960,2400,"#e4a34dff",1)]})
	host.select_track(0)
	host.seek(AT)
	host.add_track(Board.Cuts.REGION_GRAYSCALE)
	await _settle_board()
	gray_canvas=host._canvas
	if not is_instance_valid(gray_canvas) or host.shot.tracks.size()!=2:
		return false
	await _use_fields(DEF)
	# 最初の下見だけを更新し、比較する操作中には倍率や時刻を動かさない。
	host._set_preview_percent(host._canvas.editor_percent,Vector2.ZERO)
	await _settle_board()
	var enabled:=host._fields.find_child("GrayscaleEnabled",true,false) as CheckButton
	if enabled==null:
		return false
	enabled.button_pressed=false
	await _settle_board()
	if want_pixels:
		off_colors=_colors(await _paint(board_surface))
		for c: Color in off_colors:
			colored_references+=int(c.a8==255 and absf(c.r-c.b)>0.15)
		_check(colored_references==GRAY_POINTS.size(),"全参照点は枠や無彩色ではなく、同一源の鮮色を読む")
	enabled.button_pressed=true
	await _settle_board()
	host.mark_edit_saved(false)
	return true

func _grouped_drag(box: Rect2) -> void:
	var field:=_field(0)
	var pos: int=host.get_edit_history().position
	var initial:=host.shot.duplicate(true)
	var x:=field.value
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	field.gui_input.emit(click)
	for offset: Vector2 in [Vector2(72,0),Vector2(160,0),Vector2(230,0),Vector2(320,0)]:
		field.value=x+offset.x
		await _settle_board()
		await _probe_rect("ドラッグ中 "+str(offset.x),Rect2(box.position+offset,box.size),true)
	_check(host.get_edit_history().position==pos,"ドラッグ途中のUndoは記録を増やさない")
	click.pressed=false
	field.gui_input.emit(click)
	await _settle_board()
	_check(host.get_edit_history().position==pos+1,"ドラッグのUndoは1回")
	var after:=host.shot.duplicate(true)
	_check(host.undo_edit() and host.shot==initial,"1回Undoで元のデータ")
	await _settle_board()
	await _probe_rect("ドラッグUndo",box,true)
	_check(host.redo_edit() and host.shot==after,"1回Redoで最終データ")
	await _settle_board()
	await _probe_rect("ドラッグRedo",Rect2(box.position+Vector2(320,0),box.size),true)

func _boundary_controls() -> void:
	var invalid:=host.shot.duplicate(true)
	var target: Dictionary=invalid.tracks[1]
	for row: Array in [[0,-1.0],[0,1920.0],[1,-1.0],[1,1080.0],[2,0.0],[3,0.0],[2,NAN],[3,INF]]:
		var key: String=FIELD_KEYS[row[0]]
		var good: float = target.region[key]
		target.region[key]=row[1]
		_check(not Board.Cuts.validate(invalid).is_empty(),"無効な値の拒否 "+key+" = "+str(row[1]))
		target.region[key]=good
	var clip:=Rect2(1730,760,330,440)
	await _use_fields(clip)
	await _probe_rect("右下の画面外に出た分は描かない",clip,true)
	var corner:=Rect2(1919,1079,1,1)
	await _use_fields(corner)
	await _probe_rect("端の合法最小1px（矩形・ビューポート一致を判定）",corner,true)

func _translate_probe(v: SubViewport, c: ClearProbe, label: String, rect: Rect2, reference: Array[Color], active: bool) -> void:
	if not want_pixels:
		return
	var points := [Vector2(450,380),Vector2(1260,380),Vector2(1860,380)]
	var img:=await _paint(v)
	_check(img!=null and not img.is_empty() and img.get_size()==size_target,label+" 実画素")
	var values: Array=[]
	for i: int in points.size():
		var p: Vector2=points[i]
		var captured:=_pick(c,img,p)
		var expected:=_alpha_gray(reference[i]) if active and rect.has_point(p) else reference[i]
		_check(_close_rgba(captured,expected) and absi(captured.a8-reference[i].a8)<=1,label+" 透明/半透明 RGBA"+str(i))
		rgba_count+=1
		values.append(_rgba(captured))
	print("GRAY_RAW_ALPHA ",label," ",values)

func _drawstats() -> void:
	# テスト専用面で、OSの画面更新と製品の描画要求を分けて数える。
	var v:=SubViewport.new()
	v.size=size_target
	v.transparent_bg=true
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(v)
	var c:=ClearProbe.new()
	v.add_child(c)
	c.size=Vector2(size_target)
	var grade: Dictionary=host.shot.tracks[1].duplicate(true)
	grade.region={"x":320.,"y":240.,"width":335.,"height":230.}
	grade.enabled=false
	var raw: Dictionary={"duration":4.0,"layer_order":"free","tracks":[
		_square("left",1,450,760,"#d0603080",.5),
		_square("right",2,1260,550,"#39bcd580",1.),
		grade]}
	raw.tracks[2].layer=3
	c.present(raw)
	c.seek(AT)
	await _settle_board()
	var sample_alpha: Array[Color]=[]
	if want_pixels:
		var img:=await _paint(v)
		for x: float in [450.0,1260.0,1860.0]:
			sample_alpha.append(_pick(c,img,Vector2(x,380)))
		_check(absi(sample_alpha[0].a8-64)<=1 and absi(sample_alpha[1].a8-128)<=1 and sample_alpha[2].a8==0,
			"透明対照は 0 / 半透明2種、黒背景に近い見た目で代用しない")
		_check(sample_alpha[0].r8-sample_alpha[0].b8>30 and sample_alpha[1].b8-sample_alpha[1].r8>40,
			"半透明でも明瞭な色差")
	grade.enabled=true
	c.seek(AT)
	await _settle_board()
	await _translate_probe(v,c,"描き始め",DEF,sample_alpha,true)
	grade.region.x=1000.
	grade.region.width=920.
	c.seek(AT)
	await _settle_board()
	await _translate_probe(v,c,"停止移動後（完全透明点も範囲内）",Rect2(1000,240,920,230),sample_alpha,true)
	grade.enabled=false
	c.seek(AT)
	await _settle_board()
	await _translate_probe(v,c,"OFF後",Rect2(1000,240,920,230),sample_alpha,false)
	grade.enabled=true
	c.seek(AT)
	await _settle_board()
	var dirty:=c.dirty_calls
	var requested:=c.draws
	var nodes:=c.get_child_count()
	for unused in 350:
		c.seek(AT)
	await _settle_board()
	_check(c.dirty_calls==dirty and c.draws==requested,"停止・不変350試行で付加的な更新/Canvas描画0")
	_check(c.get_child_count()==nodes,"フィルタ関連ノード数は増えない")
	print("GRAY_IDLE seeks=350 dirty=",c.dirty_calls-dirty," canvas_draws=",c.draws-requested," children=",nodes)
	# 作品の幅だけを右端の外で変えても、実描画の範囲が同じなら再描画しない。
	grade.region.x=1800.
	grade.region.width=400.
	c.seek(AT)
	await _settle_board()
	var clipped_dirty:=c.dirty_calls
	var clipped_draws:=c.draws
	var clipped_copy:=c._grayscale_buffer.rect
	for step in 16:
		grade.region.width=400.+float(step)*3.
		c.seek(AT)
	await _settle_board()
	_check(c.dirty_calls==clipped_dirty and c.draws==clipped_draws and c._grayscale_buffer.rect==clipped_copy,
		"右端の外だけ幅を変えても再描画とコピー範囲の差はない")
	if want_pixels and bench:
		await _measure(v,c,grade)
	v.free()

# 図形のない通常の下見でも更新し、再生用Canvasは従来の範囲を持つ。
func _check_shared_and_no_figure() -> void:
	var editor_preview:=Preview.new()
	var shared:=Playback.new()
	board_surface.add_child(editor_preview)
	board_surface.add_child(shared)
	editor_preview.size=Vector2(480,270)
	shared.size=editor_preview.size
	var doc: Dictionary={"duration":4.0,"layer_order":"free","tracks":[host.shot.tracks[1].duplicate(true)]}
	var track: Dictionary=doc.tracks[0]
	track.region={"x":420.,"y":380.,"width":320.,"height":220.}
	editor_preview.present(doc)
	shared.present(doc.duplicate(true))
	editor_preview.seek(AT)
	shared.seek(AT)
	var initial:=Rect2(shared._grayscale_rect.position,shared._grayscale_rect.size)
	_check(editor_preview._grayscale_rect.position==initial.position and editor_preview._grayscale_rect.size==initial.size,
		"図形なし、初期の編集下見と共有下見の範囲が同じ")
	track.region.x=830.
	editor_preview.seek(AT)
	var expected:=_screen_box(editor_preview,Rect2(830,380,320,220))
	_check(Rect2(editor_preview._grayscale_rect.position,editor_preview._grayscale_rect.size).is_equal_approx(expected),
		"図形なしでも停止中に編集下見の白黒範囲が変わる")
	_check(Rect2(shared._grayscale_rect.position,shared._grayscale_rect.size)==initial,
		"編集中の値が共有下見の作品や表示を変えない")
	_check(shared._pose.grayscale_regions[0].pose==Board.Cuts.sample(shared.shot,AT).grayscale_regions[0].pose,
		"共有Canvasの既存描画姿勢に下見専用の値を足さない")
	_check(Board.Cuts.sample(doc,AT).grayscale_regions[0].pose==shared._pose.grayscale_regions[0].pose,
		"作品サンプルに一時的な差分用の値を足さない")
	editor_preview.free()
	shared.free()

# 発光が同居する下見には既存の子画面がある。白黒だけ動かして、子と発光の保持を調べる。
func _check_existing_glow() -> void:
	var view:=SubViewport.new()
	view.size=size_target
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var c:=Preview.new()
	view.add_child(c)
	c.size=Vector2(size_target)
	var gray: Dictionary={"id":"gray","kind":Board.Cuts.REGION_GRAYSCALE,"layer":2,"start":0.0,"end":4.0,
		"region":{"x":320.,"y":240.,"width":335.,"height":230.}}
	var glow: Dictionary={"id":"glow","kind":Board.Cuts.REGION_GLOW,"layer":3,"start":0.0,"end":4.0,"enabled":false,
		"region":{"x":1480.,"y":610.,"width":240.,"height":210.},
		"properties":{"strength":100.,"radius":12.,"threshold":25.,"feather":0.}}
	var doc: Dictionary={"duration":4.0,"layer_order":"free","tracks":[
		_square("subject",1,960,2400,"#e08048ff",1),gray,glow]}
	_check(Board.Cuts.validate(doc).is_empty(),"白黒と既存発光を同じ作品に置ける")
	c.present(doc)
	c.seek(AT)
	await _settle_board()
	var light_at:=Vector2(1580,720)
	var no_glow := Color.TRANSPARENT
	if want_pixels:
		no_glow=_pick(c,await _paint(view),light_at)
	glow.enabled=true
	c.seek(AT)
	await _settle_board()
	var source: SubViewport=c._glow_scene
	_check(is_instance_valid(source) and c._glows.size()==1 and not c._grayscale_rect.visible,
		"親に白黒を重ねず、既存の発光子画面を1個だけ利用")
	if not is_instance_valid(source):
		view.free()
		return
	var painter:=source.get_child(0) as Playback
	var init:=Rect2(painter._grayscale_rect.position,painter._grayscale_rect.size)
	_check(painter._grayscale_rect.visible and init.is_equal_approx(_screen_box(painter,DEF)),"子画面の白黒は最初の位置")
	var original_image: Image
	if want_pixels:
		original_image=await _paint(view)
	gray.region.x=950.
	c.seek(AT)
	await _settle_board()
	var after:=Rect2(painter._grayscale_rect.position,painter._grayscale_rect.size)
	_check(after.is_equal_approx(_screen_box(painter,Rect2(950,240,335,230))) and not after.intersects(init),
		"発光と同居しても停止中に子画面の白黒範囲だけが移動する")
	_check(c._glow_scene==source and source.get_child(0)==painter and c._glows.size()==1 and not c._grayscale_rect.visible,
		"移動でも元の子画面・発光・重なり順を保持")
	var expect:=c._sample_frame(c.shot,AT,[],[],false,true)
	_check(not c._apply_frame(expect,c._composition_resolution(expect.count)),"白黒と発光が同居し静止中、追加の差分要求は0")
	if want_pixels:
		var img:=await _paint(view)
		var old_left:=_pick(c,original_image,Vector2(440,360))
		var old_right:=_pick(c,original_image,Vector2(1120,360))
		var new_left:=_pick(c,img,Vector2(440,360))
		var new_right:=_pick(c,img,Vector2(1120,360))
		var old_light:=_pick(c,original_image,light_at)
		var new_light:=_pick(c,img,light_at)
		_check(old_left.a8==255 and old_right.a8==255 and absf(old_right.r-old_right.b)>0.15, "実発光の対照は画素あり")
		_check(_close_rgba(old_left,_alpha_gray(old_right)) and _close_rgba(new_left,old_right)
			and _close_rgba(new_right,old_left),"発光付きの実画素でも片側ずつ白黒が移動")
		_check(not _close_rgba(old_light,no_glow) and _close_rgba(new_light,old_light),"実発光は効果あり、白黒移動の前後で同一")
		rgba_count+=3
		print("GRAY_GLOW_RGBA old=",[_rgba(old_left),_rgba(old_right),_rgba(old_light)]," new=",
			[_rgba(new_left),_rgba(new_right),_rgba(new_light)])
	view.free()

func _pair_summary(xs: Array[float]) -> String:
	xs.sort()
	return "%.3f/%.3f"%[xs[xs.size()>>1],xs[ceili(xs.size()*.95)-1]]

func _measure(v: SubViewport,c: ClearProbe,grade: Dictionary) -> void:
	var rid:=v.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for mode: String in ["same_scene_forced","same_area_position_while_idle"]:
		for block in 3:
			var updates: Array[float]=[]
			var cpu: Array[float]=[]
			var gpu: Array[float]=[]
			var calls: Array[int]=[]
			for i: int in WARM+BLOCK:
				await process_frame
				var start:=Time.get_ticks_usec()
				grade.region.x=320. if i%2==0 and mode!="same_scene_forced" else 1000.
				grade.region.width=335.
				var f:=c._sample_frame(c.shot,AT,[],[],false,true)
				c._apply_frame(f,c._composition_resolution(f.count),mode=="same_scene_forced")
				var wall:=float(Time.get_ticks_usec()-start)/1000.
				v.render_target_update_mode=SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				if i>=WARM:
					updates.append(wall)
					cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
					calls.append(v.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			_check(calls.min()>0,mode+" 同じ時計と窓で実描画あり")
			print("GRAY_BENCH ",mode," block=",block," apply=",_pair_summary(updates)," cpu=",_pair_summary(cpu),
				" gpu=",_pair_summary(gpu)," canvas_calls=",calls.min(),"/",calls.max())

func _run() -> void:
	var user_args:=OS.get_cmdline_user_args()
	want_pixels = "--preflight" not in user_args
	bench="--benchmark" in user_args
	if "--1366" in user_args:
		size_target=Vector2i(1366,768)
	if want_pixels and DisplayServer.get_name()=="headless":
		print("GRAY_NO_ACTUAL_RENDERER")
		quit(2)
		return
	root.gui_embed_subwindows=true
	if "--glow-only" in user_args:
		await _check_existing_glow()
		print("白黒と発光の対照：成功 %d、失敗 %d" % [passed,failed])
		quit(int(failed>0))
		return
	if not await _setup():
		_check(false,"操作欄または検査用の作品が開けない")
		quit(2)
		return
	await _probe_rect("最初の領域",DEF,true,true)
	var rect:=Rect2(830,240,335,230)
	await _use_fields(rect)
	await _probe_rect("Xを停止中に移動",rect,true)
	_check(host.undo_edit() and not host.is_edit_dirty(),"位置Undoで保存状態へ戻る")
	await _settle_board()
	await _probe_rect("位置Undo",DEF,true)
	_check(host.redo_edit() and host.is_edit_dirty(),"位置Redoで編集状態へ戻る")
	await _settle_board()
	await _probe_rect("位置Redo",rect,true)
	rect.position.y=530.
	await _use_fields(rect)
	await _probe_rect("Yを停止中に移動",rect,true)
	rect.size.x=535.
	await _use_fields(rect)
	await _probe_rect("幅を停止中に延長",rect,true)
	rect.size.y=335.
	await _use_fields(rect)
	await _probe_rect("高さを停止中に延長",rect,true)
	await _grouped_drag(rect)
	rect.position.x+=320.
	var enabled:=host._fields.find_child("GrayscaleEnabled",true,false) as CheckButton
	enabled.button_pressed=false
	await _settle_board()
	await _probe_rect("OFFで全色を戻す",rect,false)
	_check(host.undo_edit(),"OFFのUndo")
	await _settle_board()
	await _probe_rect("Undoで再度ON",rect,true)
	await _boundary_controls()
	await _drawstats()
	_check_shared_and_no_figure()
	await _check_existing_glow()
	print("GRAY_SUMMARY size=",size_target," pixels=",want_pixels," states=",state_count," stale=",stale_count,
		" rgba=",rgba_count," pass=",passed," fail=",failed)
	board_surface.free()
	await process_frame
	print("白黒範囲の停止時更新：成功 %d、失敗 %d" % [passed,failed])
	quit(int(failed>0))
