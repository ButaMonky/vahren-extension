# #2349: WAV帯を移動・右端短縮しても、同じ設定欄と確認済み音源を維持する。
extends SceneTree
const Board := preload("res://scripts/strategy/cutscene_editor.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var file := ProjectSettings.globalize_path("user://wav-drag-%d-%d.wav" % [OS.get_process_id(), Time.get_ticks_usec()])
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 8000
	var pcm := PackedByteArray()
	pcm.resize(32000)
	for i: int in 16000:
		pcm.encode_s16(2 * i, 2000 if i % 8 < 4 else -2000)
	wave.data = pcm
	assert(wave.save_to_wav(file) == OK)
	root.size=Vector2i(1600,900)
	var b:=Board.new()
	root.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	b.edit_shot({"duration":12.0,"layer_order":"free","tracks":[]})
	await process_frame
	var l: Control=b._timeline
	l._drag_scale=float(l._timeline_width())/60.0
	b._import_dropped_media(PackedStringArray([file]),{"layer":1,"at":0.0})
	var deadline:=Time.get_ticks_msec()+5000
	while (b._media_import_thread != null or b._wav_inspector_waiting) and Time.get_ticks_msec()<deadline:
		await process_frame
	assert(b.shot.tracks.size()==1)
	var id: String=b.shot.tracks[0].id
	var canonical: String=b._wav_drop_seed.get("source",file.replace("\\","/"))
	var snd: Variant=b._canvas._sounds.get(canonical)
	var initial: Variant=b._fields.find_child("StoryTrackEnd",true,false)
	if not initial is SpinBox or not snd is AudioStreamWAV:
		print("PRECONDITION ", initial, " ", snd, " ", b._canvas._sounds.keys(), " ", b._wav_drop_seed.keys())
		quit(2)
		return
	b._commit_band_drag(0,3,PackedFloat64Array([0.0,1.6]),1.60,1,NAN,60.0)
	var trimmed: Variant=b._fields.find_child("StoryTrackEnd",true,false)
	var right_ok: bool=is_same(initial,trimmed) and is_equal_approx(float(trimmed.value),1.6) and is_equal_approx(float(b.shot.tracks[0].end),1.6)
	b._commit_band_drag(0,1,PackedFloat64Array([0.35,1.95]),0.5,1,0.35,60.0)
	var moved: Variant=b._fields.find_child("StoryTrackEnd",true,false)
	var body_ok: bool=is_same(moved,trimmed) and is_equal_approx(float(moved.value),1.95) and is_equal_approx(float(b.shot.tracks[0].start),0.35)
	var same: bool=b.shot.tracks[0].id==id and is_same(snd,b._canvas._sounds.get(canonical)) and b.get_edit_history().position==3
	b.undo_edit()
	var one: bool=is_equal_approx(float(b.shot.tracks[0].end),1.6)
	b.undo_edit()
	var two: bool=is_equal_approx(float(b.shot.tracks[0].end),2.0)
	print("W2349_LOGIC right=",right_ok," body=",body_ok," source_id_history=",same," undo1=",one," undo2=",two)
	DirAccess.remove_absolute(file)
	quit(int(not(right_ok and body_ok and same and one and two)))
