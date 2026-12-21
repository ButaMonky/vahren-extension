# 付加した映像フェードの帯、履歴、時刻、αと対象外を検査する。
# --wired は製品PreviewCanvasとの接続後の試験、--pixels は描画と内部αの追加確認。
extends "res://tests/editor_issue_1650_preview_solid_contrast.gd"

const Menu := preload("res://scripts/strategy/cutscene_band_menu.gd")
const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Preview := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const PATH := "res://scripts/strategy/cutscene_object_alpha_effects.gd"
const FI := "effect_57_01"
const FO := "effect_57_02"
const FPS := 60.0  # 試験の作品はフレームレート未設定（60）
const OLD_ALPHA := .5
var transform: Script
var wired := false
var pixels := false
var png_path := ""

# 正式接続前でも、共有Canvasに試験中だけ一度適用して描画済みの画素を読める。
class FixtureCanvas extends Playback:
	var evaluator: Script
	func draws_opaque_backdrop() -> bool:
		return false
	func _apply_frame(frame: Dictionary, extent: Vector2i, force := false) -> bool:
		if evaluator != null:
			evaluator.apply(frame)
		return super._apply_frame(frame, extent, force)

# 接続後は標準経路のまま、画素の透明度を読むための下地だけ外す。
class TransparentPreview extends Preview:
	func draws_opaque_backdrop() -> bool:
		return false

func _editor_settle() -> void:
	await process_frame
	await process_frame

func _my_track(kind: String) -> Dictionary:
	var track: Dictionary
	if kind == "figure":
		track = _square("target",1,960,400,"d0603080",OLD_ALPHA)
	elif kind == "text":
		track = {"id":"target","kind":"text","layer":1,"properties":{"x":960.0,"y":540.0,"text":"山道",
			"text_size":120.0,"reveal_speed":12.0,"opacity":OLD_ALPHA,"color":"d0603080"},
			"text_style":{"plain_default":true,"decoration":0}}
	else:
		track = {"id":"target","kind":kind,"layer":1,"source":png_path,
			"properties":{"x":960.0 if kind == "portrait" else 0.0,"y":540.0 if kind == "portrait" else 0.0,
				"opacity":OLD_ALPHA}}
	track.start = .5
	track.end = 1.0
	return track

func _add_real_fade(track: Dictionary) -> bool:
	host.edit_shot({"duration":1.5,"layer_order":"free","tracks":[track]})
	host.select_track(0)
	host.seek(.75)
	await _editor_settle()
	var menu := Menu.build(host,0)
	root.add_child(menu)
	var row:=_sub(_sub(menu,EFFECTS_MENU),"切り替え効果")
	if row == null or _disabled(row,"フェード"):
		menu.free()
		return false
	_choose(row,"フェード")
	menu.free()
	await _editor_settle()
	return host._current().get("attached_effects",[]).size() == 1

func _frame_object(frame: Dictionary,id: String) -> Dictionary:
	for bucket: String in ["backgrounds","portraits","texts"]:
		for entry: Dictionary in frame.get(bucket,[]):
			if entry.id==id:
				return entry
	return {}

# Clock側の描画姿勢を試してから、正式接続前はHelperを試験入口で一度呼ぶ。
func _frames(doc: Dictionary,at: float,id := "target",clock := {},child := false) -> Array[Dictionary]:
	var shared := Board.Cuts.sample(doc,at,false,null,clock)
	var staged := {"pose":Board.Cuts.sample(doc,at,false,null,clock),"time":at,"children":[],"clip_runs":{}}
	var result: Dictionary
	if wired and not child and clock.is_empty():
		if is_same(doc,host.shot):
			host.seek(at)
			result = _frame_object(host._canvas._pose,id)
		else:
			var scene := Preview.new()
			root.add_child(scene)
			scene.size=Vector2(480,270)
			scene.present(doc)
			scene.seek(at)
			result = _frame_object(scene._pose,id)
			scene.free()
	else:
		if transform != null:
			transform.apply(staged)
		result = _frame_object(staged.pose,id)
	return [_frame_object(shared,id),result]

