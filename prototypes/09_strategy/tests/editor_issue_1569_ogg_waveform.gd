# WAV・MP3と同じ画面の準備、画素判定、後始末を利用する。
extends "res://tests/editor_cutscene_waveform.gd"

# ffmpeg aevalsrcで自作。2秒、8kHz、右だけ0.5～1.5秒に440Hzを鳴らす。
const TONE_OGG := (
	"T2dnUwACAAAAAAAAAABLvHweAAAAACApFdoBHgF2b3JiaXMAAAAAAkAfAAAAAAAAQGoAAAAAAACZAU9nZ1MAAAAAAAAAAAAAS7x8" +
	"HgEAAAC5j9rODD7/////////////XQN2b3JiaXMMAAAATGF2ZjYzLjUuMTAxAQAAAB4AAABlbmNvZGVyPUxhdmM2My43LjEwMCBs" +
	"aWJ2b3JiaXMBBXZvcmJpcxFCQ1YBAAABAAxSFCElGVNKYwiVUlIpBR1jUFtHHWPUOUYhZBBTiEkZpXtPKpVYSsgRUlgpRR1TTFNJ" +
	"lVKWKUUdYxRTSCFT1jFloXMUS4ZJCSVsTa50FkvomWOWMUYdY85aSp1j1jFFHWNSUkmhcxg6ZiVkFDpGxehifDA6laJCKL7H3lLp" +
	"LYWKW4q91xpT6y2EGEtpwQhhc+211dxKasUYY4wxxsXiUyiC0JBVAAABAABABAFCQ1YBAAoAAMJQDEVRgNCQVQBABgCAABRFcRTH" +
	"cRxHkiTLAkJDVgEAQAAAAgAAKI7hKJIjSZJkWZZlWZameZaouaov+64u667t6roOhIasBADIAAAYJR51DkJpjEgQKeakGGOEEEII" +
	"DYFFFXPQWgiuc1BKzBBYziDlpEJgOWQQg4yBBxVCyjkHInVKKQYluFZCxhwQGrJCAAjNADBIEiBpGiBpGgAAAAAAAABIngZongho" +
	"nggAAAAAAAAAkuYBmugBmugBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAACB5HuCJIuCJIgAAAAAAAABoogh4ngmIpgkAAAAAAAAAmigCnikComkCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACB5HuCJIuCJIgAAAAAAAABoogiIpgl4ogkAAAAAAAAA" +
	"migComkCnukBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAIcAAACLAQCg1ZEQDECQA4HEeSAADAcRzLAgAAx3EsCwAALMvSNAAAsCxL0wAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAADDgAAASYUAYKDVkJ" +
	"AEQBABgMRdMAlgWwLICmATQN4HkA0QOYJgAQAABQ4AAAEGCDpsTiAIWGrAQAogAADIriSJblefA8TRNFeJ6miSJE0/NEEabpeaII" +
	"1fQ804Sqep5pwnVF0TSBKJqmAACAAgcAgAAbNCUWByg0ZCUAEBIAYFAUSfI8zxNF01RVVYXneZ4oiqJpqqrrwvM8TxRF0TRV1XUh" +
	"ip5nmqapqq7ruhBFzzNN01RV13VdmKYomqZpqqrryjJMUxRN0zRV1XVlGaoqiqZpmqrqurIMRNE0TVNVXVeWgSiapqq6ruvKMhBF" +
	"01RVV3VdWQamqaqq6rqyK8sA1VRV15VlWQaoquu6rizLNkBVXdd1ZdmWAa7rurIsy7YNwHVlWZZtWwAAwIEDAECAEXSSUWURNppw" +
	"4QEoNGRFABAFAAAYo5RiShnGJIQSQsSYhFBCqKSUUlIpFYQSSiqlglBCSKFkUlJKqZQKQiklhVBBKKWUEAoAADtwAAA7sBAKDVkJ" +
	"AOQBABCEIMQYY4xJCRljzDnnIISMMeacc1JKxhhzzjkpJWOMOeeclNI555xzTkrpnHPOOSeldM4555yTUkrpnHPOSSmldM4556SU" +
	"UjrnnHMCAIAKHAAAAmwU2ZxgJKjQkJUAQCoAgMFxLMvzPE8UTVOTJE3zPM8TTVXVJEnTPE8UTVNVeZ7niaIoiqaq8jzPE0VRNE1V" +
	"5bqiKIqmaKqqSnZFTxRNU1VdFaIoiqapqq4L0xRF01RV14Usm6aquqrswrZNUzVV1XWB66qq68oycF3VdFXZFQAAnuAAAFRgw+oI" +
	"J0VjgYWGrAQAMgAACEIQUkohpJRCSCmFkFIKIQEAAAMOAAABJpSBQkNWAgCpAAAAIVJKKaWUUiKlpJRSSimlVMxJKaWUUkoppZRS" +
	"SimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRS" +
	"QgihAEDsCgeAnQgbVkc4KRoLLDRkJQAQDgAAGIMQYxBSai3GCiGlIJTSWou5VggxBqGU1lqsMWjMOSkptRhjjEFjzklJKcYYaw0q" +
	"hZBSay3GmmNwLYSUWosxxtqDEKq1FmOsueYchHAtpRhrzTXnIITOMdaaa849ByF0jjHWmnPOPQghfM215lpzzkEIIWztNeeccw5C" +
	"CCF8z0HnGnTwQQjhc80555wLADB5cACASrBxhpWks8LR4EJDVgIAuQEAhDFKMeacc9BBCCGEEFJqGWPMOQghlFJKKaWklDLGmHPQ" +
	"QQghhFJKSal1zjnnIIRQSimllJJSyphzzkEIoZRSSiklpdQ55yCEEEIppZRSSkqpc85BCCGEUkoppZTUUggdhBBCKaWUUkopKaWU" +
	"OgchhFJKKaWUUlJLLYUQQiillFJKKaWklFIKIYRSSimllFJKaamlFEIopZRSSimllNJSSimlUkoppZRSSikppZZSS6WUUkoppZSS" +
	"SkoppZRKKaWUUkoppZSUWmoplVJKKaWUUkopKbXUUkqplFJKKaWUUlJqKbWUWimplFJKKaWklFJKKaVSSimllFJKaS21lFprKZVS" +
	"SimllNRaai21lFIqpZRSSimlAACgAwcAgAAjKi3ETjOuPAJHFDJMQAEAACAAIMAEEBggKBiFIEAYAQEAAAAAAAGADwCApAAIiIhm" +
	"zuAAIUFhgaHB4QEiAgAAEEAAAAAAAAAAAAABT2dnUwAAAB8AAAAAAABLvHweAgAAAB/zw4ogAQEBAQEBAQEBAQEBAQEBdFYYFxYY" +
	"FxYYFxYYFhUYFhgAAAAAAAAAAAAAAAAAAABMOcWN2bBVZqG+Xtne7/d7er1eJ05E77z44h0vfP/3n+idz4dKHjx4kGgfeuihVh48" +
	"ePAg0Yc+Pz9XMx8fHxNda63az1vR33/9vEV/tfpZSO/O7p39z+6d/e/c+/5v977/273vP1FEb71+FtHff/28Sf//Cmw/3UgtRW/Q" +
	"+i+922FmZhY6+/0ju30/fRt7vV/v6P16v+Zw/Agn8SN3OPspHI6fwuH4KRz2yeH7aR2+n9bh+2kdfn06Hn59Oh5+fToe/mg/KbXf" +
	"SvwCbD0z504oAgAAAAAAAG4HAABlc2o/2kIAbD0z504oAgAAAAAAAG4BAFA2p/aLWyhsPTPnbjAAaH7trzoAAAAAAOCW3zQGbD0z" +
	"525QBAAAAAAAAIwnAICgKXx0f2oqbD0z525QBAAAAAAAAHgCAAiqHLOHpAJsPTPnbjAA6H71zxoAAAAAAOBH874BbD0z525QBAAA" +
	"AAAAADxNAADCjOxxzgAFbD0z504oAgAAAAAAAJ4AAEXYgoFzNwdsPTPnbjAA6P7Zuw0AAAAAAKSGLG0FbD0z525QBAAAAAAAAMxb" +
	"AABIKqM/SkkBbD0z525QBAAAAAAAALgFACgCKXuSAmw9M+duMABo3v21AAAAAAAAfUjPBmw9M+duUAQAAAAAAADcDgAAKgP4qGOg" +
	"AGw9M+duUAQAAAAAAADcAgCgzGWCzAhsPTPnblAEAAAAAAAA3E4AAKoDeGD0QAVPZ2dTAASAPgAAAAAAAEu8fB4DAAAAbqHTtCAW" +
	"FhgWFxgVFxcWGBcWGBttAQEBAQEBAQEBAQEBAQEBAWw9M+duMABo3v1nHQAAAAAA8CflHQBsPTPnblAEAAAAAAAAeAIACAq1e5AK" +
	"bD0z525QBAAAAAAAAMwnAABoKit8mJIKbD0z524wAOj+2WcNAAAAAADkhuy0Bmw9M+dOKAIAAAAAAACeAABF2IKBW2wObD0z525Q" +
	"BAAAAAAAADwNAADCjOzxwAABbD0z524wAOh+9WsbAAAAAACgB/8LbD0z525QBAAAAAAAALgFACii3HCupABsPTPnblAEAAAAAAAA" +
	"jFsAgCLC/+dqCmw9M+duMABofu0vdQAAAAAAQC2fJwBsPTPnTigCAAAAAAAAbgcAAGVzaj/aQgBsPTPnTigCAAAAAAAAbgEAUDan" +
	"9otbKGw9M+duMABofu2vOgAAAAAA4JbfNAZsPTPnblAEAAAAAAAAjCcAgKApfHR/aipsPTNnNygQAAAAAAAA4AkATHmrCIqgyhYf" +
	"SipkP2MFPlyOrMxtZma126Hb0Upn+e98eVTlTv3w0IM8lDzkwUN90NdbW5bVNG0ve3nX26x+tGNNVrL8rjXlG/a0tu/3T+u83z+t" +
	"837/tM7b/sH9b38d3P/218H9b38d3P/2N8k3tLrWlK/b6noAAAAAAAAAAAAAAAAAAAAAAA=="
)


