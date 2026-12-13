# #1852 同時に鳴る効果音の数を抑える：同じ音は2つまで、全体は 32 まで、台詞の声（優先）は少し超えてよい。
# 試験の中で作る 1 秒の音（自作）だけを使う。画面なし（音は書き出すだけ）。
# 使い方：godot --headless --path . --script res://tests/check_issue_1852_se_limit.gd
extends SceneTree

const WAV := "user://test_se_limit/tone.wav"

var passed := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	var au = root.get_node("Audio")
	if not _check(au.native != null, "音の部品が動いている"):
		_finish()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test_se_limit"))
	_write_tone(ProjectSettings.globalize_path(WAV), 1.0)
	for i in 40:
		au.sounds["t%d" % i] = {"file": ProjectSettings.globalize_path(WAV), "min_interval": 0.0}
	au.sounds["v"] = {"file": ProjectSettings.globalize_path(WAV), "min_interval": 0.0}
	au.sounds["wide"] = {"file": ProjectSettings.globalize_path(WAV), "min_interval": 0.0, "max_voices": 5}
	# 同じ音は2つまで
	var ok := 0
	for i in 6:
		if au.se("t0") >= 0:
			ok += 1
	_check(ok == 2, "同じ音は同時に2つまで（%d）" % ok)
	var wide := 0
	for i in 8:
		if au.se("wide") >= 0:
			wide += 1
	_check(wide == 5, "効果音ごとの max_voices で変えられる（%d）" % wide)
	# 全体は 32 まで
	for i in range(1, 40):
		au.se("t%d" % i)
	_check(au.se_count() == 32, "全体は 32 まで（%d）" % au.se_count())
	_check(au.se("t39") < 0, "上限なら鳴らさない")
	_check(au.se("v", {"priority": true}) >= 0, "台詞の声（優先）は上限を超えても鳴る")
	# 音が終われば、また鳴らせる
	au.render(1.2)
	_check(au.se_count() == 0 and au.se("t0") >= 0, "終わった音は数えから外れる（%d）" % au.se_count())
	_finish()


func _write_tone(path: String, seconds: float) -> void:
	var rate := 48000
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(sin(float(i) * 0.05) * 8000.0))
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
	print("check_issue_1852_se_limit: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