func _point(doc: Dictionary,at: float,base: float,expected: float,label: String,id := "target",
		clock := {},child := false) -> void:
	var paired:=_frames(doc,at,id,clock,child)
	var a:=paired[0]
	var b:=paired[1]
	_check(not a.is_empty() and not b.is_empty(),label+" 対象帯あり")
	if a.is_empty() or b.is_empty():
		return
	_check(is_equal_approx(a.pose.opacity,base),label+" 共有の元不透明度")
	_check(is_equal_approx(b.pose.opacity,expected),label+" 編集の不透明度")
	var restored: Dictionary = b.pose.duplicate()
	restored.opacity = a.pose.opacity
	_check(restored==a.pose and a.get("visible_characters")==b.get("visible_characters")
		and a.track==b.track and is_equal_approx(float(a.offset),float(b.offset)),
		label+" 元RGB/α・文字数・オフセット・帯の値は不変")

func _scope_and_edges(doc: Dictionary) -> void:
	_point(doc,30.0/FPS,OLD_ALPHA,0.0,"最初のフレーム")
	_point(doc,45.0/FPS,OLD_ALPHA,.25,"短帯中央値。積算.125や自動短縮.5にしない")
	_point(doc,59.0/FPS,OLD_ALPHA,1.0/60.0,"通常帯の最後のフレーム")
	var edges:=_frames(doc,1.0)
	_check(edges[0].is_empty() and edges[1].is_empty(),"通常帯の帯末には対象を増やさない")
	var one:=doc.duplicate(true)
	one.tracks[0].end=31.0/FPS
	_point(one,.5,OLD_ALPHA,0.0,"単フレームInあり")
	one.tracks[0].attached_effects[0].properties[FI]=0.0
	_point(one,.5,OLD_ALPHA,OLD_ALPHA/FPS/.5,"単フレームInなしOutのみ")
	one.tracks[0].attached_effects[0].properties[FO]=0.0
	_point(one,.5,OLD_ALPHA,OLD_ALPHA,"どちらも0秒")
	var original:=doc.duplicate(true)
	original.duration=1.0
	_point(original,1.0,OLD_ALPHA,0.0,"作品の最後では存在させて既存Outを適用する")
	var split:=Board.Cuts.split_track(doc,0,.75,"after")
	_check(split.problem.is_empty(),"既存の分割命令")
	if split.problem.is_empty():
		_point(split.shot,44.0/FPS,OLD_ALPHA,7.0/30.0,"分割の1コマ前")
		_point(split.shot,45.0/FPS,OLD_ALPHA,.25,"分割点に継続","after")
		_point(split.shot,46.0/FPS,OLD_ALPHA,7.0/30.0,"分割の1コマ後","after")

func _outside(doc: Dictionary) -> void:
	var disabled:=doc.duplicate(true)
	disabled.tracks[0].attached_effects[0].enabled=false
	_point(disabled,.75,OLD_ALPHA,OLD_ALPHA,"付加効果OFF")
	var extra:=doc.duplicate(true)
	extra.tracks[0].attached_effects.append(extra.tracks[0].attached_effects[0].duplicate(true))
	_point(extra,.75,OLD_ALPHA,.125,"重ねたフェードは両方かかる")
	_point(doc,.75,OLD_ALPHA,.25,"子画面の中でもかかる","target",{},true)
	var alpha_zero:=doc.duplicate(true)
	alpha_zero.tracks[0].properties.opacity=0.0
	_point(alpha_zero,.75,0.0,0.0,"もとから透明")
	var timing:=doc.duplicate(true)
	timing.tracks[0].run_during_wait=true
	var state:=Clock.State.new()
	var stops:=PackedFloat64Array([.75])
	Clock.advance(state,stops,1.5,.75)
	Clock.advance(state,stops,1.5,.4)
	var clock: Dictionary={"e":state.e,"stops":stops,"waits":state.waits}
	_check(clampf(state.e,.0,1.5)>1.0 and is_equal_approx(state.t,.75),"待ちの作品時計と経過時間は別")
	_point(timing,state.t,OLD_ALPHA,_by_clock(timing,state.t,clock),"待ち時間だけ独立した帯はその帯の時計でかかる","target",clock)
	var gray:=doc.duplicate(true)
	gray.tracks.append({"id":"post","kind":Board.Cuts.REGION_GRAYSCALE,
		"start":0.0,"end":1.5,"layer":2,"region":Board.Cuts.GRAYSCALE_DEFAULT_RECT.duplicate()})
	_point(gray,.75,OLD_ALPHA,.25,"別の領域合成があってもかかる")

