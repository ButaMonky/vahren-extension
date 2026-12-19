# 音の帯でPCM波形・無音・素材の終わりを確かめ、戻り方向へのスクラブと再生を試す。
extends SceneTree

const Editor := preload("res://scripts/strategy/cutscene_editor.gd")
const Waveform := preload("res://scripts/strategy/cutscene_waveform.gd")
const WAIT_VORBIS := "res://data/games/four_lands_title.ogg"
const WAIT_VORBIS_SHA := "a1cbe22955c226d68ee963cff7dfb8b3c042b93f9fe1406d960ed92ecc068e4c"


class ScheduledProbe extends Waveform:
	var advances := 0

	func _init(path: String) -> void:
		super(path)

	func advance() -> void:
		advances += 1
		super.advance()


# ffmpegのsineで作成した44.1kHz・0.25秒のMP3。末尾の数サンプルが公称長より短い。
const SHORT_MP3 := (
	"SUQzBAAAAAAAIlRTU0UAAAAOAAADTGF2ZjYzLjUuMTAxAAAAAAAAAAAAAAD/+0DAAAAAAAAAAAAAAAAAAAAAAABJbmZvAAAADwAA" +
	"AAsAAAUzADc3Nzc3Nzc3N0tLS0tLS0tLS19fX19fX19fX3Nzc3Nzc3Nzc4eHh4eHh4eHh5ubm5ubm5ubm6+vr6+vr6+vr8PDw8PD" +
	"w8PDw9fX19fX19fX1+vr6+vr6+vr6////////////wAAAABMYXZjNjMuNy4AAAAAAAAAAAAAAAAkBC8AAAAAAAAFM3XEiuUAAAAA" +
	"AP/7EMQAAAR0E1VUkIAwpgmvNxogAgABrTlAAAFZOj1QUAgGCQHwfB8HygIAgGEQfB/UCDsTh/iDcAST9sBgOBwOAAAAAAAoiSqZ" +
	"FGQI6QJIFqP3hQHwExvwIpQvqBoS/CQNKgoAGDAA//sSxAKDxVgdIB3gACibA+NBr2hMzAkAvEAEhgDgeGfu9qZjA5ZhxBEmDAB+" +
	"YEIGBgUgTGBeA8WatJWHmCCGZPnEtGF+KKar1KJqfiimGEDMc96Z9KZo8ZuOYkK4lOCbvpow0OMOHTHT//sQxAODxQQfGA37IkCt" +
	"hGKBv2xIgz6DMK8b41DOHDTrG0MJ4G01zAIGbqh1fmsGyaWhz9f0JEGJiJmxwbvGmJcO0cFfXBv8DuGJqE+cIyGeIxmZ+Zk8GLCz" +
	"B4xT4B/6voowoRMPHDH/+xLEAwPFAB8YDfsiQKsEIoG/bEijsz2GMKYck02+azS4G/MJcHA0kQEEbyZ2+GuEzWeDf6/oR/MUDjOT" +
	"U3qEMTUcc4VuITgjHJMToJo4VlM7RzMD4y99MVF10S+oDn7PujCxAwwfMZP/+xDEA4PFAB8YDfsiQKcEIoGvbEjDOIkwnx0jSk60" +
	"NIUcgwjAdTNUAwpwoHdybALNp0Ofp+hJAy403TA/v8xOhsDh/2COEobQxPwlThmIzpIMvQTLH4xIYXXKMwT/d6owoRMNHjFj0//7" +
	"EsQEA8T8HxgN+yJAnIPjAa9oTDWMMJQd00b++zROHTMIUHgyGQcUcRp46ALJfs8G/0/Yr8xQA0507lQw8RNzaknlNnsTsw8gZjwx" +
	"TSsTNLDM3TDjWuU4JnPrMKKMMZMe0NN7MHkaY//7EMQGg8SkHxoNeyJgkAPjga9oTTrtWjOVGcMGgGsAqBwpujHNOCpWbTpr9TQA" +
	"cHMwMOC3MLYNw1LXNDUMDeMLkEU4iwyh4xp0xUICBH/qBlUwgswpgxjU0fwwbhrTN72RM2AaUwYQ//sSxAsDxKwfGg17ImCEg6PB" +
	"n2RNbAYuLFG4KdMQOqaDPBv9TVwwA0xT2oMJ8LE0mF9TR9C1MKADY+YzPZMZYw+QaDGAxTAhgATMKsMxrMFcXoy2sDjLFFyMEgF8" +
	"RpDwoGuOBkMdb6ys//sQxBGDxFwfHA17ImiPA+OBr2hNx0MFmaEHFWmF4GAaqbLxqYBhGF6B6cRUZQ8Ys6YaIDAj/1CyMECzAxgw" +
	"g3MbgDBeG5Mwve0y9BsTBNByGHSZIBenW0EVNBnjP6AAAYo5NYHLdt7/+xLEF4BEuB8aDfsiYPcN5za2YAVwoCGFFR+mie+nmPhq" +
	"EZe8BA5adlbgNcsfomTT1jCCDgAIy09iHIABDnkyabH34x7tiY/gihAAAGcGcHYGgOBQIAAAAABSoAqvDGRFvAx9A3KJYvb/+xDE" +
	"D4AIiH1v+TiQEAAANIOAAAQaCBLGSeAqQMcM+V8R2RcbxCoo1+GrhSItA+hx/+aGoVBT8PuFakxBTUUzLjEwMSAoYmV0YSAzKaqq" +
	"qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqg=="
)
const SILENCE_MP3 := "/+MYxAAAAANIAAAAAExBTUUzLjEwMSAoYmV0YSAzKVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV/+MYxDsAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV/+MYxHYAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV/+MYxLEAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV"

