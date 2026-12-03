# 戦闘演出の重なりを、再生履歴に依存せず時刻と指定順から決める試験。
extends SceneTree

const Cutscenes := preload("res://scripts/battle_cutscene.gd")
const Viewer := preload("res://scripts/gimmick_view.gd")
const AUDIO_RELEASE_TIMEOUT_MS := 1500
var passed := 0
var failed := 0
var _playback_ids := {}


func _initialize() -> void:
	_run.call_deferred()


# 時刻からの選択と、実際の演出表示が持つ音の状態を確かめる。
func _run() -> void:
	var cues: Array[Dictionary] = [
		{"index": 0, "start": 0.0, "length": 3.0, "order": null},
		{"index": 1, "start": 1.0, "length": 1.0, "order": null},
		{"index": 2, "start": 1.0, "length": 1.0, "order": null},
		{"index": 3, "start": 0.5, "length": 1.0, "order": 10},
		{"index": 4, "start": 1.0, "length": 2.0, "order": -5},
		{"index": 5, "start": 1.25, "length": 1.0, "order": -5},
	]
	_check(Cutscenes.layer_order({}) == null and Cutscenes.layer_order({"cutscene_order": 0}) == 0,
		"省略と重ね順0を区別する")
	_check(Cutscenes.layer_order({"cutscene_order": -1000.0}) == -1000
		and Cutscenes.layer_order({"cutscene_order": 1000}) == 1000, "再読込した整数と上下限を受け取る")
	_check(Cutscenes.layer_order({"cutscene_order": "4"}) == null
		and Cutscenes.layer_order({"cutscene_order": true}) == null
		and Cutscenes.layer_order({"cutscene_order": NAN}) == null
		and Cutscenes.layer_order({"cutscene_order": 0.5}) == null
		and Cutscenes.layer_order({"cutscene_order": 1001}) == null, "無効な指定では従来の扱いに戻る")
	_check(_ids(Cutscenes.active_layers(cues, 0.0)) == [0], "既存の演出を開始時刻に表示")
	_check(_ids(Cutscenes.active_layers(cues, 1.0)) == [2, 4, 3],
		"最新の従来演出を残し、その上に重ね順で表示")
	var overlap := _ids(Cutscenes.active_layers(cues, 1.25))
	_check(overlap == [2, 4, 5, 3], "重ね順が同じときは台本の後ろを上にする")
	_check(_ids(Cutscenes.active_layers(cues, 1.5)) == [2, 4, 5], "終了時刻になった演出を除く")
	_check(_ids(Cutscenes.active_layers(cues, 2.0)) == [0, 4, 5], "手前の従来演出が終わると前の演出に戻る")
	_check(Cutscenes.active_layers(cues, 3.0).is_empty(), "全部が終わると演出が残らない")
	_check(_ids(Cutscenes.active_layers(cues, 1.25)) == overlap, "巻き戻しでも同じ時刻は同じ順になる")
	_check_audio()
	# 停止した音声は、再生ノードが消えた後も音声サーバーの次の処理まで残る。
	var playback_ids := _playback_ids.keys()
	var deadline := Time.get_ticks_msec() + AUDIO_RELEASE_TIMEOUT_MS
	await process_frame
	while playback_ids.any(is_instance_id_valid):
		if Time.get_ticks_msec() >= deadline:
			_check(false, "停止した音声の解放を確認できなかった")
			break
		await process_frame
	print("戦闘演出の重ね順　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 描く順に取り出した演出を台本内の番号で比べる。
func _ids(cues: Array[Dictionary]) -> Array[int]:
	var ids: Array[int] = []
	for cue: Dictionary in cues:
		ids.append(cue.index)
	return ids


# 二つの演出で同じ音を使い、中断・終了・音なしの下見でそれぞれ止める。
func _check_audio() -> void:
	var source := ProjectSettings.globalize_path("user://cutscene-layers-%d.wav" % Time.get_ticks_usec())
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(8000 * 2 * 6)
	wav.data = data
	if not _check(wav.save_to_wav(source) == OK, "中断を確認するための音を一時保存"):
		return
	var viewer := Viewer.new()
	root.add_child(viewer)
	viewer._cutscene_cues.assign([
		{"index": 0, "start": 0.0, "length": 4.0, "order": null},
		{"index": 1, "start": 1.0, "length": 1.0, "order": null},
		{"index": 2, "start": 0.5, "length": 2.5, "order": 0},
	])
	for length: float in [4.0, 1.0, 2.5]:
		viewer._items.append({"tr": {"shot": {"duration": length, "tracks": [
			{"id": "sound", "kind": "audio", "start": 0.0, "end": length, "source": source},
		]}}})
	_sample_audio(viewer, 0.75, true)
	var first := viewer._cutscene
	var overlay: Control = viewer._cutscene_overlays.get(2)
	if _check(first != null and overlay != null and first._playing.size() == 1 and overlay._playing.size() == 1,
			"重ねた二件が、同じ識別子の音でも別々に再生する"):
		var initial: AudioStreamPlayer = first._playing.values()[0]
		var upper: AudioStreamPlayer = overlay._playing.values()[0]
		_sample_audio(viewer, 1.25, true)
		_check(not initial.playing and first._playing.size() == 1 and first._playing.values()[0] != initial
			and overlay._playing.values() == [upper], "従来演出の交代で上の演出の音を作り直さない")
		_sample_audio(viewer, 3.0, true)
		_check(not upper.playing and viewer._cutscene_overlays.is_empty() and first._playing.size() == 1,
			"重ねた演出の終了コマではその音だけを止める")
		_sample_audio(viewer, 0.75, false)
		overlay = viewer._cutscene_overlays.get(2)
		_check(overlay != null and overlay._playing.is_empty() and first._playing.is_empty(),
			"逆向きに時刻を移す下見では、両方の演出を無音にする")
		_sample_audio(viewer, 4.0, true)
		_check(not first.visible and first._playing.is_empty() and viewer._cutscene_overlays.is_empty(),
			"すべてが終了すると画面にも音にも演出が残らない")
	viewer.queue_free()
	DirAccess.remove_absolute(source)


# 再生部品を保持せず、その試験で作った音声の番号だけを後片付けに渡す。
func _sample_audio(viewer: Viewer, at: float, audible: bool) -> void:
	viewer._update_cutscene_layers(at, audible)
	for player: AudioStreamPlayer in viewer.find_children("*", "AudioStreamPlayer", true, false):
		if player.has_stream_playback():
			_playback_ids[player.get_stream_playback().get_instance_id()] = true


# 合計と失敗した項目を表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