# AviUtl2 では待ちの考え方が無いので、その帯が採時した時刻（物が出てからの秒）でフェードを求める。
func _by_clock(doc: Dictionary, at: float, clock: Dictionary) -> float:
	var entry := _frame_object(Board.Cuts.sample(doc,at,false,null,clock),"target")
	if entry.is_empty():
		return -1.0
	return float(entry.pose.opacity) * transform.fade(.5,.5,float(entry.offset),.5)

func _subtitle_boundary() -> void:
	var doc:=host.shot.duplicate(true)
	_point(doc,.75,OLD_ALPHA,.25,"標準字幕は文字を変えずフェード")
	var shaded:=doc.duplicate(true)
	shaded.tracks[0].text_style.decoration=1
	_point(shaded,.75,OLD_ALPHA,.25,"装飾付き字幕にもかかる")
	var individual:=doc.duplicate(true)
	individual.tracks[0].text_style.individual=true
	_point(individual,.75,OLD_ALPHA,.25,"文字毎のエフェクトにもかかる")
	var dialogue:=doc.duplicate(true)
	dialogue.tracks[0].properties.text="一<p>続き"
	dialogue.tracks[0].run_during_wait=true
	var clock: Dictionary={"e":1.15,"stops":PackedFloat64Array([.75]),"waits":PackedFloat64Array([.4]),
		"scene":{"source":"fixture"},"message_waits":[{"track":"target","path":[],"time":.75,"scene_times":[.75],"index":0}]}
	_point(dialogue,.75,OLD_ALPHA,_by_clock(dialogue,.75,clock),"台詞のクリック待ちでも帯の時計でかかる","target",clock)

func _history_test() -> void:
	host.seek(.9)
	await _editor_settle()
	host.mark_edit_saved(false)
	var original := host.shot.duplicate(true)
	_check(_edit_number(FO,0.0),"既存アウト秒数欄を入れる")
	await _editor_settle()
	if wired:
		var actual := _frame_object(host._canvas._pose,"target")
		_check(not actual.is_empty() and is_equal_approx(actual.pose.opacity,.4),"追加入力やシークなしで即時反映 アウト0を即時に反映")
	_point(host.shot,.9,OLD_ALPHA,.4,"アウト0を即時に反映")
	_check(host.undo_edit() and host.shot==original and not host.is_edit_dirty(),"Undoで元の作品と保存線")
	await _editor_settle()
	if wired:
		var actual := _frame_object(host._canvas._pose,"target")
		_check(not actual.is_empty() and is_equal_approx(actual.pose.opacity,.1),"追加入力やシークなしで即時反映 Undoの短帯後半")
	_point(host.shot,.9,OLD_ALPHA,.1,"Undoの短帯後半")
	_check(host.redo_edit() and host.is_edit_dirty(),"Redoで元のユーザー編集")
	await _editor_settle()
	if wired:
		var actual := _frame_object(host._canvas._pose,"target")
		_check(not actual.is_empty() and is_equal_approx(actual.pose.opacity,.4),"追加入力やシークなしで即時反映 Redoの短帯後半")
	_point(host.shot,.9,OLD_ALPHA,.4,"Redoの短帯後半")

# 実画素は透明な専用ビューポートの同じ時刻で測る。色の差ではなくα値を関係式で確認する。
func _peak_alpha(img: Image) -> int:
	if img == null or img.is_empty():
		return -1
	var viewport_size:=img.get_size()
	var center:=Vector2i(viewport_size.x >> 1,viewport_size.y >> 1)
	var maximum:=0
	for y: int in range(maxi(center.y-115,0),mini(center.y+115,viewport_size.y)):
		for x: int in range(maxi(center.x-180,0),mini(center.x+180,viewport_size.x)):
			maximum=maxi(maximum,img.get_pixel(x,y).a8)
	return maximum

func _capture_alpha(c: Playback,view: SubViewport,doc: Dictionary) -> Vector2i:
	c.present(doc)
	c.seek(.75)
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	return Vector2i(_peak_alpha(view.get_texture().get_image()),
		view.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))

