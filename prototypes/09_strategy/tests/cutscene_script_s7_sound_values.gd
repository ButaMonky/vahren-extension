# スクリプト制御の sound（#2673 段階7e-1）：描画面の記録（script_sound_log）と鳴っている数で確かめる。音の装置は要らない。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const ScriptInput := preload("res://scripts/strategy/cutscene_script_input.gd")
const ScriptSound := preload("res://scripts/strategy/cutscene_script_sound.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TITLE := "スクリプト制御"

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	folder = ProjectSettings.globalize_path("user://script-sound-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder.path_join("sounds/ui"))
	DirAccess.make_dir_recursive_absolute(folder.path_join("scripts"))
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(folder.path_join("red.png"))
	_wav("sounds/a.wav", 5.0)
	_wav("sounds/ui/b.wav", 5.0)
	_wav("sounds/long.wav", 31.0)
	_wav("sounds/ten.wav", 10.0)
	_wav("band.wav", 5.0)
	_wav("outside.wav", 5.0)
	for i in 33:
		_wav("sounds/n%d.wav" % i, 5.0)
	var text := FileAccess.open(folder.path_join("sounds/note.txt"), FileAccess.WRITE)
	text.store_string("x")
	text.close()
	var module := FileAccess.open(folder.path_join("scripts/snd.lua"), FileAccess.WRITE)
	module.store_string("return function() sound.play('thunder') end")
	module.close()
	Assets.root = folder
	Assets.clear()
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	_off()
	_call_start()
	_input()
	_names()
	_skips()
	_options()
	_limits()
	_stops()
	_from_text()
	_errors()
	_compositions()
	_past_times()
	_present_and_rewind()
	_conditions()
	_gain_and_length()
	canvas.queue_free()
	await process_frame
	Assets.root = "res://data/strategy"
	Assets.clear()
	# 止めた音を音声スレッドが手放すまで待つ（待たずに終わると leaked になる）。
	await create_timer(0.5).timeout
	print("効果音の値　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


# 8 kHz・モノラル・8ビットの無音の WAV。
func _wav(leaf: String, seconds: float) -> void:
	var data := PackedByteArray()
	data.resize(int(seconds * 8000))
	data.fill(128)
	var file := FileAccess.open(folder.path_join(leaf), FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data.size())
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(8000)
	file.store_32(8000)
	file.store_16(1)
	file.store_16(8)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data.size())
	file.store_buffer(data)
	file.close()


func _effect(source: String) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	return item


func _picture(source: String, id := "red", layer := 1) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": 0.0, "end": 10.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": [_effect(source)]}


func _shot(tracks: Array, extra := {}) -> Dictionary:
	var shot := {"duration": 10.0, "layer_order": "free", "tracks": tracks}
	shot.merge(extra, true)
	return shot


# 作品を出し直し、鳴っている音・記録・覚えを空にする。
func _present(tracks: Array, extra := {}, enabled := true) -> void:
	canvas.stop_script_sounds()
	canvas.preview_speed = 1.0
	canvas.monitor_gain = 1.0
	canvas.editor_backdrop = false
	canvas.set_preview_tracks({}, {}, "")
	canvas.input_snapshot = {}
	canvas.set_script_sound(enabled)
	canvas.present(_shot(tracks, extra))
	canvas.stop_script_sounds()
	canvas.script_sound_log.clear()


func _at(time: float) -> void:
	canvas.seek(time, true)


func _ops(op: String, name := "") -> int:
	return canvas.script_sound_log.filter(func(entry: Dictionary) -> bool:
		return entry["op"] == op and (name.is_empty() or entry["name"] == name)).size()


func _first(op: String) -> Dictionary:
	for entry: Dictionary in canvas.script_sound_log:
		if entry["op"] == op:
			return entry
	return {}


func _off() -> void:
	var source := "sound.play('thunder'); obj.ox = 100"
	_present([_picture(source)], {}, false)
	for i in 3:
		_at(0.5 + i * 0.1)
	_check(canvas.script_sound_log.is_empty() and canvas.script_sound_count() == 0, "偽の描画面は鳴らさない")
	var pose := Cuts.sample(_shot([_picture(source)]), 0.5)
	_check(is_equal_approx(float(pose.portraits[0].pose.x), 1060.0), "文の他の値は効く %s" % pose.portraits[0].pose.x)


func _call_start() -> void:
	_present([_picture("sound.play('thunder')")])
	for i in 10:
		_at(0.1 * i)
	_check(_ops("play") == 1 and canvas.script_sound_count() == 1, "呼び続けても1回 %s" % [canvas.script_sound_log])
	_present([_picture("if obj.time >= 1 then sound.play('thunder') end")])
	_at(0.5)
	_check(_ops("play") == 0, "0.5 秒では鳴らない")
	for time: float in [1.0, 1.1, 1.2]:
		_at(time)
	_check(_ops("play") == 1, "1.0〜1.2 秒で1件")
	_at(0.5)
	_at(1.0)
	_check(_ops("play") == 2, "一度外れてまた成り立てば鳴る")
	_present([_picture("obj.multiobject(3, function() sound.play('thunder') end)")])
	_at(0.5)
	_check(_ops("play") == 1, "multiobject でも1回")


func _input() -> void:
	_present([_picture("if input.key('z') then sound.play('thunder') end")])
	var collector := ScriptInput.Collector.new()
	var steps := [true, true, false, true]
	var time := 0.0
	for down: bool in steps:
		if down:
			collector.key_press("k", ["z"])
		else:
			collector.key_release("k")
		canvas.input_snapshot = collector.take()
		time += 0.1
		_at(time)
	_check(_ops("play") == 2, "押す→押し続ける→離す→押すで2件 %d" % _ops("play"))


func _names() -> void:
	var band := {"id": "a1", "kind": "audio", "name": "号令", "layer": 3, "start": 0.0, "end": 10.0,
		"source": folder.path_join("band.wav"), "enabled": false}
	for enabled: bool in [false, true]:
		band.enabled = enabled
		_present([_picture("sound.play('号令')"), band])
		_at(0.5)
		_check(str(_first("play").get("path", "")) == folder.path_join("band.wav"), "帯の名前（有効%s）%s" % [enabled, canvas.script_sound_log])
	var titled: Dictionary = band.duplicate()
	titled.erase("name")
	titled["title"] = "ラッパ"
	_check(ScriptSound.resolve("ラッパ", _shot([titled])) == folder.path_join("band.wav"), "title の名前")
	titled.erase("title")
	_check(ScriptSound.resolve("a1", _shot([titled])) == folder.path_join("band.wav"), "id の名前")
	titled["clear_audio_buffer"] = false
	_check(ScriptSound.resolve("a1", _shot([titled])).is_empty(), "オーディオバッファの帯は使わない")
	_check(ScriptSound.resolve("号令", _shot([]), _shot([band])) == folder.path_join("band.wav"), "無ければ一番外の帯")
	_present([_picture("sound.play('a.wav'); sound.play('ui/b.ogg'); sound.play('ui/b.wav'); sound.play('thunder')")])
	_at(0.5)
	var paths: Array = canvas.script_sound_log.filter(func(e: Dictionary) -> bool: return e["op"] == "play").map(
		func(e: Dictionary) -> String: return e["path"])
	_check(paths == [folder.path_join("sounds/a.wav"), folder.path_join("sounds/ui/b.wav"), ScriptSound.BUNDLED["thunder"]],
		"sounds/ と同梱 %s" % [paths])
	_check(_ops("skip", "ui/b.ogg") == 1, "無いファイルは skip")
	band["name"] = "thunder"
	_check(ScriptSound.resolve("thunder", _shot([band])) == folder.path_join("band.wav"), "同梱と同じ名前なら帯")


func _skips() -> void:
	var names := ["../outside.wav", "ui/../../outside.wav", folder.path_join("outside.wav"), "none.wav", "note.txt",
		"res://assets/sounds/thunder.wav"]
	var source := ""
	for name: String in names:
		source += "sound.play('%s'); " % name
	_present([_picture(source)])
	_at(0.5)
	_check(_ops("skip") == names.size() and _ops("play") == 0 and canvas.script_sound_log.all(
		func(e: Dictionary) -> bool: return e["reason"] == "missing"), "外・無い・違う種類は missing %s" % [canvas.script_sound_log])
	_at(0.6)
	_check(_ops("skip") == names.size(), "missing は覚えて試し直さない")
	_present([_picture("sound.play('long.wav')")])
	_at(0.5)
	_check(str(_first("skip").get("reason", "")) == "long" and canvas.script_sound_count() == 0, "31 秒は long")


func _options() -> void:
	_present([_picture("sound.play('thunder', {volume=60, pan=-80, speed=150})")])
	_at(0.5)
	var entry := _first("play")
	_check(entry.get("volume") == 60.0 and entry.get("pan") == -80.0 and entry.get("speed") == 150.0, "指定が入る %s" % entry)
	_present([_picture("sound.play('thunder', {volume=999, pan=-999, speed=1})")])
	_at(0.5)
	entry = _first("play")
	_check(entry.get("volume") == 200.0 and entry.get("pan") == -100.0 and entry.get("speed") == 25.0, "範囲は丸める %s" % entry)
	_present([_picture("sound.play('thunder', {volume='x', pan=0/0}); sound.play('rumble', 5); sound.play(3); sound.stop(3)")])
	_at(0.5)
	entry = _first("play")
	_check(entry.get("volume") == 100.0 and entry.get("pan") == 0.0 and entry.get("speed") == 100.0 and _ops("play") == 2,
		"数でない値は既定・誤った名前は無視 %s" % [canvas.script_sound_log])


func _limits() -> void:
	var tracks: Array = []
	for i in 6:
		tracks.append(_picture("sound.play('a.wav')", "p%d" % i, i + 1))
	_present(tracks)
	_at(0.5)
	_check(_ops("play") == 5 and _ops("skip") == 1 and str(_first("skip").get("reason")) == "limit", "同じ名前は5つ %s" % [canvas.script_sound_log])
	canvas.stop_script_sounds()
	_at(0.6)
	_check(_ops("play") == 5 and canvas.script_sound_count() == 0, "上限で鳴らなかった呼び出しは鳴り直さない")
	tracks = []
	for i in 3:
		var source := ""
		for k in (16 if i < 2 else 1):
			source += "sound.play('n%d.wav'); " % (i * 16 + k)
		tracks.append(_picture(source, "q%d" % i, i + 1))
	_present(tracks)
	_at(0.5)
	_check(_ops("play") == 32 and _ops("skip") == 1 and canvas.script_sound_count() == 32, "全部で32 %d %d" % [_ops("play"), _ops("skip")])
	var many := ""
	for k in 17:
		many += "sound.play('n%d.wav'); " % k
	_present([_picture(many)])
	_at(0.5)
	_check(_ops("play") == 16 and _ops("skip") == 0, "1回の文は16件まで %d" % _ops("play"))
	var twice := _picture("sound.play('thunder'); sound.play('thunder')")
	twice.attached_effects.append(_effect("sound.play('thunder')"))
	_present([twice])
	_at(0.5)
	_check(_ops("play") == 1, "同じ物＋名前は2つの台本でも1件 %d" % _ops("play"))


func _stops() -> void:
	var band := {"id": "a1", "kind": "audio", "layer": 3, "start": 0.0, "end": 10.0, "source": folder.path_join("band.wav")}
	_present([_picture("sound.play('thunder'); sound.play('rumble'); if obj.time >= 1 then sound.stop('thunder') end; "
		+ "if obj.time >= 2 then sound.stop() end"), band])
	_at(0.5)
	_check(canvas.script_sound_count() == 2 and canvas._playing.size() == 1, "帯と台本の音 %d" % canvas.script_sound_count())
	_at(1.0)
	_check(canvas.script_sound_count() == 1 and _ops("stop", "thunder") == 1, "thunder だけ止まる")
	_at(1.1)
	_check(_ops("play") == 2 and canvas.script_sound_count() == 1, "stop は覚えを消さない")
	_at(2.0)
	_check(canvas.script_sound_count() == 0 and canvas._playing.size() == 1, "全部止まるが帯は止まらない")


func _from_text() -> void:
	_present([_picture("require('snd')()")])
	_at(0.5)
	_at(0.6)
	_check(_ops("play", "thunder") == 1, "require の部品から呼べる")
	var label := {"id": "tt", "kind": "text", "layer": 1, "start": 0.0, "end": 10.0,
		"properties": {"text": "<?sound.play('rumble'); mes('x')?>", "x": 960.0, "y": 540.0}}
	_present([label])
	_at(0.5)
	_at(0.6)
	_check(_ops("play", "rumble") == 1, "本文の <?…?> から呼べる %s" % [canvas.script_sound_log])
	var r := ScriptControl.run("obj.ox = obj.setanchor('sound', 1)", ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.0, 1.0, 0))
	_check(str(r.get("problem", "")).is_empty() and float(r.get("ox", -1)) == 0.0, "setanchor('sound') は 0 %s" % r.get("problem"))


