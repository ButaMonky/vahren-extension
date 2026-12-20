
extends SceneTree
const Board=preload("res://scripts/strategy/cutscene_editor.gd")
const Fixture=preload("res://tests/editor_cutscene_waveform.gd")
var owned:=PackedStringArray()

var book: Control
var total:=0
var fail:=0

func _initialize()->void:
	call_deferred("run")

func check(value: bool, label: String)->void:
	total+=1
	fail+=int(not value)
	print("LAYER_CHECK ", label, " ", value)

func select(i:int)->void:
	book._select_track_with_timeline_sync(i,false,false,true)

func find_named(name:String)->Node:
	return book._fields.find_child(name,true,false)

func sound_now() -> Dictionary:
	var id:String=book._current().id
	book.seek(0.10)
	book._play.pressed.emit()
	for i in 3:
		await process_frame
	var player:Variant=book._canvas._playing.get(id)
	var result:Dictionary={}
	if player is AudioStreamPlayer:
		var decoded:AudioStreamPlayback=player.stream.instantiate_playback()
		decoded.start(0.95)
		var sample:=decoded.mix_audio(1.0,512)
		var audible:=false
		for v: Vector2 in sample:
			audible=audible or absf(v.x)>0.0001 or absf(v.y)>0.0001
		result={"pcm":hash(sample),"audible":audible,"gain":player.volume_linear}
		decoded.stop()
	book.pause()
	return result

func fixtures()->PackedStringArray:
	var result:=PackedStringArray()
	var key:="%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var mp3:=Marshalls.base64_to_raw(Fixture.TONE_MP3)
	for i in 4:
		var ext:="mp3" if i<2 else "wav"
		var path:=ProjectSettings.globalize_path("user://inspector-2598-%s-%d.%s" % [key,i,ext])
		owned.append(path)
		if i<2:
			var file:=FileAccess.open(path,FileAccess.WRITE)
			if file==null:
				return []
			file.store_buffer(mp3)
			file.close()
		else:
			var wav:=AudioStreamWAV.new()
			wav.mix_rate=8000
			wav.format=AudioStreamWAV.FORMAT_16_BITS
			var data:=PackedByteArray()
			data.resize(32000)
			for j in 16000:
				data.encode_s16(j*2,roundi(sin(TAU*440.0*j/8000.0)*15000.0))
			wav.data=data
			if wav.save_to_wav(path)!=OK:
				return []
		result.append(path)
	return result

func finish() -> void:
	book.queue_free()
	await process_frame
	for path: String in owned:
		DirAccess.remove_absolute(path)
	print("LAYER_RESULT ",total-fail,"/",total)
	quit(int(fail>0))

func internal_checks(a: PackedStringArray) -> void:
	var press: Script=load("res://scripts/strategy/cutscene_inspector_cache.gd")
	var asset_name:="inspector-internal-%d-%d.mp3" % [OS.get_process_id(),Time.get_ticks_usec()]
	var virtual:="res://data/strategy/"+asset_name
	var internal:=ProjectSettings.globalize_path(virtual)
	if not DirAccess.dir_exists_absolute(internal.get_base_dir()) or DirAccess.copy_absolute(a[0],internal)!=OK:
		check(false,"内部素材の準備")
		return
	owned.append(internal)
	var stream:=AudioStreamMP3.load_from_file(a[0])
	for spelling: String in [asset_name, virtual, internal]:
		var key: String=book.Rig.image_path(book.Canvas.SOURCE_BASE,spelling)
		book._canvas._sounds[key]=stream
		check(press._ready_mp3_stamp(book,{"kind":"audio","source":spelling}).is_empty(),"内部MP3は対象外 "+spelling.get_file())
		book._canvas._sounds.erase(key)
	var ext:String=a[0].replace(String.chr(92),"/")
	var file_time:=FileAccess.get_modified_time(ext)
	var before: Variant=book._canvas._sounds.get(ext)
	book._canvas._sounds[ext]=AudioStreamMP3.load_from_file(ext)
	var stamp1:Array=press._ready_mp3_stamp(book,{"kind":"audio","source":ext})
	book._canvas._sounds[ext]=AudioStreamMP3.load_from_file(ext)
	var stamp2:Array=press._ready_mp3_stamp(book,{"kind":"audio","source":ext})
	check(stamp1.size()==2 and stamp2.size()==2 and stamp1[1]==file_time and stamp2[1]==file_time and stamp1[0]!=stamp2[0],"同一時刻でも再読込の新しい音源を分離")
	if before==null:
		book._canvas._sounds.erase(ext)
	else:
		book._canvas._sounds[ext]=before

