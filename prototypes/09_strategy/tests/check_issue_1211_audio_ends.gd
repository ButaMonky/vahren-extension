# #1211: 4秒の生成PCMを10秒の環境音帯で繰り返し、作者下見と通常イベントを比較する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
var failures := 0
var total := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, label: String) -> void:
	total += 1
	failures += int(not value)
	print(label, " ", value)

# 秒ごとに幅を変え、読み出し位置に応じてPCMが異なる素材を生成する。
func wave(path: String) -> void:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 8000
	var bytes := PackedByteArray()
	bytes.resize(64000)
	for i: int in 32000:
		bytes.encode_s16(2 * i, roundi(sin(TAU * i * 0.03125) * (1000 + floori(float(i) / 8000.0) * 2500)))
	stream.data = bytes
	assert(stream.save_to_wav(path) == OK)

# 再生開始位置を知らずに波形だけを比べず、プレーヤーの時刻と素材の実PCMを両方調べる。
func playback(canvas: Control, id: String, time: float, expected: float) -> bool:
	var p: Variant = canvas._playing.get(id)
	if not p is AudioStreamPlayer or not p.playing or not p.stream is AudioStreamWAV:
		return false
	var chosen: float = float(canvas._audio_origins.get(id, -999.0)) + time
	if absf(chosen - expected) > 0.015:
		return false
	var stream: AudioStreamWAV = p.stream
	var read := stream.instantiate_playback()
	read.start(chosen)
	var pcm: PackedVector2Array = read.mix_audio(1.0, 440)
	read.stop()
	var peak := 0.0
	for value: Vector2 in pcm:
		peak = maxf(peak, absf(value.x))
	var expected_peak: float = (1000 + floorf(expected) * 2500.0) / 32768.0
	return absf(peak - expected_peak) < 0.035

func clip(id: String, path: String, extras: Dictionary = {}) -> Dictionary:
	var base := {"id": id, "kind": "audio", "source": path, "start": 0.0, "end": 10.0}
	base.merge(extras, true)
	return base