# 同じ台詞を最初からと途中から使い、字幕を置く目安を照合する。
func _exercise(work, folder: String) -> void:
	var path := folder.path_join("voice.ogg")
	var bytes := Marshalls.base64_to_raw(TONE_OGG)
	if not _check(_write(path, bytes), "検証用の右だけ鳴るOGGを用意する"):
		return
	var tracks := [_audio("full", "全体", path, 0.0, 2.0), _audio("part", "途中", path, 2.0, 3.0)]
	tracks[1].source_in = 0.75
	var saved := tracks.duplicate(true)
	work.edit_shot({"duration": 3.5, "tracks": tracks})
	var wave: Waveform = work._timeline._audio_waveform(tracks[0])
	if not _check(wave != null and not wave.done, "編集開始時に解析を待たない"):
		return
	work.seek(1.0)
	var deadline := Time.get_ticks_msec() + 5000
	while not wave.done and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(wave.done and wave.message.is_empty() and not wave.peaks.is_empty()
			and is_equal_approx(wave.seconds, 2.0) and wave.analyzed == wave.seconds, "OGGの最後まで波形を求める"):
		return
	_check(_peak(wave, 0.25) < 0.01 and _peak(wave, 1.0) > 0.5 and _peak(wave, 1.75) < 0.01,
		"前後の無音と右チャンネルの音を区別する")
	_check(work._timeline._audio_waveform(tracks[1]) == wave, "途中から使う帯も同じ解析を参照する")
	work.seek(3.3)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	# 同じ描画・時刻の波形OFF画像を引き、文字を波形の縦線と数えない。
	var timeline = work._timeline
	var was_visible: bool = timeline.show_waveform
	timeline.show_waveform = false
	timeline.queue_redraw()
	await RenderingServer.frame_post_draw
	var plain := root.get_texture().get_image()
	timeline.show_waveform = was_visible
	timeline.queue_redraw()
	_check(_wave_columns(image, plain, work, 0.25, 0) == 0 and _wave_columns(image, plain, work, 1.0, 0) >= 4
		and _wave_columns(image, plain, work, 1.75, 0) == 0, "音のある区間だけ元の帯に波形を描く")
	_check(_wave_columns(image, plain, work, 2.25, 1) >= 4 and _wave_columns(image, plain, work, 2.90, 1) == 0,
		"途中開始した帯の発音と無音も素材時刻に合う")
	work.seek(2.25)
	work._toggle()
	work.set_process(false)
	_check(work._canvas._playing.has("part") and work._canvas._playing.part.stream is AudioStreamOggVorbis
		and absf(work._canvas._playing.part.get_playback_position() - 1.0) < 0.12,
		"下見は元のOGGの発音位置から始まる")
	work.seek(3.25)
	_check(not work._canvas._playing.has("part"), "帯の外で再生を終える")
	work.pause()
	_check(work.shot.tracks == saved and FileAccess.get_file_as_bytes(path) == bytes
		and DirAccess.get_files_at(folder).size() == 1, "元の素材と保存値を保ち、変換ファイルを増やさない")