func _errors() -> void:
	_present([_picture("sound.play('thunder'); error('x')")])
	_at(0.5)
	_check(canvas.script_sound_log.is_empty(), "誤りの回は鳴らない")


func _composition(source: String, id: String, layer: int) -> Dictionary:
	return {"id": id, "kind": "composition", "layer": layer, "start": 0.0, "end": 10.0, "source_in": 0.0,
		"shot": _shot([_picture(source)])}


func _compositions() -> void:
	_present([_composition("sound.play('thunder')", "c1", 1)])
	_at(0.5)
	_at(0.6)
	_check(_ops("play") == 1, "入れ子の場面で1回 %d" % _ops("play"))
	_present([_composition("sound.play('thunder')", "c1", 1), _composition("sound.play('thunder')", "c2", 2)])
	_at(0.5)
	_at(0.6)
	_check(_ops("play") == 2, "同じ場面を2つ並べると2件 %d" % _ops("play"))


# 過去の時刻だけ条件が成り立つ文：残像・モーションブラーでは鳴らない。
func _past_times() -> void:
	var source := "if obj.time < 0.45 then sound.play('thunder') end"
	var trail := _picture(source)
	trail["trail"] = {"count": 3, "interval": 0.1, "opacity": 0.5}
	_check(Cuts.sample(_shot([trail]), 0.5).portraits[0].has("trails"), "残像がある")
	_present([trail])
	_at(0.5)
	_check(canvas.script_sound_log.is_empty(), "残像の時刻では鳴らない %s" % [canvas.script_sound_log])
	var blurred := _picture(source)
	var blur := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(blur, "モーションブラー")
	blur.properties["filter_15_01"] = 30.0
	blur.properties["filter_15_02"] = 4.0
	blurred.attached_effects.append(blur)
	_check(Cuts.sample(_shot([blurred]), 0.5).portraits[0].has("trails"), "モーションブラーの重ねがある")
	_present([blurred])
	_at(0.5)
	_check(canvas.script_sound_log.is_empty(), "モーションブラーの時刻では鳴らない %s" % [canvas.script_sound_log])
	var nested := _composition(source, "c1", 1)
	nested["trail"] = {"count": 3, "interval": 0.1, "opacity": 0.5}
	_present([nested])
	_at(0.5)
	_check(canvas.script_sound_log.is_empty(), "入れ子の残像では鳴らない %s" % [canvas.script_sound_log])
	var left := _picture("sound.play('thunder')", "left")
	left["end"] = 1.0
	left["split_group"] = "g"
	var right := _picture("sound.play('thunder')", "right")
	right["start"] = 1.0
	right["split_group"] = "g"
	_present([left, right])
	_at(0.5)
	_at(1.5)
	_check(_ops("play") == 1, "分割の境目で鳴り直さない %d" % _ops("play"))


