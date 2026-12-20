extends SceneTree
var good:=0
var bad:=0
func _initialize()->void:
	_run.call_deferred()
func _ok(ok:bool,label:String)->void:
	good+=int(ok)
	bad+=int(not ok)
	print("ABUI ",ok," ",label)
func _run()->void:
	root.size=Vector2i(1920,1080)
	var a:=root.get_node("Audio")
	for p:Array in [["old",330],["new",650]]:
		var w:=AudioStreamWAV.new()
		w.mix_rate=48000
		w.format=AudioStreamWAV.FORMAT_16_BITS
		var bytes:=PackedByteArray()
		bytes.resize(192000)
		for i:int in 96000:
			var t:=float(i)/48000.0
			var hz:float=110.0 if t<.2 else (950.0 if t>=1.2 else float(p[1]))
			bytes.encode_s16(i*2,roundi(2400.0*sin(TAU*hz*t)+900.0*sin(TAU*18000*t)+3200.0*(1 if t<.7 else -1)))
		w.data=bytes
		var path:String="user://s2-abui-"+str(p[0])+".wav"
		_ok(w.save_to_wav(path)==OK,"fixture")
		a.tracks["s2_"+p[0]]={"file":path,"name":"s2_"+p[0],"bpm":240,"offset":.2,"sections":{"probe A→B":[0,1]},"loop_crossfade":.015}
	change_scene_to_file("res://scenes/sound_test.tscn")
	for _i:int in 6: await process_frame
	var v:=current_scene
	if v==null: quit(2);return
	v.sync_opt.select(0)
	v.fade_spin.value=.1
	_choose(v,"s2_old")
	_click(v,"再生・切り替え")
	for _i:int in 3: await process_frame
	_click(v,"繰り返す（待つ）")
	_ok(a.music_position().loop==[.2,1.2],"ordinary Wait starts AB")
	var first:PackedFloat32Array=a.render(1.0)
	print("FIRST ",_freq(first,a.native.sample_rate(),.075,110)," ",_freq(first,a.native.sample_rate(),.42,330)," ",a.music," nativepos ",a.native.voice_position(a.music.voice))
	var rate:int=a.native.sample_rate()
	_ok(_freq(first,rate,.075,110)>.007 and _freq(first,rate,.42,330)>.007,"initial intro and AB music")
	v.sync_opt.select(4)
	_choose(v,"s2_new")
	var oldvoice:int=a.music.voice
	var now:int=a.native.time()
	var boundary:int=a.next_sync("loop_end")
	print("ABUI boundary delta ",float(boundary-now)/rate)
	_click(v,"再生・切り替え")
	_ok(a.music.get("id")=="s2_new" and a.music.t==boundary and boundary>now,"real Play queues switch at next AB end")
	var mix:=PackedFloat32Array()
	for k:int in 90:
		mix.append_array(a.render(.02))
	var dt:=float(boundary-now)/rate
	var old:=_freq(mix,rate,dt-.10,330)
	var old_after:=_freq(mix,rate,dt+.14,330)
	var intro:=_freq(mix,rate,dt+.14,110)
	var fresh:=_freq(mix,rate,dt+.35,650)
	print("ABUI PCM old ",old," old after ",old_after," intro ",intro," new ",fresh)
	_ok(old>.007 and old_after<.0015 and intro>.007 and fresh>.007,"old through boundary, then new intro/new body once")
	v.sync_opt.select(0)
	_click(v,"繰り返す（飛ぶ）")
	var jump:PackedFloat32Array=a.render(2.55)
	_ok(a.music_position().loop==[.2,1.2] and _freq(jump,rate,1.1,650)>.007 and _freq(jump,rate,2.1,650)>.007 and _freq(jump,rate,2.1,950)<.0015,"Jump plays new A→B without tail two rounds")
	_click(v,"繰り返しをやめて続きへ")
	var released:PackedFloat32Array=a.render(1.23)
	print("RELEASE ",a.music_position()," ",_freq(released,rate,.63,950)," ",_freq(released,rate,.82,950))
	_ok(a.music_position().loop==[0.0,2.0] and _freq(released,rate,.63,950)>.007,"release resumes through previously excluded tail")
	await _effects(v,a,rate)
	v.free()
	await process_frame
	print("ABUI total ",good,"/",good+bad)
	quit(int(bad>0))
