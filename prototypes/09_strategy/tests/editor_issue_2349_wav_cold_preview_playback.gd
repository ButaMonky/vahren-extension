extends SceneTree
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const RATE := 48000
var passed := 0
var failed := 0
var group_path := ""
var written := PackedStringArray()
var capture: AudioEffectCapture
var mix_effect := -1

func _initialize() -> void:
	call_deferred("_run")

func _check(ok:bool,label:String) -> void:
	if ok:
		passed += 1
		print("確認 ",label)
	else:
		failed += 1
		print("不一致 ",label)

func _write(path:String,seconds:int,with_cues:bool,junk:=false) -> bool:
	var header := "RIFF0000WAVEfmt 00000000000000000000".to_ascii_buffer()
	var count := seconds * RATE * 4
	header.encode_u32(4,36+count+(12 if junk else 0))
	header.encode_u32(16,16)
	header.encode_u16(20,1)
	header.encode_u16(22,2)
	header.encode_u32(24,RATE)
	header.encode_u32(28,RATE*4)
	header.encode_u16(32,4)
	header.encode_u16(34,16)
	if junk:
		var extra := "JUNK0000ABCD".to_ascii_buffer()
		extra.encode_u32(4,4)
		header.append_array(extra)
	var data := "data0000".to_ascii_buffer()
	data.encode_u32(4,count)
	header.append_array(data)
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null:
		return false
	if not path in written:
		written.append(path)
	f.store_buffer(header)
	var blank := PackedByteArray()
	blank.resize(RATE*4)
	for second in seconds:
		if with_cues and second in [0,90]:
			var block := blank.duplicate()
			for frame in (480 if second==0 else 720):
				var sample := (2400 if second==0 else 1800) * (1 if frame % (48 if second==0 else 30) < (24 if second==0 else 15) else -1)
				block.encode_s16((12000+frame)*4,sample)
				block.encode_s16((12000+frame)*4+2,sample)
			f.store_buffer(block)
		else:
			f.store_buffer(blank)
	return f.get_error()==OK

func _doc(path:String,extra:=false) -> Dictionary:
	var tracks := [{"id":"cue","kind":"audio","layer":1,"source":path,"start":2.0,"end":122.0,"properties":{"volume":0.5}},
		{"id":"cap-a","kind":"text","layer":2,"start":2.25,"end":2.75,"properties":{"text":"A"}},
		{"id":"cap-b","kind":"text","layer":3,"start":92.25,"end":92.75,"properties":{"text":"B"}}]
	if extra:
		tracks.append({"id":"extra","kind":"audio","layer":4,"source":path,"start":2.0,"end":122.0,"properties":{"volume":0.5}})
	return {"duration":125.0,"layer_order":"free","tracks":tracks}

func _canvas(board:Control) -> Control:
	return board.get("_canvas")

func _asset(board:Control,path:String) -> AudioStream:
	var cached: Dictionary=_canvas(board).get("_sounds")
	return cached.get(path)

func _install(board:Control,path:String,at:=2.0,extra:=false)->void:
	board.call("pause")
	board.call("edit_shot",_doc(path,extra))
	board.call("seek",at)
	await process_frame
	await process_frame

func _until_playing(board:Control) -> bool:
	var end:=Time.get_ticks_msec()+2000
	while not bool(board.get("_playing")) and Time.get_ticks_msec()<end:
		await process_frame
	return bool(board.get("_playing"))

func _quiet(board:Control,ms:=360)->bool:
	var end:=Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<end:
		if board.get("_playing") or not (_canvas(board).get("_playing") as Dictionary).is_empty():
			return false
		await process_frame
	return true