func _run() -> void:
	var path := ProjectSettings.globalize_path("user://ambient-loop-%d-%d.wav" % [OS.get_process_id(), Time.get_ticks_usec()])
	wave(path)
	var d: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var shot := {"duration": 11.0, "markers": [{"time": 5.0, "kind": "stop", "name": "待つ", "preview_wait": 6.0}], "tracks": [
		clip("ambience", path, {"audio_loop": true}), clip("regular", path),
		clip("source_in", path, {"source_in": 1.0, "audio_loop": true}),
		clip("voice", path, {"audio_group": "voice", "audio_loop": true}),
		clip("outside", path, {"source_in": 4.0, "audio_loop": true}),
		clip("missing", path + ".missing", {"audio_loop": true})]}
	d.events = [{"id": "ambient", "name": "環境音", "start": "play", "nodes": [
		{"id": "play", "kind": "shot", "next": "done", "shot": shot}, {"id": "done", "kind": "end"}]}]
	d.intro_events = {"blue": "ambient"}
	var map := Editor.new()
	map.initial_data = d
	root.add_child(map)
	var ev = map._open_events("ambient", "play")
	var book = ev._shot
	await process_frame
	book.select_track(0)
	book._settings_open = true
	book._rebuild()
	var toggle := book.find_child("StoryAudioLoopToEnd", true, false) as CheckBox
	check(toggle != null and toggle.button_pressed, "作者欄に有効な繰り返しが出る")
	if toggle != null:
		toggle.button_pressed = false
		check(not book.shot.tracks[0].has("audio_loop"), "オフは通常音声を保存する")
		toggle = book.find_child("StoryAudioLoopToEnd", true, false) as CheckBox
		toggle.button_pressed = true
		check(book.shot.tracks[0].get("audio_loop", false), "選んだ帯にだけ設定が反映")
	book.select_track(3)
	check(book.find_child("StoryAudioLoopToEnd", true, false) == null, "台詞用音声に繰り返し欄を出さない")
	book.select_track(4)
	var no_interval := book.find_child("StoryAudioSourceEndInfo", true, false) as Label
	check(no_interval != null and "繰り返せる音がありません" in no_interval.text, "有効な再生区間が無い理由を表示")
	book.seek(6.25)
	book._play.pressed.emit()
	book.set_process(false)
	check(playback(book._canvas, "ambience", 6.25, 2.25), "2周目の位置へ直接シーク")
	book.pause()
	book.seek(0.25)
	book._play.pressed.emit()
	book.set_process(false)
	var view: Control = book._canvas
	check(playback(view, "ambience", 0.25, 0.25) and playback(view, "regular", 0.25, 0.25), "下見:両方の帯が実PCMを開始")
	check(not view._playing.has("outside") and not view._playing.has("missing"), "再生区間無し・不明素材は無音")
	book._process(3.75)
	check(playback(view, "ambience", 4.0, 0.0), "下見:音源の終わりぴったりで折り返す")
	book._process(0.25)
	check(playback(view, "ambience", 4.25, 0.25), "下見:4秒で先頭へ")
	check(playback(view, "source_in", 4.25, 2.25), "下見:開始1秒から末尾の3秒間を周回")
	check(not view._playing.has("regular") and not view._playing.has("voice"), "通常帯と台詞用は延長しない")
	book._process(0.9)
	check(book._preview_clock.waiting and is_equal_approx(book.time, 5.0), "下見:クリック停止")
	book._process(1.4)
	check(book._preview_clock.waiting and is_equal_approx(book.time, 5.0) and not view._playing.has("ambience"), "下見:待ち時間を消費せず通常帯は止音")
	book._release_preview_wait()
	book._process(3.25)
	check(playback(view, "ambience", 8.25, 0.25), "下見:クリック後8秒で2度目の先頭へ")
	book._process(1.75)
	check(not view._playing.has("ambience"), "下見:10秒の帯を超えると止音")
	map.queue_free()
	var game := Player.new()
	game.project = d
	root.add_child(game)
	assert(game.begin(d.events[0], {}))
	game.set_process(false)
	game._process(4.25)
	check(playback(game._canvas, "ambience", 4.25, 0.25), "通常イベント:4秒で先頭へ")
	game._process(1.0)
	check(game._stop_state.waiting, "通常イベント:クリック停止")
	game._process(1.0)
	check(game._stop_state.waiting and not game._canvas._playing.has("ambience"), "通常イベント:待ちを保持")
	game._continue_shot()
	game._process(3.25)
	check(playback(game._canvas, "ambience", 8.25, 0.25), "通常イベント:解除後8秒で2度目の先頭へ")
	game._process(1.85)
	check(not game._canvas._playing.has("ambience"), "通常イベント:帯の末尾で止音")
	game.queue_free()
	await process_frame
	await _check_right_edge(path)
	DirAccess.remove_absolute(path)
	print("#1211 ", total - failures, "/", total)
	quit(int(failures != 0))

# 実際の作業面のガイドで、ループを選んだ有効な環境音だけ元素材より長くする。
func _check_right_edge(path: String) -> void:
	var book := Board.new()
	root.add_child(book)
	var ordinary := {"id": "drag", "kind": "audio", "source": path, "start": 0.0, "end": 4.0, "layer": 1}
	book.edit_shot({"duration": 12.0, "layer_order": "free", "tracks": [ordinary]})
	await process_frame
	var item: Dictionary = book.shot.tracks[0]
	var guide: Dictionary = book._band_drag_plan(item, 3, 6.0)
	check(is_equal_approx(guide.guide[1], 4.0), "右端を伸ばす: 未設定は元音源の上限を維持")
	item.audio_loop = true
	guide = book._band_drag_plan(item, 3, 6.0)
	check(is_equal_approx(guide.guide[1], 10.0), "右端を伸ばす: ループONは帯を伸ばせる")
	var left: Dictionary = book._band_drag_plan(item, 2, 1.0)
	check(is_equal_approx(left.guide[0], 1.0), "ループONでも左端のトリムは従来どおり")
	guide = book._band_drag_plan(item, 3, 30.0)
	check(is_equal_approx(guide.guide[1], 12.0), "ループONでも作品尺を越えない")
	item.audio_group = "voice"
	guide = book._band_drag_plan(item, 3, 6.0)
	check(is_equal_approx(guide.guide[1], 4.0), "ループの印があっても台詞音の右端は従来どおり")
	item.erase("audio_group")
	item.source_in = 4.0
	guide = book._band_drag_plan(item, 3, 6.0)
	check(is_equal_approx(guide.guide[1], 4.0), "有効な周回区間が無い音は右端の上限を保つ")
	book.queue_free()
	await process_frame