func _choose(v:Node,id:String)->void:
	for i:int in v.track_list.item_count:
		if v.track_list.get_item_metadata(i)==id:
			v.track_list.select(i)
			return
func _click(v:Node,label:String)->void:
	for b:Button in v.find_children("*","Button",true,false):
		if b.text==label and not b.disabled and b.is_visible_in_tree():
			b.pressed.emit()
			_ok(true,"existing button activated: "+label)
			return
	_ok(false,"button missing: "+label)
func _freq(s:PackedFloat32Array,r:int,t:float,hz:float)->float:
	var z:=Vector2.ZERO
	var n:=roundi(t*r)
	var k:=roundi(.03*r)
	if n<0 or (n+k)*2>s.size(): return -1.0
	for i:int in k:
		var p:=TAU*hz*i/r
		z+=Vector2(cos(p),sin(p))*s[(n+i)*2]*(1.0-cos(TAU*i/k))
	return z.length()/k

func _effects(v:Node,a:Node,rate:int)->void:
	var pitch:=_slider(v,-24)
	var sharp:=_slider(v,100)
	var wet:=_slider(v,0)
	_ok(pitch!=null and sharp!=null and wet!=null,"author FX sliders")
	if pitch==null or sharp==null or wet==null: return
	v.sync_opt.select(0)
	_choose(v,"s2_new")
	_stop(v,a)
	_click(v,"再生・切り替え")
	var dry:=a.render(.93) as PackedFloat32Array
	_ok(_freq(dry,rate,.74,18000)>.003,"unmodified high-band component")
	_stop(v,a)
	sharp.value=120
	_click(v,"再生・切り替え")
	var low:=a.render(.93) as PackedFloat32Array
	_ok(_freq(low,rate,.74,650)<_freq(dry,rate,.74,650)*.30,"explicit low-pass audible")
	_stop(v,a)
	sharp.value=20000
	_click(v,"再生・切り替え")
	var max_set:=a.render(.93) as PackedFloat32Array
	var dry_high:=_freq(dry,rate,.74,18000)
	var filter_high:=_freq(max_set,rate,.74,18000)
	print("ABFX explicit maximal LPF high-band unprocessed/processed ",dry_high," ",filter_high)
	_ok(filter_high>.001 and filter_high<dry_high*.97,"explicit maximum is a filter, not the startup bypass")
	_stop(v,a)
	pitch.value=12
	_click(v,"再生・切り替え")
	var high:=a.render(1.10) as PackedFloat32Array
	var hi:=_freq(high,rate,.90,1300)
	var lo:=_freq(high,rate,.90,650)
	print("ABFX pitch ",hi," ",lo)
	_ok(hi>.004 and hi>lo*2.0,"intentional pitch via slider preserved")
	_stop(v,a)
	pitch.value=0
	wet.value=.7
	_click(v,"再生・切り替え")
	var echo:=a.render(.93) as PackedFloat32Array
	_ok(_freq(echo,rate,.74,650)>.005 and absf(_freq(echo,rate,.74,650)-_freq(max_set,rate,.74,650))>.002,"intentional reverb changes actual PCM")
	_stop(v,a)
	pitch.value=12
	sharp.value=120
	_click(v,"再生・切り替え")
	var all:=a.render(1.10) as PackedFloat32Array
	print("ABFX combination shifted tone ",_freq(all,rate,.90,1300))
	_ok(_freq(all,rate,.90,1300)<hi*.50,"active LPF alongside pitch and reverb still shapes PCM")
func _stop(v:Node,a:Node)->void:
	_click(v,"止める")
	a.render(2.2)
func _slider(v:Node,minimum:float)->HSlider:
	for f:HSlider in v.find_children("*","HSlider",true,false):
		if is_equal_approx(f.min_value,minimum): return f
	return null
