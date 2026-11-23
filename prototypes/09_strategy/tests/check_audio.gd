# 音の仕組みを画面なしで確かめる（音を書き出して、音量を測る）
#   使い方：godot --headless --path . --script res://tests/check_audio.gd -- root=<迫真戦記の a_default のフォルダ>
extends SceneTree


func rms(buf: PackedFloat32Array) -> float:
	var s := 0.0
	for i in buf.size():
		s += buf[i] * buf[i]
	return sqrt(s / maxf(1, buf.size()))


func _initialize() -> void:
	await process_frame
	var au = root.get_node("Audio")
	if au.native == null:
		print("音の部品が動いていません")
		quit()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("root="):
			au.roots["迫真戦記"] = a.substr(5)
	print("オフライン：", au.offline, "　曲 ", au.tracks.size(), "　効果音 ", au.sounds.size())
	au.play_music("field", {"fade_in": 0.5})
	print("最初の 0.5 秒 ", "%.3f" % rms(au.render(0.5)), "　その後 ", "%.3f" % rms(au.render(1.5)))
	var pos: Dictionary = au.music_position()
	print("位置：%.3f 秒　%d 小節 %d 拍" % [pos["sec"], pos["bar"], pos["beat"]])
	# 次の小節で切り替え
	var at: int = au.next_sync("bar")
	var old_v: int = au.music["voice"]
	var tr: Dictionary = au.music["track"]
	var p_at: float = au._deck_pos(au.music, at)
	var bars: float = (p_at - float(tr["offset"])) / au._bar_len(tr)
	print("切り替えの時刻での曲の位置 %.4f 秒 = %.4f 小節（整数ならぴったり）" % [p_at, bars])
	au.play_music("battle", {"sync": "bar", "fade": 1.0})
	var new_v: int = au.music["voice"]
	var wait := float(at - au.native.time()) / 48000.0
	au.render(wait - 0.01)
	print("切り替えの 0.01 秒前：古い曲 %.3f　新しい曲 %.3f" % [au.native.voice_level(old_v), au.native.voice_level(new_v)])
	au.render(0.5)
	print("0.49 秒後　　　　　：古い曲 %.3f　新しい曲 %.3f" % [au.native.voice_level(old_v), au.native.voice_level(new_v)])
	au.render(1.0)
	print("1.5 秒後　　　　　 ：古い曲は鳴っている？ %s" % au.native.voice_playing(old_v))
	# サビだけ繰り返す
	print("サビへ（jump）：", au.loop_section("サビ", {"sync": "bar"}))
	au.render(1.0)
	var sec: Array = au._section(au.music["track"], "サビ")
	print("  サビ %.2f〜%.2f 秒　いま %.2f 秒" % [sec[0], sec[1], au.music_position()["sec"]])
	au.render(float(sec[1]) - float(sec[0]))
	var p2: float = au.music_position()["sec"]
	var p3: float = au.native.voice_position(au.music["voice"])
	print("  サビ1周の後：計算 %.3f 秒　C++ の再生位置 %.3f 秒（どちらもサビの中なら繰り返している）" % [p2, p3])
	au.release_loop()
	# 歌：BGM を消す
	au.set_bus_volume("VOICE", 0.0, 0.0)
	au.release_loop()
	var before := rms(au.render(0.3))
	au.play_song("song_harp", {"music": "mute", "fade": 0.6, "duration": 2.0})
	var during := rms(au.render(1.0))
	au.render(2.5)
	var back := rms(au.render(1.0))
	print("歌：前 %.3f　歌のあいだの BGM %.4f　歌の後 %.3f　歌っている？ %s" % [before, during, back, au.is_singing()])
	# 効果音とプリセット
	print("効果音：", au.se("ui_decide"), "　ミニ化：", au.se("attack", {"preset": "mini"}), "　バス ", au.buses.keys())
	au.render(0.5)
	au.set_music_speed(1.5)
	au.render(1.0)
	print("速さ 1.5：1 秒で進んだ位置の差 ≒ 1.5 秒のはず → 位置 %.3f" % au.music_position()["sec"])
	au.stop_music({"fade": 0.5})
	au.render(0.8)
	print("止めた後の BGM %.4f" % rms(au.render(0.3)))
	print("見つからなかったファイル：", au.missing)
	quit()