func run()->void:
	book=Board.new()
	root.add_child(book)
	await process_frame
	var a:=OS.get_cmdline_user_args()
	if a.is_empty():
		a=fixtures()
	book.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
	book._import_dropped_media(a,{"layer":1,"at":0.0})
	var expires:=Time.get_ticks_msec()+8000
	while book._media_import_thread!=null and Time.get_ticks_msec()<expires:
		await process_frame
	check(book.shot.tracks.size()==4,"four placed")
	if book.shot.tracks.size()!=4:
		await finish()
		return
	internal_checks(a)
	select(0)
	var first:Variant=book._fields
	var loop:Variant=find_named("StoryAudioLoopToEnd")
	var offset:Variant=find_named("StoryAudioSourceIn")
	check(loop is CheckBox and offset is SpinBox,"new regular settings")
	if not (loop is CheckBox and offset is SpinBox):
		await finish()
		return
	select(1)
	var second:Variant=book._fields
	select(0)
	check(is_same(first,book._fields) and find_named("StoryAudioSourceIn")==offset,"reuse exact first fields")
	check(is_equal_approx(offset.value,0.0) and not loop.button_pressed,"initial values")
	var original_sound:Dictionary=await sound_now()
	var volume:Variant=find_named("StoryPropertyValue_volume")
	if volume is Range:
		volume.value=0.62
	check(volume is Range and is_equal_approx(float(book.shot.tracks[0].get("properties",{}).get("volume",1.0)),0.62),"volume callback on restored track")
	var edited_sound:Dictionary=await sound_now()
	check(bool(original_sound.get("audible",false)) and original_sound.get("pcm",0)==edited_sound.get("pcm",-1) and is_equal_approx(float(edited_sound.get("gain",-1.0)),0.62),"identical sample stream and live player changed gain only")
	offset=find_named("StoryAudioSourceIn")
	offset.value=0.37
	check(is_equal_approx(float(book.shot.tracks[0].get("source_in",0.0)),0.37),"trim callback on restored track")
	loop=find_named("StoryAudioLoopToEnd")
	loop.button_pressed=true
	check(bool(book.shot.tracks[0].get("audio_loop",false)) and not bool(book.shot.tracks[1].get("audio_loop",false)),"loop remains per track")
	select(1)
	check(is_same(second,book._fields) and is_equal_approx(float(book.shot.tracks[1].get("source_in",0.0)),0.0),"other track unchanged")
	select(0)
	check(not is_same(first,book._fields) and is_equal_approx(float(find_named("StoryAudioSourceIn").value),0.37),"edited track rebuilt not stale")
	var source_before:String=book._current().source
	var found:LineEdit=null
	for node:Node in book._fields.find_children("*","LineEdit",true,false):
		if node.text==source_before:
			found=node
			break
	check(found!=null,"source field")
	if found!=null:
		found.text=String(book.shot.tracks[1].source)
		found.text_changed.emit(found.text)
		check(book._current().source!=source_before,"source swap callback")
		var state:Variant=book._current()
		check(book.undo_edit() and book._current().source==source_before and not is_same(state,book._current()),"undo rebuilt model and source")
	var old_wav:Variant
	select(2)
	old_wav=book._inspector.master
	select(3)
	select(2)
	check(not is_same(old_wav,book._inspector.master),"wav old path")
	select(3)
	var old_ogg:Variant=book._inspector.master
	select(1)
	select(3)
	check(not is_same(old_ogg,book._inspector.master),"other format old path")
	select(0)
	var loop_panel:Variant=book._inspector.master
	select(1)
	select(0)
	check(not is_same(loop_panel,book._inspector.master),"already looping track keeps old rebuild")
	await finish()