func _draw_pair(doc: Dictionary,kind: String) -> void:
	for extent: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768)]:
		var view:=SubViewport.new()
		view.size=extent
		view.transparent_bg=true
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		root.add_child(view)
		var preview: Playback = TransparentPreview.new() if wired else FixtureCanvas.new()
		if not wired:
			preview.evaluator=transform
		view.add_child(preview)
		preview.size=Vector2(extent)
		var controls:=doc.duplicate(true)
		controls.tracks[0].attached_effects[0].enabled=false
		var ordinary:=await _capture_alpha(preview,view,controls)
		var faded:=await _capture_alpha(preview,view,doc)
		_check(ordinary.x>=20 and absi(faded.x*2-ordinary.x)<=3,kind+" 実αを一度だけ半分 "+str(extent))
		_check(ordinary.y>0 and ordinary.y==faded.y,kind+" 同じ絵なら描画回数を増やさない "+str(extent))
		print("FADE_DRAW kind=",kind," extent=",extent," current_alpha=",ordinary.x," faded_alpha=",faded.x," draws=",faded.y)
		view.free()

func _unchanged_seek(doc: Dictionary) -> void:
	var preview: Playback = Preview.new() if wired else FixtureCanvas.new()
	if not wired:
		preview.evaluator=transform
	root.add_child(preview)
	preview.size=Vector2(480,270)
	preview.present(doc)
	preview.seek(.75)
	await _editor_settle()
	var child_count := preview.get_child_count()
	var dirty := 0
	for step in 350:
		var frame := preview._sample_frame(preview.shot,.75,[],[],false,true)
		dirty += int(preview._apply_frame(frame,preview._composition_resolution(frame.count)))
	_check(dirty==0 and preview.get_child_count()==child_count,"350回同じ停止時刻から描画要求・描画面を増やさない")
	var moved := preview._sample_frame(preview.shot,.9,[],[],false,true)
	_check(preview._apply_frame(moved,preview._composition_resolution(moved.count)),"係数が変わった場合は既存の差分判定で描き直す")
	print("FADE_IDLE seeks=350 updates=",dirty," canvas_children=",child_count)
	preview.free()

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	pixels="--pixels" in args
	wired="--wired" in args
	if pixels and DisplayServer.get_name()=="headless":
		print("FADE_INSUFFICIENT_RENDERER")
		quit(2)
		return
	if ResourceLoader.exists(PATH):
		transform=load(PATH)
	root.gui_embed_subwindows=true
	root.size=Vector2i(1920,1080)
	host=Board.new()
	root.add_child(host)
	var image:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	image.fill(Color8(208,96,48,128))
	png_path="user://preview-fade-alpha-fixture.png"
	_check(image.save_png(png_path)==OK,"透過の自作素材")
	if not await _add_real_fade(_my_track("figure")):
		_check(false,"通常図形の既存メニュー")
		quit(2)
		return
	_scope_and_edges(host.shot.duplicate(true))
	_outside(host.shot.duplicate(true))
	var animated := host.shot.duplicate(true)
	animated.tracks[0].keys={"opacity":[[0.0,.4],[.5,.8]]}
	_point(animated,.75,.6,.3,"作者が書いた不透明度キーの上に一度だけ掛ける")
	await _unchanged_seek(host.shot.duplicate(true))
	if pixels:
		await _draw_pair(host.shot.duplicate(true),"figure")
	_history_test_start()
	await _history_test()
	for kind: String in ["text","portrait","background"]:
		var track := _my_track(kind)
		if kind=="portrait":
			host.edit_shot({"duration":1.5,"layer_order":"free","tracks":[]})
			host._import_dropped_media(PackedStringArray([ProjectSettings.globalize_path(png_path)]))
			var was_imported: bool = host.shot.tracks.size()==1 and host.shot.tracks[0].kind=="portrait"
			_check(was_imported,"PNGドロップは通常の静止画帯")
			if was_imported:
				track.source=host.shot.tracks[0].source
		var ok:=await _add_real_fade(track)
		_check(ok,"既存の付加メニュー "+kind)
		if not ok:
			continue
		if kind=="text":
			_subtitle_boundary()
		else:
			_point(host.shot,.75,OLD_ALPHA,.25,"静止画像のα "+kind)
		if pixels:
			await _draw_pair(host.shot.duplicate(true),kind)
	print("FADE_VISUAL_SUMMARY helper=",transform!=null," wired=",wired," pixels=",pixels," pass=",passed," fail=",failed)
	print("映像フェード：成功 %d、失敗 %d" % [passed,failed])
	host.free()
	await process_frame
	quit(int(failed>0))

func _history_test_start() -> void:
	_check(host.selected==0 and not host._playing,"履歴試験は通常の停止時の選択帯")