func _present_and_rewind() -> void:
	var tracks := [_picture("sound.play('thunder')")]
	canvas.stop_script_sounds()
	canvas.script_sound_log.clear()
	canvas.present(_shot(tracks))
	_check(canvas.script_sound_log.is_empty(), "present の中の採時では鳴らない")
	_at(0.0)
	_check(_ops("play") == 1, "出した後の採時で鳴る")
	_at(1.0)
	canvas.present(_shot(tracks))
	_check(canvas.script_sound_count() == 1 and _ops("play") == 1, "出し直しで鳴りかけは止まらない")
	_at(0.0)
	_check(_ops("play") == 2, "出し直すと覚えが消える")
	_at(1.0)
	_at(0.0)
	_check(_ops("play") == 3, "時刻 0 に戻すと覚えが消える")
	canvas.editor_backdrop = true
	canvas.present(_shot(tracks))
	_at(1.0)
	_check(_ops("play") == 3, "下見の出し直しでは覚えが残る %d" % _ops("play"))
	canvas.set_script_sound(false)
	canvas.present(_shot(tracks))
	_check(canvas.script_sound_count() == 0, "偽の描画面の present は止める")


func _conditions() -> void:
	var source := "sound.play('thunder'); if obj.time >= 1 then sound.play('rumble') end"
	_present([_picture(source)])
	canvas.preview_speed = 2.0
	_at(0.5)
	_check(canvas.script_sound_log.is_empty(), "速さが1倍でないと鳴らない")
	canvas.preview_speed = 1.0
	_at(0.6)
	_check(canvas.script_sound_count() == 1, "1倍に戻すと鳴る")
	canvas.set_preview_tracks({}, {}, "red")
	_at(0.7)
	_check(canvas.script_sound_count() == 0, "単独試聴中は止める")
	_present([_picture(source)])
	_at(0.5)
	canvas.set_script_sound(false)
	_check(canvas.script_sound_paused_count() == 1 and canvas.script_sound_count() == 1, "偽にすると一時停止")
	canvas.set_script_sound(true)
	_check(canvas.script_sound_paused_count() == 0, "真で再開")
	canvas.pause_dialogue_audio(true)
	_at(1.0)
	_check(canvas.script_sound_paused_count() == 1 and _ops("play") == 1, "会話の一時停止中は始めない")
	canvas.set_script_sound(false)
	canvas.set_script_sound(true)
	_check(canvas.script_sound_paused_count() == 1, "理由が両方外れるまで再開しない")
	canvas.pause_dialogue_audio(false)
	_at(1.0)
	_check(_ops("play") == 2 and canvas.script_sound_paused_count() == 0, "戻すと続きと、呼ばれていた音 %d" % _ops("play"))
	canvas.set_script_sound(false)
	_at(1.2)
	_check(canvas.script_sound_count() == 0, "偽で時刻が変わると止める")
	_present([_picture(source)])
	canvas.editor_backdrop = true
	canvas.seek(0.5, false)
	canvas.seek(0.5, false)
	_check(canvas.script_sound_log.is_empty(), "下見で時刻を動かした回と描き直しは鳴らない %s" % [canvas.script_sound_log])
	canvas.seek(1.0, true)
	_check(_ops("play", "rumble") == 1, "再生では鳴る")
	canvas.seek(2.0, false)
	_check(canvas.script_sound_count() == 0, "下見で時刻を動かすと鳴りかけを止める")


func _gain_and_length() -> void:
	_present([_picture("sound.play('thunder', {volume=80})")], {"audio_mix": {"sfx": 50.0}})
	canvas.monitor_gain = 0.5
	_at(0.5)
	var gains: Array = canvas.script_sound_gains()
	_check(gains.size() == 1 and is_equal_approx(gains[0], 0.2) and is_equal_approx(float(_first("play").get("gain", 0)), 0.2),
		"呼び出し×効果音×下見の音量 %s" % [gains])
	canvas.monitor_gain = 1.0
	_at(0.6)
	_check(is_equal_approx(canvas.script_sound_gains()[0], 0.4), "鳴っている間も下見の音量が効く")
	_present([_picture("sound.play('ten.wav', {speed=25})")])
	_at(0.5)
	canvas._process(29.0)
	_check(canvas.script_sound_count() == 1, "29 秒ではまだ鳴る")
	canvas.pause_dialogue_audio(true)
	canvas._process(5.0)
	_check(canvas.script_sound_count() == 1, "一時停止中は数えない")
	canvas.pause_dialogue_audio(false)
	canvas._process(1.5)
	_check(canvas.script_sound_count() == 0, "30 秒で止める")