# ffmpegのaevalsrcで作った、前半が無音で後半に440 Hzの正弦波がある8 kHzのMP3。
const TONE_MP3 := (
	"/+MYxAAAAANIAAAAAExBTUUzLjEwMSAoYmV0YSAzKVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVMQU1FMy4xMDEgKGJldGEgMylV"
	+ "/+MYxDsAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVMQU1FMy4xMDEgKGJldGEgMylV"
	+ "/+MYxHYAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVX/D4xO5XD4/6g1WO8L/g2z9BsL"
	+ "/+MYxLEAAANIAAAAAJsDDoQNSZC1v9vgFQAoBOBPAvA8P//JgwhKHB6FA4PT///NEi4aJFw0SMDT/8CBkEAIGQQ//xwZIDjK"
	+ "/+MYxMQAAANIAAAAAB///5lD0gIIK6toIAHP/////TRMAAHvhYBf////8woD0sqFpoEIveFgTMi3fQC+DQONEGYDgaHCHYAC"
	+ "/+MYxMQAAANIAAAAAGJEfASb/8dpIBFiRLgcokTT//xxGLEkYsXkWMv/DQMgsCoqEv/xKs6JVnRL//rDQlGgrf////////1/"
	+ "/+MYxMQAAANIAUAAAP///jUMAfATDApwLwwBkBxHADYWAuzBJgJ4xN8hKMnlPRj7q2dU5yZG7MiIFdzDmgFUwg8I+MF+BPzA"
	+ "/+MYxP8U+bKoAZRoABUDuMDXArDAnQHZkFrL//1f//T/////b0r///zUDAwBsAXMA4AGgwB2AoDcYDGCImCJBKRhaI9ybAFx"
	+ "/+MYxOYZ6WKUwZ1oAFJmwoxaYUMEXGCdgl5gaAGccE7G5oZoxAZKLs1d//6K//r/zcDwwB4AdMBHARDAcgGcwKQDJMDFBSDB"
	+ "/+MYxLkW6K4gAd8AADIJ7MKvH+jWSOmQzIEZQMIuCGzAyQPAwBgBTNeEOwjOKYNMTZv3///////d///1Vf/6v6zgIQZgQDoA"
	+ "/+MYxJgQYKYsAIf2ZIFeBhNE0BjxEUBm2BOBs1D2Y8UE1H8YpSRxhAQsY0KB8mF5AcRgy4IWdb5mpXxib6CGZhTf//V//9P/"
	+ "/+MYxJESiKosAIf0ZP9P/9vT/oX//////////////7K+TABQCQwHYBUMAcAaDApwD8wOkHvMFlBXjBhga01mbutMnZL/zHJx"
	+ "/+MYxIETIKYcALf2gAdMNlCnzBHwBEwAMCpMEVA4TAmwI0wGEAJZr//9CiSSf////93Hjfty////+6bA0xhijfsyMwkHe4yk"
	+ "/+MYxG8UWKYsAV8AANZcWgl8wCOgp0BSf+v4BrCiB2ByB2iV//+O8kh4EwukudNv//8lDiJudSNFMb//lQIHAdAgcP//yoEN"
	+ "/+MYxFgYUba0KZtoAAeeaQ///80h5qoa5AB2qt7zO+ZztVY1VXNBQDppGWqnI68zOeiUlgaeCp4FQ0WDigaeJfDkGniWsNKB"
	+ "/+MYxDEOkLrAWcYIApg0eK1gryx7iWpMQU1FMy4xMDEgKGJldGEgMymqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq"
)