func _timed_core(board:Control,path:String,at:float,label:String)->void:
	await _install(board,path,at)
	var doc:Dictionary=board.get("shot").duplicate(true)
	_check(_asset(board,path)==null,label+" 開始前に未読")
	board.call("_toggle")
	_check(not bool(board.get("_playing")) and _asset(board,path)==null and board.get("time")==at,label+" 同期読込・時計開始をしない")
	_check(await _until_playing(board),label+" 今の指示だけ後で従来再生へ")
	var audio: Dictionary=_canvas(board).get("_playing")
	var player:AudioStreamPlayer=audio.get("cue")
	var resource:=_asset(board,path)
	_check(resource is AudioStreamWAV and player!=null and is_same(resource,player.stream),label+" 音源は保持済み資源と同じ")
	_check(board.get("shot")==doc and not board.get("shot").is_empty(),label+" 作品不変")
	if resource is AudioStreamWAV:
		var ref:=Canvas.load_audio(path) as AudioStreamWAV
		_check(ref!=null and resource.mix_rate==ref.mix_rate and resource.format==ref.format and resource.stereo==ref.stereo and resource.get_length()==ref.get_length() and resource.data==ref.data,label+" 既存PCMと属性が一致")
	board.call("pause")
	_check((_canvas(board).get("_playing") as Dictionary).is_empty(),label+" 停止で音を解放")
	board.call("seek",at)
	board.call("_toggle")
	_check(bool(board.get("_playing")) and is_same(resource,_asset(board,path)),label+" 同じ保持済みWAVは通常再生")
	board.call("pause")

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty() and (args != PackedStringArray(["mix"]) or AudioServer.get_driver_name()!="Dummy"):
		quit(2)
		return
	var do_mix:=not args.is_empty()
	group_path=OS.get_temp_dir().path_join("vahren-2349-preview-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(group_path)!=OK:
		quit(2)
		return
	var source:=group_path.path_join("source.wav").replace("\\","/")
	var replaced:=group_path.path_join("same-path.wav").replace("\\","/")
	var waiting_source:=group_path.path_join("queued-distinct.wav").replace("\\","/")
	var junk:=group_path.path_join("metadata.wav").replace("\\","/")
	if not _write(source,120,do_mix) or not _write(replaced,120,do_mix) or not _write(junk,4,false,true) or not _write(waiting_source,119,do_mix):
		quit(2)
		return
	var vp:=SubViewport.new()
	vp.size=Vector2i(1600,900)
	vp.gui_disable_input=true
	root.add_child(vp)
	var board:=Board.new()
	vp.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await _timed_core(board,source,2.0,"先頭")
	await _timed_core(board,source,92.125,"途中")
	await _install(board,source)
	board.call("_toggle")
	board.call("_toggle")
	_check(await _quiet(board) and _asset(board,source)==null,"二度押しで取消、旧結果なし")
	board.call("_toggle")
	_check(await _until_playing(board),"その後の三度目は再生")
	board.call("pause")
	await _install(board,source)
	board.call("_toggle")
	board.call("pause")
	_check(await _quiet(board) and _asset(board,source)==null,"明示停止で古い再生とキャッシュなし")
	await _install(board,source)
	board.call("_toggle")
	board.call("seek",90.0)
	board.call("seek",2.0)
	_check(await _quiet(board) and _asset(board,source)==null,"A→B→A後も旧時計の結果を採用しない")
	await _install(board,source)
	board.call("_toggle")
	board.call("seek",2.0)
	_check(await _quiet(board) and _asset(board,source)==null,"同じ秒へのseekでも別世代")
	await _install(board,replaced)
	board.call("_toggle")
	_check(await _write(replaced,6,do_mix),"同名6秒版への作法通りの素材差し替え")
	_check(await _until_playing(board),"変化で旧準備が無効なら現指示を通常経路へ")
	var new_stream:=_asset(board,replaced)
	_check(new_stream!=null and new_stream.get_length()==6.0,"異世代のPCMを公開しない")
	board.call("pause")
	await _install(board,source)
	board.call("_toggle")
	vp.remove_child(board)
	# 同一Windowに戻る場合も一度抜けた事実で世代を無効化する。
	vp.add_child(board)
	_check(await _quiet(board) and _asset(board,source)==null,"別枠移動相当・抜け戻り後も旧結果なし")
	await _install(board,source)
	board.call("_toggle")
	board.set("_settings_open",true)
	board.call("select_track",0)
	var length_label: Label=board.get("_audio_source_end_info")
	_check(length_label!=null and "122.000" in length_label.text and _asset(board,source)==null,
		"再生準備中に音声を選んでも同じ長さを同期PCMなしで表示")
	_check(await _until_playing(board),"音源の選び直しで現在の開始を重複しない")
	board.call("pause")
	board.set("_settings_open",false)
	await _install(board,source)
	var canvas:=_canvas(board)
	var holder:=canvas.get_parent()
	var index:=canvas.get_index()
	var private_view:=SubViewport.new()
	vp.add_child(private_view)
	board.call("_toggle")
	canvas.reparent(private_view,false)
	canvas.reparent(holder,false)
	holder.move_child(canvas,index)
	_check(await _quiet(board) and _asset(board,source)==null,"画面だけの再親子化も旧結果なし")
	private_view.queue_free()
	var other:=Board.new()
	vp.add_child(other)
	other.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await _install(board,source)
	await _install(other,source,92.125)
	board.call("_toggle")
	other.call("_toggle")
	_check(not bool(board.get("_playing")) and not bool(other.get("_playing")),"退役中は別の持ち主でも同期開始しない")
	_check(await _until_playing(other) and not bool(board.get("_playing")) and _asset(board,source)==null,
		"最新の持ち主だけが採用し古い場面へ渡さない")
	other.call("pause")
	await _install(board,source)
	await _install(other,waiting_source)
	board.call("_toggle")
	other.call("_toggle")
	other.set("_settings_open",true)
	other.call("select_track",0)
	var queued_label:Label=other.get("_audio_source_end_info")
	_check(queued_label!=null and "121.000" in queued_label.text,
		"別素材の最新待ちでも同じ版の実終端")
	_check(_asset(other,waiting_source)==null and not bool(other.get("_playing")),
		"別素材の最新待ちの選択で同期全PCMも時計開始もしない")
	_check(await _until_playing(other) and _asset(board,source)==null,
		"別素材の最新意図だけ退役後に再生")
	other.call("pause")
	other.set("_settings_open",false)
	await _install(board,source)
	await _install(other,waiting_source)
	board.call("_toggle")
	other.call("_toggle")
	_check(_write(waiting_source,6,do_mix),"最新待ちの別素材を同名6秒版へ差し替え")
	other.set("_settings_open",true)
	other.call("select_track",0)
	queued_label=other.get("_audio_source_end_info")
	_check(queued_label!=null and not "121.000" in queued_label.text and _asset(other,waiting_source)==null,
		"版の変化は古い長さを採用せず全PCMの再確認を保留")
	_check(await _until_playing(other),"差し替え後の現要求のみ既存再生")
	await process_frame
	var final_stream:=_asset(other,waiting_source)
	_check(final_stream!=null and final_stream.get_length()==6.0 and "8.000" in queued_label.text
		and _asset(board,source)==null,"回収後に現在の版だけで終端・再生を確認")
	other.call("pause")
	other.queue_free()
	await _install(board,junk)
	board.call("_toggle")
	_check(bool(board.get("_playing")) and _asset(board,junk)!=null,"追加JUNK付きは既存同期ルート")
	board.call("pause")
	await _install(board,source,2.0,true)
	board.call("_toggle")
	_check(bool(board.get("_playing")) and (_canvas(board).get("_playing") as Dictionary).size()==2,"複数音は従来で2者を再生")
	board.call("pause")
	await _pending_endpoint(vp, false)
	await _pending_endpoint(vp, true)
	if do_mix:
		await _mix_check(board,source)
	vp.queue_free()
	await process_frame
	await process_frame
	for filename in written:
		DirAccess.remove_absolute(filename)
	DirAccess.remove_absolute(group_path)
	print("成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(int(failed!=0))


func _endpoint_material_button(board: Control) -> Button:
	var fields: Control = board.get("_fields")
	for child: Node in fields.find_children("*", "Button", true, false):
		var button := child as Button
		if not button.is_queued_for_deletion() and button.is_visible_in_tree() and "素材と時間" in button.text:
			return button
	return null


func _pending_endpoint(vp: SubViewport, had_endpoint: bool) -> void:
	var name := "旧終端あり" if had_endpoint else "初回終端"
	var source := group_path.path_join(("known" if had_endpoint else "first") + "-pending-end.wav")
	var board := Board.new()
	vp.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	_check(_write(source, 9, false), name + " 9秒版の合成WAV")
	await _install(board, source)
	if had_endpoint:
		_endpoint_material_button(board).pressed.emit()
		_check(board.get("_audio_source_end_at") == 11.0, name + " 旧終端11秒を実欄で確認")
		_endpoint_material_button(board).pressed.emit()
		await _install(board, source)
	board.call("_toggle")
	_check(_write(source, 6, false), name + " 同名の6秒版へ差替え")
	var menu := _endpoint_material_button(board)
	_check(menu != null and _asset(board, source) == null and not board.get("_playing") and board.get("time") == 2.0,
		name + " 正規設定入口の手前で未読・時計未始動")
	if menu == null:
		board.queue_free()
		await process_frame
		return
	var previous: Dictionary = board.get("shot").duplicate(true)
	var undo_at: int = board.get_edit_history().position
	menu.pressed.emit()
	var end_label: Label = board.get("_audio_source_end_info")
	var jump: Button = board.get("_audio_source_end_jump")
	_check(end_label != null and jump != null and jump.is_visible_in_tree() and end_label.text.is_empty() and _asset(board, source) == null,
		name + " 実終端欄を残し、旧表示や同期PCMは出さない")
	_check(jump != null and jump.disabled and board.get("_audio_source_end_at") == -1.0,
		name + " 未確定のまま旧値や0秒への終端移動を許可しない")
	_check(await _until_playing(board), name + " 現指示は従来の再生へ")
	await process_frame
	var current := _asset(board, source)
	_check(current != null and current.get_length() == 6.0 and jump != null and not jump.disabled and
		"8.000" in end_label.text and is_equal_approx(board.get("_audio_source_end_at"), 8.0),
		name + " 確定した現版だけが8秒表示と移動を復帰")
	if jump != null and not jump.disabled:
		jump.pressed.emit()
	_check(board.get("time") == 8.0 and not board.get("_playing") and board.get("shot") == previous and
		board.get_edit_history().position == undo_at, name + " 復帰した実操作は8秒に移動し作品やUndoに触れない")
	board.call("pause")
	board.queue_free()
	await process_frame
	await process_frame


func _mix_check(board:Control,path:String)->void:
	capture=AudioEffectCapture.new()
	capture.buffer_length=2.0
	mix_effect=AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,capture)
	for at:float in [2.0,92.125]:
		await _install(board,path,at)
		capture.clear_buffer()
		board.call("_toggle")
		var pulses:=0
		var sign_changes:=0
		var previous:=0.0
		var quiet:=96
		var shown:=false
		var end:=Time.get_ticks_msec()+1400
		while Time.get_ticks_msec()<end:
			await process_frame
			var positive := _canvas(board).get("_pose") as Dictionary
			for record:Dictionary in positive.get("texts",[]):
				shown=shown or record.pose.text==("A" if at==2.0 else "B")
			var available:=capture.get_frames_available()
			if available>0:
				for frame:Vector2 in capture.get_buffer(available):
					if absf(frame.x)>0.002:
						if quiet>=96:pulses+=1
						var now:=signf(frame.x)
						if previous!=0.0 and previous!=now:sign_changes+=1
						previous=now
						quiet=0
					else:
						quiet+=1
		board.call("pause")
		var correct_signs:=sign_changes in ([18,19,20] if at==2.0 else [46,47,48])
		_check(pulses==1 and correct_signs and shown and capture.get_discarded_frames()==0,"内部バスPCM一波と論理字幕 %.3f、物理出力なし" % at)
	AudioServer.remove_bus_effect(0,mix_effect)
	capture=null
