# #1215: 同じ子の二つの配置を、作品を変えずに作者の下見で聞き分ける。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const ALL := ["root_sound", ["left", "same"], ["left", "grand", "deep"], ["right", "same"], ["right", "grand", "deep"]]
const RIGHT := ["root_sound", ["right", "same"], ["right", "grand", "deep"]]
var hits := 0
var misses := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	hits += int(ok)
	misses += int(not ok)
	print(label, " ",ok)


# 同梱素材を使わず、再生要求を区別できるPCMを作る。
func save_wave(path:String, pitch:float) -> void:
	var wave:=AudioStreamWAV.new()
	wave.mix_rate=8000
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	var data:=PackedByteArray()
	data.resize(8000*4*2)
	for i:int in 8000*4:
		data.encode_s16(i*2,roundi(2000*sin(TAU*float(i)*pitch/8000.0)))
	wave.data=data
	assert(wave.save_to_wav(path)==OK)

func audio(name:String, path:String)->Dictionary:
	return {"id":name,"kind":"audio","start":0.0,"end":3.0,"source":path}


# 参照元が同じ子を左右に置き、その内側に別の孫を入れる。
func fixture(folder:String) -> Dictionary:
	var d:Dictionary=Loader.load_json("res://data/strategy/city_workshop.json")
	var pic:=Image.create_empty(26,26,false,Image.FORMAT_RGBA8)
	pic.fill(Color.BURLYWOOD)
	var image:=folder.path_join("portrait.png")
	assert(pic.save_png(image)==OK)
	var p:=folder.path_join("parent.wav")
	var c:=folder.path_join("child.wav")
	var n:=folder.path_join("grand.wav")
	save_wave(p,190.0)
	save_wave(c,330.0)
	save_wave(n,460.0)
	var child:Dictionary={"duration":3.0,"tracks":[audio("same",c),
		{"id":"actor","kind":"portrait","source":image,"start":0.0,"end":3.0,"properties":{"x":960.0,"y":665.0,"scale":13.0}},
		{"id":"grand","kind":"composition","start":0.0,"end":3.0,"shot":{"duration":3.0,"tracks":[audio("deep",n)]}}]}
	var tracks:Array=[audio("root_sound",p)]
	for loc:Array in [["left",540.0],["right",1380.0]]:
		tracks.append({"id":loc[0],"kind":"composition","start":0.0,"end":3.0,"loop":true,"loop_end":3.0,"run_during_wait":true,
			"shot_ref":{"event":"mix","node":"child"},"properties":{"x":loc[1],"y":540.0,"scale":0.6}})
	var shot:Dictionary={"duration":3.0,"tracks":tracks,"markers":[{"time":1.0,"kind":"stop","name":"待つ"}]}
	d.events=[{"id":"mix","name":"試験","start":"parent","nodes":[
		{"id":"parent","kind":"shot","next":"done","shot":shot},{"id":"child","kind":"shot","next":"done","shot":child},{"id":"done","kind":"end"}]}]
	d.intro_events={"blue":"mix"}
	return d

func playing(canvas:Control, ids:Array)->bool:
	if canvas._playing.size()!=ids.size():return false
	for id:Variant in ids:
		var a:Variant=canvas._playing.get(id)
		if not a is AudioStreamPlayer or not a.playing or not a.stream is AudioStreamWAV or a.stream.data.is_empty():return false
	return true

func portraits(c:Control)->bool:
	for id:String in ["left","right"]:
		var face:Variant=c._compositions.get(id)
		if not face is SubViewport or face.get_child_count()==0:return false
		var pic:Variant=face.get_child(0)
		if pic._pose.get("portraits",[]).size()!=1:return false
		var p:Dictionary=pic._pose.portraits[0]
		if pic._texture(p.source)==null or float(p.pose.opacity)<=0.0:return false
	return true

