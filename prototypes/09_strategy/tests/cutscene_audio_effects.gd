# 音声フィルタ効果（AviUtl2 の 音量フェード・音量調整・モノラル化）を確かめる。
# 音の帯に付けたもの、段に置いた音声フィルタ効果（直前の音に掛かる）、音声フィルタオブジェクト（上の段の音すべて）。
# 採時の音の値と、再生用の Canvas が鳴らす音量・通り道（バス）の効果を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	folder = "user://audio-effects-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	_write_tone(folder.path_join("tone.wav"))
	_samples()
	await _playback()
	_finish()


func _sound(id: String, layer: int, effects := []) -> Dictionary:
	var track := {"id": id, "kind": "audio", "layer": layer, "start": 0.0, "end": 2.0,
		"source": folder.path_join("tone.wav"), "properties": {"volume": 1.0, "pan": 0.0}}
	if not effects.is_empty():
		track.attached_effects = effects
	return track


func _effect(title: String, properties := {}) -> Dictionary:
	var item := {"kind": Filters.AUDIO_EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	return item


func _band(title: String, layer: int, kind: String, properties := {}, start := 0.0, end := 2.0) -> Dictionary:
	var band := {"id": "band_%d" % layer, "kind": kind, "layer": layer, "start": start, "end": end}
	Filters.initialize(band, title)
	band.properties.merge(properties, true)
	return band


func _shot(tracks: Array) -> Dictionary:
	var sorted := tracks.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return {"duration": 2.0, "layer_order": "free", "tracks": sorted}


func _audio(shot: Dictionary, at: float) -> Dictionary:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	var result := {}
	for frame: Dictionary in Cuts.sample(shot, at, false).audio:
		result[frame.id] = frame.pose
	return result


func _about(got: Variant, expected: float, label: String, tolerance := 0.001) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


func _samples() -> void:
	# 音量フェード（イン 0.5 秒・アウト 0.5 秒）：帯は 0〜2 秒。
	var faded := _shot([_sound("tone", 1, [_effect("音量フェード", {"filter_45_01": 0.5, "filter_45_02": 0.5})])])
	_about(_audio(faded, 0.25).tone.volume, 0.5, "フェードインの途中")
	_about(_audio(faded, 1.0).tone.volume, 1.0, "フェードの間")
	_about(_audio(faded, 1.75).tone.volume, 0.5, "フェードアウトの途中")
	# 音量調整：音量 200%・左右 50。
	var loud := _audio(_shot([_sound("tone", 1, [_effect("音量調整", {"filter_47_01": 200.0, "filter_47_02": 50.0})])]), 1.0)
	_about(loud.tone.volume, 2.0, "音量調整の音量")
	_about(loud.tone.pan, 50.0, "音量調整の左右")
	# 左右は -100〜100 に収める。
	var edge := _sound("tone", 1, [_effect("音量調整", {"filter_47_02": 80.0}), _effect("音量調整", {"filter_47_02": 80.0})])
	_about(_audio(_shot([edge]), 1.0).tone.pan, 100.0, "左右は 100 まで")
	# モノラル化
	var mono := _audio(_shot([_sound("tone", 1, [_effect("モノラル化")])]), 1.0)
	_check(mono.tone.has("mono"), "モノラル化の印が付く")
	_check(not _audio(_shot([_sound("tone", 1)]), 1.0).tone.has("mono"), "効果が無ければモノラル化しない")
	# 無効にした効果は掛からない。
	var off := _effect("音量調整", {"filter_47_01": 50.0})
	off.enabled = false
	_about(_audio(_shot([_sound("tone", 1, [off])]), 1.0).tone.volume, 1.0, "無効にした効果は掛からない")
	# 段に置いた音声フィルタ効果：上の段で今鳴っている一番近い音に掛かり、帯の時刻で動く。
	var shot := _shot([_sound("far", 1), _sound("near", 2), _band("音量調整", 3, Filters.AUDIO_EFFECT, {"filter_47_01": 50.0}),
		_sound("below", 4)])
	var got := _audio(shot, 1.0)
	_about(got.near.volume, 0.5, "段の効果は直前の音に掛かる")
	_about(got.far.volume, 1.0, "もっと上の音には掛からない")
	_about(got.below.volume, 1.0, "下の段の音には掛からない")
	var fading := _band("音量フェード", 2, Filters.AUDIO_EFFECT, {"filter_45_01": 0.5, "filter_45_02": 0.0}, 1.0, 2.0)
	_about(_audio(_shot([_sound("tone", 1), fading]), 1.25).tone.volume, 0.5, "段のフェードは効果の帯の時刻で動く")
	# 音声フィルタオブジェクト：上の段で鳴っている音すべてに掛かる。
	shot = _shot([_sound("first", 1), _sound("second", 2), _band("音量調整", 3, Filters.AUDIO, {"filter_47_01": 25.0}),
		_sound("below", 4)])
	got = _audio(shot, 1.0)
	_about(got.first.volume, 0.25, "音声フィルタオブジェクトは上の音すべてに掛かる（1）")
	_about(got.second.volume, 0.25, "音声フィルタオブジェクトは上の音すべてに掛かる（2）")
	_about(got.below.volume, 1.0, "音声フィルタオブジェクトは下の音に掛からない")
	# 帯の効果 → 段の効果 → 音声フィルタオブジェクトの順に重なる。
	shot = _shot([_sound("tone", 1, [_effect("音量調整", {"filter_47_01": 50.0})]),
		_band("音量調整", 2, Filters.AUDIO_EFFECT, {"filter_47_01": 50.0}), _band("音量調整", 3, Filters.AUDIO, {"filter_47_01": 50.0})])
	_about(_audio(shot, 1.0).tone.volume, 0.125, "三つ重ねた音量")


func _playback() -> void:
	var canvas: Control = Canvas.new()
	root.add_child(canvas)
	canvas.present(_shot([_sound("tone", 1, [_effect("音量調整", {"filter_47_01": 50.0}), _effect("モノラル化")])]))
	canvas.seek(1.0, true)
	await process_frame
	var player: AudioStreamPlayer = canvas._playing.get("tone")
	_check(player != null, "音が鳴る")
	if player != null:
		_about(player.volume_linear / canvas.monitor_gain, 0.5, "鳴らす音量に音量調整が掛かる")
		var merge: AudioEffectStereoEnhance = canvas._audio_monos.get("tone")
		_check(merge != null and merge.pan_pullout == 0.0, "モノラル化で左右をまとめる")
		_check(AudioServer.get_bus_index(player.bus) > 0, "モノラル化の音は専用の通り道を通る")
	canvas.queue_free()
	await process_frame


func _write_tone(path: String) -> void:
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 8000
	var bytes := PackedByteArray()
	bytes.resize(audio.mix_rate * 6)
	for i in bytes.size() / 2:
		bytes.encode_s16(i * 2, roundi(sin(TAU * float(i) * 330.0 / audio.mix_rate) * 350.0))
	audio.data = bytes
	audio.save_to_wav(path)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
