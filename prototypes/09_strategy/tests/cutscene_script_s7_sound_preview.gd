# スクリプト制御の sound（#2673 段階7e-2）：編集画面の下見で鳴る時・止まる時を、下見の描画面の記録と数で確かめる。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const FrameRender := preload("res://scripts/strategy/cutscene_frame_render.gd")

const TITLE := "スクリプト制御"

var passed := 0
var failed := 0
var folder := ""
var work: Workbench
var toggle: BaseButton


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	folder = ProjectSettings.globalize_path("user://script-sound-preview-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(folder.path_join("red.png"))
	work = Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _play_and_pause()
	await _scrub_and_speed()
	await _wait_marker()
	await _try_mouse()
	await _mute_and_solo()
	await _other_scene()
	await _export()
	_hidden_child()
	work.queue_free()
	await process_frame
	# 止めた音を音声スレッドが手放すまで待つ（待たずに終わると leaked になる）。
	await create_timer(0.5).timeout
	print("下見の効果音　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _picture(source: String) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	return {"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 10.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": [item]}


func _composition(source: String, opacity := 1.0) -> Dictionary:
	return {"id": "child", "kind": "composition", "layer": 2, "start": 0.0, "end": 10.0, "source_in": 0.0,
		"properties": {"opacity": opacity},
		"shot": {"duration": 10.0, "layer_order": "free", "tracks": [_picture(source)]}}


func _shot(tracks: Array, markers := []) -> Dictionary:
	return {"duration": 10.0, "layer_order": "free", "tracks": tracks, "markers": markers}


func _frames(count := 4) -> void:
	for i in count:
		await process_frame


func _open(value: Dictionary, at := 0.0) -> void:
	work.pause()
	work.edit_shot(value)
	work.seek(at)
	work._canvas.script_sound_log.clear()
	await _frames()


func _plays() -> int:
	return work._canvas.script_sound_log.filter(func(e: Dictionary) -> bool: return e["op"] == "play").size()


func _count() -> int:
	return work._canvas.script_sound_count()


func _paused() -> int:
	return work._canvas.script_sound_paused_count()


func _play_and_pause() -> void:
	await _open(_shot([_picture("sound.play('thunder')")]))
	_check(_plays() == 0 and _count() == 0, "開いただけでは鳴らない")
	work._toggle()
	await _frames()
	_check(work._playing and _plays() == 1 and _count() == 1 and _paused() == 0, "再生中は鳴る %d %d" % [_plays(), _count()])
	work._toggle()
	await _frames()
	_check(not work._playing and _count() == 1 and _paused() == 1, "一時停止で一時停止 %d %d" % [_count(), _paused()])
	work._toggle()
	await _frames()
	_check(_count() == 1 and _paused() == 0 and _plays() == 1, "再開で続き %d %d" % [_count(), _plays()])
	work.pause()


func _scrub_and_speed() -> void:
	await _open(_shot([_picture("if obj.time >= 2 then sound.play('thunder') end")]))
	work.seek(2.5)
	await _frames()
	_check(_plays() == 0 and _count() == 0, "停止中に時刻を動かしても鳴らない")
	work._toggle()
	await _frames()
	_check(_plays() == 1 and _count() == 1, "そこから再生すると鳴る %d" % _plays())
	work.pause()
	work.seek(1.0)
	await _frames()
	_check(_count() == 0, "時刻を動かすと鳴りかけは止まる")
	work.seek(1.9)
	work._toggle()
	await create_timer(0.4).timeout
	_check(_plays() == 2, "動かした後の再生では、成り立った所でまた鳴る %d" % _plays())
	work.set_preview_speed(0.5)
	await _frames()
	_check(_count() == 0, "1倍でない速さでは止まる")
	work.pause()
	work.seek(0.0)
	work._toggle()
	work.seek(2.5)
	await _frames()
	_check(_plays() == 2 and _count() == 0, "1倍でない速さでは鳴らない %d" % _plays())
	work.pause()
	work.set_preview_speed(1.0)


func _wait_marker() -> void:
	await _open(_shot([_picture("sound.play('thunder')")], [{"name": "一", "time": 0.2, "kind": "stop", "preview_wait": 30.0}]))
	work._toggle()
	await create_timer(0.6).timeout
	_check(bool(work._preview_clock.waiting), "クリック待ちになる")
	_check(_plays() == 1 and _count() == 1 and _paused() == 0, "クリック待ちでも鳴り続ける %d %d" % [_count(), _paused()])
	work.pause()


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)


func _try_mouse() -> void:
	await _open(_shot([_picture("if input.key('z') then sound.play('thunder') end")]), 0.5)
	toggle = work.find_child("StoryMouseTry", true, false) as BaseButton
	toggle.button_pressed = true
	await _frames()
	_key(KEY_Z, true)
	await _frames()
	_check(not work._playing and _plays() == 1 and _count() == 1 and _paused() == 0, "試すが入なら停止中もキーで鳴る %d" % _plays())
	_key(KEY_Z, false)
	await _frames()
	work.seek(1.0)
	await _frames()
	_check(_count() == 0, "試すが入でも時刻を動かすと止まる")
	_key(KEY_Z, true)
	await _frames()
	_key(KEY_Z, false)
	await _frames()
	_check(_plays() == 2, "動かした先でキーを押すと鳴る %d" % _plays())
	toggle.button_pressed = false
	await _frames()
	_check(_paused() == _count(), "切にすると鳴りかけは止まる %d %d" % [_count(), _paused()])
	_key(KEY_Z, true)
	await _frames()
	_key(KEY_Z, false)
	await _frames()
	_check(_plays() == 2, "切にすると鳴らない %d" % _plays())


func _mute_and_solo() -> void:
	var tone := {"id": "tone", "kind": "audio", "layer": 3, "start": 0.0, "end": 10.0, "source": "res://assets/sounds/rumble.wav"}
	await _open(_shot([_composition("sound.play('thunder')"), tone]))
	work._toggle()
	await _frames()
	_check(_count() == 1, "入れ子の場面の文が鳴る %d" % _count())
	work._preview_muted_ids["child"] = true
	work._refresh_track_preview()
	await _frames()
	_check(_count() == 0 and _plays() == 1, "子を消音すると止まる %d" % _count())
	work._preview_muted_ids.erase("child")
	work._refresh_track_preview()
	await _frames()
	_check(_count() == 0 and _plays() == 1, "消音を外しても鳴り直さない %d" % _plays())
	work.pause()
	await _open(_shot([_picture("sound.play('thunder')"), tone]))
	work._toggle()
	await _frames()
	work._preview_solo_id = "tone"
	work._refresh_track_preview()
	await _frames()
	_check(_count() == 0 and _plays() == 1, "単独試聴にすると止まる %d" % _count())
	work.seek(0.0)
	await _frames()
	_check(_count() == 0 and _plays() == 1, "単独試聴中は鳴らない %d" % _plays())
	work._preview_solo_id = ""
	work._refresh_track_preview()
	work.pause()


func _other_scene() -> void:
	var first := _shot([_picture("sound.play('thunder')")])
	await _open(first)
	work._toggle()
	await _frames()
	work._toggle()
	await _frames()
	_check(_count() == 1 and _paused() == 1, "一時停止中の音がある")
	work.edit_shot(_shot([_picture("sound.play('thunder')")]))
	await _frames()
	_check(_count() == 0, "別の場面を開くと止まる %d" % _count())
	work._canvas.script_sound_log.clear()
	work._toggle()
	await _frames()
	_check(_plays() == 1, "別の場面の同じ呼び出しは鳴る %d" % _plays())
	work.pause()
	work.hide()
	await _frames()
	_check(_count() == 0, "編集画面を隠すと止まる %d" % _count())
	work.show()
	await _frames()


func _export() -> void:
	await _open(_shot([_picture("sound.play('thunder')")]))
	var renderer := FrameRender.new()
	renderer.open(work, false)
	await renderer.frame(0.5)
	_check(renderer._canvas.script_sound_log.is_empty() and renderer._canvas.script_sound_count() == 0
		and work._canvas.script_sound_log.is_empty(), "書き出しの描画では記録が無い")
	renderer.close()


# 見えない入れ子の場面はクリック待ちの間は採時されない。覚えは残るので、待ちの後に鳴り直さない。
func _hidden_child() -> void:
	var shot := _shot([_composition("sound.play('thunder')", 0.0)])
	_check(is_zero_approx(float(Cuts.sample(shot, 0.5).compositions[0].opacity)), "子は見えない")
	var canvas := Canvas.new()
	canvas.script_sound = true
	root.add_child(canvas)
	canvas.present(shot)
	canvas.seek(0.5, true)
	canvas.seek(1.0, false)
	canvas.seek(1.0, false)
	canvas.seek(1.5, true)
	var plays := canvas.script_sound_log.filter(func(e: Dictionary) -> bool: return e["op"] == "play").size()
	_check(plays == 1, "見えない子の音は待ちの後に鳴り直さない %d" % plays)
	canvas.seek(0.0, true)
	plays = canvas.script_sound_log.filter(func(e: Dictionary) -> bool: return e["op"] == "play").size()
	_check(plays == 2, "時刻0へ戻すと覚えが消える %d" % plays)
	canvas.free()