func _run()->void:
	root.size=Vector2i(1400,850)
	var folder:=ProjectSettings.globalize_path("user://audio-placement-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var d:=fixture(folder)
	var map:=Editor.new()
	map.initial_data=d
	root.add_child(map)
	var ev=map._open_events("mix","parent")
	var book=ev._shot
	await process_frame
	book._show_aux_bars(true)
	await process_frame
	book.seek(.2)
	book._play.pressed.emit()
	book.set_process(false)
	var c:Control=book._canvas
	check(playing(c,ALL) and portraits(c),"同じ参照の2配置と5音が再生される")
	var before:Dictionary=map.doc.data.duplicate(true)
	book.select_track(1)
	var hide:=book.find_child("StoryPreviewMute",true,false) as CheckButton
	hide.button_pressed=true
	check(playing(c,ALL) and not portraits(c),"従来の隠すは画像だけで音を保つ")
	hide.button_pressed=false
	var old_right:AudioStreamPlayer=c._playing.get(["right","same"])
	var right_pcm: int=hash(old_right.stream.data)
	var button:=book.find_child("StoryPreviewChildMute",true,false) as CheckButton
	check(button!=null and button.visible and not button.disabled,"子帯に専用消音が表示される")
	if button:
		button.button_pressed=true
	else:
		# 旧版の音ビットを同じ配置IDで渡して、描画経路の不足も確認する。
		c.set_preview_tracks({},{"left":true},"")
		c.seek(.2,true)
	check(playing(c,RIGHT) and c._playing.get(["right","same"])==old_right and hash(old_right.stream.data)==right_pcm,"左の子・孫の音だけ止まり、右のプレーヤーとPCMを保つ")
	check(portraits(c),"左右の合成と素材テクスチャは見えたまま")
	book.select_track(0)
	var solo:=book.find_child("StoryPreviewSolo",true,false) as CheckButton
	solo.button_pressed=true
	check(playing(c,["root_sound"]) and portraits(c),"親音の単独試聴は映像を変えず音を絞る")
	solo.button_pressed=false
	check(playing(c,RIGHT) and portraits(c),"単独試聴を解除すると子の消音へ戻る")
	book.select_track(1)
	book._process(.85)
	check(book._preview_clock.waiting and is_equal_approx(book.time,1.0),"再生はクリック待ちで止まる")
	book._process(.23)
	var waiting:Dictionary=book._preview_clock.to_dict()
	check(playing(c,RIGHT.slice(1)) and portraits(c),"待ち中も右の子・孫だけ鳴る")
	if button: button.button_pressed=false
	check(book._preview_clock.to_dict()==waiting and portraits(c),"消音切替で待ち時間を変えない")
	var reset:=book.find_child("StoryPreviewReset",true,false) as Button
	if button:
		button.button_pressed=true
	check(not reset.disabled,"クリック待ち中でも子の消音を解除できる")
	reset.pressed.emit()
	check(reset.disabled and playing(c,ALL.slice(1)) and portraits(c),"すべて解除で待機ループの両側の音が戻る")
	check(book._preview_clock.to_dict()==waiting and map.doc.data==before,"すべて解除で作品と待ちを変えない")
	book._release_preview_wait()
	book._process(.1)
	check(playing(c,ALL) and portraits(c),"待ちを解除して通常音へ戻る")
	book.select_track(1)
	if button:button.button_pressed=true
	var v:=Player.new()
	v.project=map.doc.data
	root.add_child(v)
	assert(v.begin(map.doc.data.events[0],{}))
	v.set_process(false)
	v._process(.2)
	check(playing(v._canvas,ALL) and portraits(v._canvas),"ゲームには下見の消音を引き継がない")
	v._process(.85)
	check(v._stop_state.waiting and portraits(v._canvas),"ゲームの待ちにも左右の絵を保つ")
	map.queue_free()
	v.queue_free()
	await process_frame
	for name: String in ["portrait.png", "parent.wav", "child.wav", "grand.wav"]:
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("#1215 ",hits," passes ",misses," failures")
	quit(int(misses!=0))
