# #1872 効果音の優先度（作者の決定：案 C）。
#   自動：音の大きさ（RMS）× 音量 × 長さ。sounds の "se_priority" で上書きできる。
#   全体の上限に達したら、来た音の優先度が鳴っている一番低い音より高いときだけ、その音を消して入れ替える。
# 試験の中で作る音（自作）だけを使う。画面なし（音は書き出すだけ）。
# 使い方：godot --headless --path . --script res://tests/check_issue_1872_se_priority.gd
extends SceneTree

const DIR := "user://test_se_priority"

var passed := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	var au = root.get_node("Audio")
	if not _check(au.native != null and au.native.has_method(&"data_stats"), "音の部品が動いていて、長さと大きさを測れる"):
		_finish()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var quiet := ProjectSettings.globalize_path(DIR + "/quiet.wav")
	var loud := ProjectSettings.globalize_path(DIR + "/loud.wav")
	var long := ProjectSettings.globalize_path(DIR + "/long.wav")
	_write_tone(quiet, 1.0, 2000.0)
	_write_tone(loud, 1.0, 16000.0)
	_write_tone(long, 3.0, 2000.0)
	# 長さと大きさを測る
	var key: String = au._load(loud)
	var st: Dictionary = au.native.data_stats(key)
	_check(absf(float(st.get("length", 0.0)) - 1.0) < 0.01, "長さを測れる（%s）" % st.get("length"))
	# 振幅 16000 の正弦波：RMS は 16000/32768/√2 ≒ 0.345、一番大きい所は ≒ 0.488
	_check(absf(float(st.get("rms", 0.0)) - 0.345) < 0.01 and absf(float(st.get("peak", 0.0)) - 0.488) < 0.01,
		"大きさを測れる（rms %s peak %s）" % [st.get("rms"), st.get("peak")])
	for i in 120:
		au.sounds["q%d" % i] = {"file": quiet, "min_interval": 0.0}
	au.sounds["loud"] = {"file": loud, "min_interval": 0.0}
	au.sounds["long"] = {"file": long, "min_interval": 0.0}
	au.sounds["soft"] = {"file": loud, "min_interval": 0.0, "volume": 0.1}
	au.sounds["forced"] = {"file": quiet, "min_interval": 0.0, "se_priority": 99.0}
	au.sounds["low"] = {"file": loud, "min_interval": 0.0, "se_priority": 0.0}
	var pq: float = au.se_priority("q0")
	_check(au.se_priority("loud") > pq * 7.0, "大きい音ほど優先度が高い（%.4f > %.4f）" % [au.se_priority("loud"), pq])
	_check(absf(au.se_priority("long") - pq * 3.0) < pq * 0.05, "長い音ほど優先度が高い（%.4f）" % au.se_priority("long"))
	_check(au.se_priority("soft") < au.se_priority("loud") * 0.11, "音量が小さいと優先度も下がる")
	_check(au.se_priority("forced") == 99.0 and au.se_priority("low") == 0.0, "se_priority で上書きできる")
	# 小さい音で全体の上限 100 を埋める
	for i in 20:
		for j in 5:
			au.se("q%d" % i)
	_check(au.se_count() == 100, "小さい音で 100 埋まる（%d）" % au.se_count())
	_check(au.se("q50") < 0, "同じ優先度の音は入れ替えない（今までどおり鳴らさない）")
	_check(au.se("low") < 0, "優先度の低い音は入れ替えない")
	var v: int = au.se("loud")
	_check(v >= 0 and au.se_count() == 100, "優先度の高い音は、一番低い音を消して鳴る（%d）" % au.se_count())
	_check(au._se_same.get("loud", 0) == 1 and au._se_counted == 100, "数えが合う")
	var f: int = au.se("forced")
	_check(f >= 0 and au.se_count() == 100, "上書きした優先度でも入れ替わる")
	# 同じ音の上限は優先度に関係なく守る
	var loud_n := 1
	for i in 8:
		if au.se("loud") >= 0:
			loud_n += 1
	_check(loud_n == 5, "同じ音は優先度が高くても5つまで（%d）" % loud_n)
	# 台詞の声（優先）は数に入れず、入れ替えの相手にもならない
	var voices := 0
	for i in 3:
		if au.se("low", {"priority": true}) >= 0:
			voices += 1
	_check(voices == 3 and au._se_counted == 100, "台詞の声は上限の外で鳴る")
	var before: int = au._se_voices.filter(func(e: Array) -> bool: return bool(e[2])).size()
	au.se("forced")
	au.se("long")
	var after: int = au._se_voices.filter(func(e: Array) -> bool: return bool(e[2])).size()
	_check(before == 3 and after == 3, "台詞の声は入れ替えで消されない")
	# 1コマのうちは C++ に聞き直さない（軽くする）。書き出して時間が進めば数え直す
	au.render(3.5)
	_check(au.se_count() == 0 and au.se("q0") >= 0, "終わった音は数えから外れる（%d）" % au.se_count())
	_finish()


func _write_tone(path: String, seconds: float, amp := 8000.0) -> void:
	var rate := 48000
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(sin(float(i) * 0.05) * amp))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data.size())
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(1)
	f.store_32(rate)
	f.store_32(rate * 2)
	f.store_16(2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data.size())
	f.store_buffer(data)
	f.close()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _finish() -> void:
	print("check_issue_1872_se_priority: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