var passed := 0
var failed := 0


# 場面の初期化後に試験画面を開く。
func _initialize() -> void:
	call_deferred("_run")


# ゲームの再生機能を残したまま、実際の編集画面に波形が出ることを確かめる。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://waveform-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var work := Editor.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _exercise(work, folder)
	work.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	await process_frame
	print("音の波形　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 4秒のPCMと、無音・発音・破損を持つMP3の素材を使う。
func _exercise(work, folder: String) -> void:
	var mono := folder.path_join("mono.wav")
	var stereo := folder.path_join("stereo.wav")
	var mp3 := folder.path_join("silence.mp3")
	var compressed := Marshalls.base64_to_raw(SILENCE_MP3)
	var tone := folder.path_join("tone.mp3")
	var broken := folder.path_join("broken.mp3")
	if not _check(_wav(mono, false) and _wav(stereo, true) and _write(mp3, compressed)
			and _write(tone, Marshalls.base64_to_raw(TONE_MP3))
			and _write(broken, "broken".to_ascii_buffer()),
			"無音と強弱を持つ8ビット、片方だけ鳴る16ビット、MP3の素材を作る"):
		return
	var short_path := folder.path_join("short.mp3")
	if not _check(_write(short_path, Marshalls.base64_to_raw(SHORT_MP3)), "公称長を持つMP3を作る"):
		return
	var removed := Waveform.new(short_path)
	removed.advance()
	removed = null
	var short_wave := Waveform.new(short_path)
	var deadline := Time.get_ticks_msec() + 4000
	while not short_wave.done and Time.get_ticks_msec() < deadline:
		short_wave.advance()
		await process_frame
	_check(short_wave.done and is_equal_approx(short_wave.seconds, 0.25)
		and short_wave.analyzed == short_wave.seconds and not short_wave.peaks.is_empty()
		and short_wave.peaks[-1] > 0.01, "読込中の帯を外しても次のMP3の末尾まで波形を保持する")
	var tracks := [
		_audio("mono", "素材の後ろに空き", mono, 2.0, 7.0),
		_audio("stereo", "途中で切る音", stereo, 0.5, 3.0),
		_audio("mp3", "圧縮音声", mp3, 8.0, 10.0),
		_audio("tone", "無音から始まるMP3", tone, 0.0, 2.0),
		_audio("tone_trim", "発音区間から始まるMP3", tone, 2.0, 4.0),
		_audio("broken", "破損したMP3", broken, 10.0, 11.0),
		{"id": "title", "kind": "text", "title": "場面の字幕", "start": 0.0, "end": 11.0,
			"properties": {"text": "港の鐘\n音の長さと無音をタイムラインで確認", "x": 960.0, "y": 540.0}, "keys": {}},
	]
	tracks[4].source_in = 0.8
	var original := tracks.duplicate(true)
	work.edit_shot({"duration": 11.0, "tracks": tracks})
	if not _check(work._timeline.has_method("_audio_waveform"), "タイムラインに波形表示がある"):
		return
	var wait_until := Time.get_ticks_msec() + 4000
	while work._timeline.is_processing() and Time.get_ticks_msec() < wait_until:
		await process_frame
	var waves: Array[Waveform] = []
	for index in 6:
		waves.append(work._timeline._audio_waveform(tracks[index]))
	if not _check(waves.all(func(wave): return wave != null and wave.done), "編集を止めずWAVとMP3の解析を終える"):
		return
	var a = waves[0]
	var b = waves[1]
	_check(is_equal_approx(a.seconds, 4.0) and is_equal_approx(b.seconds, 4.0), "モノラルとステレオの実際の素材長は4秒")
	if not _check(not a.peaks.is_empty() and not b.peaks.is_empty(), "8ビットと16ビットの波形を作る"):
		return
	_check(_peak(a, 0.5) == 0.0 and is_equal_approx(_peak(a, 1.5), 0.75) and _peak(a, 2.5) == 0.0,
		"8ビットの無音と強い区間を区別する")
	_check(is_equal_approx(_peak(b, 1.5), 0.5) and is_equal_approx(_peak(b, 3.5), 0.375),
		"16ビットの左右をまとめ、片側の負のピークも描く")
	_check(waves[2].seconds > 0.0 and not waves[2].peaks.is_empty() and waves[2].message.is_empty()
		and waves[2].peaks.count(0.0) == waves[2].peaks.size(), "無音のMP3を解析して無音波形を作る")
	_check(waves[3] == waves[4], "途中開始を指定した帯も同じMP3の解析を共有する")
	if _check(waves[3].seconds > 0.95 and not waves[3].peaks.is_empty() and waves[3].message.is_empty(),
			"発音があるMP3の波形と素材長を取得する"):
		_check(_peak(waves[3], 0.25) < 0.01 and _peak(waves[3], 0.90) > 0.3,
			"MP3の前半の無音と後半の発音を素材時刻で区別する")
	_check(waves[5].peaks.is_empty() and waves[5].message.contains("解析不可"),
		"破損したMP3は無音波形と区別する")
	var partial := Waveform.new(mono)
	partial.advance()
	partial.advance()
	_check(not partial.done and partial.analyzed > 0.0 and partial.analyzed < partial.seconds,
		"すべて読み終える前に解析済みの箇所を表示できる")

	await _check_screen(work)
	_check(work._timeline._audio_waveform(tracks[0]) == a, "スクラブで波形を解析し直さない")
	_check(work.shot.tracks == original, "波形で保存データを変えない")
	work.seek(3.4)
	work._toggle()
	work.set_process(false)
	_check(work._canvas._playing.has("mono") and work._canvas._playing.mono.stream is AudioStreamWAV
		and not work._canvas._playing.has("stereo"), "WAVを再生し、帯が終わった音は鳴らさない")
	work.seek(6.5)
	_check(not work._canvas._playing.has("mono"), "帯が続いていても素材の終わりで再生が止まる")
	work.seek(8.02)
	_check(work._canvas._playing.has("mp3") and work._canvas._playing.mp3.stream is AudioStreamMP3,
		"解析した実ファイルのMP3も再生できる")
	work.pause()
	await _check_decoder_scheduling(work._timeline, mono, tone, broken)


# テストの待ちだけを固定し、解放後は既存の実デコーダーを使う。
func _held_codec(path: String, format: String, gate: Semaphore) -> AudioStream:
	gate.wait()
	return Waveform._load_compressed(path, format)


func _wave_tick(line) -> void:
	line._process(0.0)
	line.set_process(false)  # この試験は同じ一刻みを直接観測する。


func _drain_wave_schedule(line, waves: Array) -> bool:
	var deadline := Time.get_ticks_msec() + 12000
	while waves.any(func(wave): return not wave.done) and Time.get_ticks_msec() < deadline:
		_wave_tick(line)
		await process_frame
	return waves.all(func(wave): return wave.done)


func _check_decoder_scheduling(line, mono: String, tone: String, broken: String) -> void:
	if not _check(FileAccess.get_sha256(WAIT_VORBIS) == WAIT_VORBIS_SHA,
			"10秒の既存Vorbisを元のバイトのまま使う"):
		return
	var saved: Dictionary = line._waveforms
	var held := ScheduledProbe.new(tone)
	var vorbis := ScheduledProbe.new(WAIT_VORBIS)
	var pcm := ScheduledProbe.new(mono)
	pcm.advance()  # WAVのヘッダーは確認済み。読み始めを待ちに巻き込まない。
	var gate := Semaphore.new()
	var worker := Thread.new()
	if not _check(worker.start(_held_codec.bind(tone, "mp3", gate)) == OK, "MP3の読込み待ちを作る"):
		return
	held._loader = worker
	line._waveforms = {tone: held, WAIT_VORBIS: vorbis, mono: pcm}
	line.set_process(false)
	for _frame in 6:
		_wave_tick(line)
	_check(held.advances == 0 and vorbis.advances == 0 and pcm.analyzed > 0.0,
		"係留MP3を回さず、二本目の圧縮読込みも始めず、準備済みWAVを進める")
	line.sync_waveforms([{"kind":"audio", "source":WAIT_VORBIS}, {"kind":"audio", "source":mono}])
	line.set_process(false)
	gate.post()
	_check(await _drain_wave_schedule(line, [vorbis, pcm])
		and not line._waveforms.has(tone) and line._audio_waveform({"source":WAIT_VORBIS}) == vorbis
		and pcm.peaks == saved[mono].peaks and pcm.analyzed == saved[mono].analyzed
		and vorbis.message.is_empty() and not vorbis.peaks.is_empty() and vorbis.analyzed == vorbis.seconds,
		"外したMP3を採用せず、WAVのピークを保ちVorbisが完了する")
	if not worker.is_alive():
		held._loader = null
		worker.wait_to_finish()
	held = null  # 遅い場合は既存のWaveform退役処理に任せる。

	var ready_mp3 := ScheduledProbe.new(tone)
	ready_mp3.advance()
	var mp3_deadline := Time.get_ticks_msec() + 4000
	while ready_mp3._loader != null and ready_mp3._loader.is_alive() and Time.get_ticks_msec() < mp3_deadline:
		await process_frame
	ready_mp3.advance()  # 音の集計前に、実loaderの結果だけを採用する。
	if _check(ready_mp3.seconds > 0.0 and ready_mp3.analyzed == 0.0 and not ready_mp3.done,
			"最初のピーク前のMP3を用意する"):
		var waiting_vorbis := ScheduledProbe.new(WAIT_VORBIS)
		var vorbis_gate := Semaphore.new()
		var vorbis_worker := Thread.new()
		if _check(vorbis_worker.start(_held_codec.bind(WAIT_VORBIS, "ogg", vorbis_gate)) == OK, "Vorbisを係留する"):
			waiting_vorbis._loader = vorbis_worker
			line._waveforms = {WAIT_VORBIS: waiting_vorbis, tone: ready_mp3}
			for _frame in 6:
				_wave_tick(line)
			_check(waiting_vorbis.advances == 0 and ready_mp3.analyzed > 0.0,
				"係留Vorbisを回さず、準備済みMP3を描画用のピークまで進める")
			# 待ちだけの状態からは手動で進めず、通常のフレーム通知に戻す。
			line._waveforms = {WAIT_VORBIS: waiting_vorbis}
			line.set_process(true)
			line._process(0.0)
			_check(line._wav_view_worker == null and line._wav_view_request.is_empty()
				and vorbis_worker.is_alive() and line.is_processing(),
				"最後のVorbisがデコーダー待ちだけでもフレーム更新を保つ")
			vorbis_gate.post()
			var resume_deadline := Time.get_ticks_msec() + 12000
			while line.is_processing() and not waiting_vorbis.done and Time.get_ticks_msec() < resume_deadline:
				await process_frame
			_check(waiting_vorbis.done and waiting_vorbis._loader == null and not line.is_processing(),
				"通常フレームで完了を回収し、未完了がなければフレーム更新を止める")
			line.set_process(false)
			line._waveforms = {WAIT_VORBIS: waiting_vorbis, tone: ready_mp3}
			_check(await _drain_wave_schedule(line, [waiting_vorbis, ready_mp3])
				and waiting_vorbis.peaks == vorbis.peaks and ready_mp3.peaks == saved[tone].peaks,
				"Vorbisの準備完了後に両素材の同じピークを出す")

	var vorbis_reference := Waveform.new(WAIT_VORBIS)
	var rejected := Waveform.new(broken)
	var recovered := Waveform.new(tone)
	line._waveforms = {broken: rejected, WAIT_VORBIS: vorbis_reference, tone: recovered}
	_check(await _drain_wave_schedule(line, [rejected, vorbis_reference, recovered])
		and rejected.message.contains("解析不可") and rejected.peaks.is_empty()
		and vorbis_reference.message.is_empty() and vorbis_reference.peaks == vorbis.peaks
		and recovered.message.is_empty() and recovered.peaks == saved[tone].peaks,
		"壊れたMP3の後もVorbisとMP3を進め、双方のピークを変えない")
	line._waveforms = saved
	line.set_process(false)


# 帯を越える音が描かれず、タイムラインを押したまま逆にドラッグすると再生位置も戻る。
func _check_screen(work) -> void:
	var timeline: Control = work._timeline
	await process_frame
	_mouse(timeline, work._timeline.pixel(6.5), true)
	var before: float = work.time
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = timeline.get_global_transform() * Vector2(work._timeline.pixel(3.0), 14)
	root.push_input(motion)
	_check(absf(before - 6.5) < 0.02 and absf(work.time - 3.0) < 0.02 and work._timeline.dragging,
		"離す前の逆ドラッグで再生位置を3秒へ戻す")
	_mouse(timeline, work._timeline.pixel(3.0), false)
	await process_frame
	await RenderingServer.frame_post_draw
	var scene := root.get_texture().get_image()
	# 同じ画面の波形なしとの差分を取り、帯名の白文字を発音と誤認しない。
	timeline.show_waveform = false
	timeline.queue_redraw()
	await RenderingServer.frame_post_draw
	var plain := root.get_texture().get_image()
	timeline.show_waveform = true
	timeline.queue_redraw()
	var loud := _pixel(scene, work, 3.5, 0, 5.0)
	var silence := _pixel(scene, work, 4.5, 0, 5.0)
	var long_band := _pixel(scene, work, 6.5, 0, 0.0)
	var active_band := _pixel(scene, work, 5.5, 0, 0.0)
	var trimmed := _pixel(scene, work, 3.5, 1, 0.0)
	var within_trim := _pixel(scene, work, 2.25, 1, 0.0)
	_check(loud.g > silence.g + 0.1, "波形が鳴る所と無音を画面で見分けられる")
	_check(active_band.g > long_band.g + 0.1 and within_trim.g > trimmed.g + 0.1,
		"素材長と帯の終了のうち早い時刻まで波形を描く")
	var mp3_silence := _wave_columns(scene, plain, work, 0.25, 3)
	var mp3_tone := _wave_columns(scene, plain, work, 0.90, 3)
	var mp3_trimmed_tone := _wave_columns(scene, plain, work, 2.10, 4)
	_check(mp3_silence == 0 and mp3_tone >= 4 and mp3_trimmed_tone >= 4,
		"MP3の発音を元の帯の後半と途中開始した帯の冒頭に描く")
	var capture := OS.get_environment("VAHREN_CUTSCENE_WAVEFORM_CAPTURE")
	if not capture.is_empty():
		_check(scene.save_png(capture) == OK, "1920×1080の編集画面を保存する")


# 帯に重なる文字や正弦波の零点を避け、前後40msで波形の縦線を数える。
func _wave_columns(image: Image, plain: Image, work, at: float, row: int) -> int:
	var count := 0
	for i in range(-5, 6):
		var time := at + 0.008 * i
		for offset in [2.0, 3.0, -2.0, -3.0]:
			var peak := _pixel(image, work, time, row, offset)
			var base := _pixel(plain, work, time, row, offset)
			if peak.g > base.g + 0.15 and peak.b > base.b + 0.15:
				count += 1
				break
	return count


# 音の帯の指定時刻を、画面上の画素へ変換して読む。
func _pixel(image: Image, work, at: float, row: int, offset: float) -> Color:
	var local := Vector2(work._timeline.pixel(at), Editor.Timeline.HEADER + Editor.Timeline.ROW * row + 18.0 - offset)
	return image.get_pixelv(Vector2i(work._timeline.get_global_transform() * local))


# 時間の目盛りの位置に、実際のGUIの押下または解放を送る。
func _mouse(timeline: Control, x: float, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = timeline.get_global_transform() * Vector2(x, 14)
	root.push_input(event)


# 素材の時刻から、一致するピークを読む。
func _peak(wave, at: float) -> float:
	return wave.peaks[floori(at * wave.peaks.size() / wave.seconds)]


# 既存の音トラック形式で、開始・終了と素材を指定する。
func _audio(id: String, title: String, path: String, start: float, end: float) -> Dictionary:
	return {"id": id, "kind": "audio", "title": title, "start": start, "end": end,
		"source": path, "properties": {}, "keys": {}}


# Godotに保存させたWAVを別に読み、実際の8/16ビット変換と照らし合わせる。
func _wav(path: String, stereo: bool) -> bool:
	const RATE := 8000
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.stereo = stereo
	stream.format = AudioStreamWAV.FORMAT_16_BITS if stereo else AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(RATE * 4 * (4 if stereo else 1))
	for i in RATE * 4:
		var part := float(i % RATE) / RATE
		var envelope := 0.25 + 0.75 * pow(0.5 + 0.5 * cos(TAU * (part - 0.5) * 2.0), 1.5)
		if absf(part - 0.5) < 0.025:
			envelope = 1.0
		var tone := sin(TAU * float(i % 32) / 32.0)
		if stereo and i >= RATE:
			var strength := 16384 if i < RATE * 3 else 12288
			samples.encode_s16(i * 4 + 2, roundi(-envelope * absf(tone) * strength))
		elif not stereo and i >= RATE and i < RATE * 2:
			samples.encode_s8(i, roundi(envelope * tone * 96))
		elif not stereo and i >= RATE * 3:
			samples.encode_s8(i, roundi(envelope * tone * 48))
	stream.data = samples
	return stream.save_to_wav(path) == OK


# 同梱した試験用MP3のバイト列を一時ファイルにする。
func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	return true


# 不一致だけを出し、最後に成功数と失敗数をまとめる。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: ", label)
	return ok
