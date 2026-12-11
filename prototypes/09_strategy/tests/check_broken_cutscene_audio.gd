# 演出の音の帯が参照する音声ファイルが「見つからない」「あるが読めない」ときに、
# 作品の検査が場面・帯・ファイル名・直し方を示し、配布の書き出しが理由付きで止まるかを確かめる（#1227）。
# 試験用の音声は、この試験の中で作って一時フォルダーに置く（リポジトリに音声ファイルを入れない）。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const SAMPLE_OGG := "res://data/games/waterways_title.ogg"

var _passed := 0
var _failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://broken-cutscene-audio-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	var good := _folder.path_join("鐘.wav")
	var broken := _folder.path_join("壊れた太鼓.wav")
	var gone := _folder.path_join("消えた笛.wav")
	var ogg := _folder.path_join("曲.ogg")
	var mp3 := _folder.path_join("無音.mp3")
	if not _check(_save_wav(good) and _save_bytes(broken, "THIS IS NOT A RIFF WAVE FILE".to_utf8_buffer())
			and _save_bytes(ogg, FileAccess.get_file_as_bytes(SAMPLE_OGG)) and _save_bytes(mp3, _silent_mp3()),
			"試験用の正常WAV・壊れたWAV・OGG・MP3を一時フォルダーに作る"):
		_finish()
		return

	# 1. 正常なPCM WAV・OGG・MP3と、音源が空欄の「意図した無音」の帯は指摘しない。
	var clean := _scenario({"normal": _scene("正常な場面", [
		_audio("bell", "鐘の音", good, 0.0, 0.5),
		_audio("music", "曲", ogg, 0.0, 0.2),
		_audio("quiet", "無音のMP3", mp3, 0.0, 0.3),
		{"kind": "audio", "id": "blank", "title": "意図した無音", "start": 0.0, "end": 1.0}])})
	_check(_audio_issues(Inspector.inspect(clean)).is_empty(), "正常なWAV・OGG・MP3と空欄の帯は作品の検査で指摘しない")
	var doc := Document.new()
	doc.data = clean.duplicate(true)
	var clean_out := _folder.path_join("正常な配布")
	if _check(doc.export_portable(clean_out) == OK, "正常な音だけの作品は配布用に書き出せる：" + doc.problem):
		var copied := 0
		for leaf: String in DirAccess.get_files_at(clean_out.path_join("assets")):
			if leaf.get_extension().to_lower() in ["wav", "ogg", "mp3"]:
				copied += 1
		_check(copied == 3, "正常な音声3つを配布物に同梱する（%d）" % copied)

	# 2. 見つからない音と、あるが読めない音を、別々の指摘として示す。
	var mixed := _scenario({
		"normal": _scene("正常な場面", [_audio("bell", "鐘の音", good, 0.0, 0.5)]),
		"drum": _scene("太鼓の場面", [_audio("drum", "太鼓", broken, 0.25, 1.0)]),
		"flute": _scene("笛の場面", [_audio("flute", "笛", gone, 0.0, 1.0)]),
		"nested": _scene("入れ子の場面", [{"id": "child", "kind": "composition", "title": "小さな演出",
			"start": 0.0, "end": 1.0, "shot": {"duration": 1.0, "tracks": [_audio("inner", "中の太鼓", broken, 0.0, 1.0)]}}])})
	var issues := _audio_issues(Inspector.inspect(mixed))
	_check(issues.size() == 3, "見つからない・読めない（入れ子を含む）の3件だけを指摘する（%d件）" % issues.size())
	var drum := _find(issues, "drum")
	if _check(not drum.is_empty(), "壊れたWAVの帯を指摘する"):
		_check(Inspector.severity_of(drum) == "error", "読めない音は配布を止めるので「誤り」")
		_check("読めません" in drum.message and not "見つかりません" in drum.message, "「あるが読めない」と示す")
		_check("太鼓の場面" in drum.message and "太鼓" in drum.message and "壊れた太鼓.wav" in drum.message,
			"場面・帯・ファイル名が読める：" + drum.message)
		_check("同じ場所" in drum.message and "選び直して" in drum.message, "直し方（同じ場所に置く／選び直す）を示す")
		_check(drum.get("track") == 0 and is_equal_approx(float(drum.get("time")), 0.25) and drum.get("node") == "drum",
			"一覧から帯と時刻を開ける")
	var flute := _find(issues, "flute")
	if _check(not flute.is_empty(), "消えたWAVの帯を指摘する"):
		_check(Inspector.severity_of(flute) == "error", "見つからない音も「誤り」")
		_check("見つかりません" in flute.message and not "読めません" in flute.message and "消えた笛.wav" in flute.message,
			"「見つからない」とファイル名を示す：" + flute.message)
	var nested := _find(issues, "nested")
	_check(not nested.is_empty() and Inspector.severity_of(nested) == "error" and "小さな演出" in nested.message
		and "中の太鼓" in nested.message, "入れ子の演出の中の壊れた音も「誤り」のまま示す")
	_check(_find(issues, "normal").is_empty(), "同じ作品の正常なWAVは指摘しない")

	# 3. 書き出しは、見つからない音も読めない音も理由付きで止める。
	var broken_only := _scenario({"drum": _scene("太鼓の場面", [_audio("drum", "太鼓", broken, 0.0, 1.0)])})
	var missing_only := _scenario({"flute": _scene("笛の場面", [_audio("flute", "笛", gone, 0.0, 1.0)])})
	for case: Array in [[broken_only, "読めません", "壊れた太鼓.wav", "太鼓の場面"],
			[missing_only, "見つかりません", "消えた笛.wav", "笛の場面"]]:
		var stopped := Document.new()
		stopped.data = case[0].duplicate(true)
		var out := _folder.path_join("止まる配布-" + String(case[1]))
		_check(stopped.export_portable(out) != OK and not DirAccess.dir_exists_absolute(out),
			"音が%s作品は配布物を作らない" % case[1])
		_check(String(case[1]) in stopped.problem and String(case[2]) in stopped.problem and String(case[3]) in stopped.problem,
			"書き出しの理由に場面・ファイル名・状態が出る：" + stopped.problem)

	# 4. 制作途中の作品は保存して開き直せる（開くのは止めない）。開いた後も検査で見つかる。
	var draft := Document.new()
	draft.data = broken_only.duplicate(true)
	var draft_path := _folder.path_join("下書き.json")
	if _check(draft.save(draft_path) == OK, "壊れた音を参照したままでも下書きを保存できる：" + draft.problem):
		var reopened := Document.new()
		if _check(reopened.open(draft_path) == OK, "壊れた音を参照した作品を開ける：" + reopened.problem):
			_check(_audio_issues(Inspector.inspect(reopened.data)).size() == 1, "開き直した作品でも壊れた音を指摘する")

	# 5. 同じ場所に正しいWAVを置き直すと、選び直さなくても指摘が消え、配布も通る。
	if _check(_save_wav(broken), "壊れたWAVを同じ場所の正常なWAVで置き換える"):
		_check(_audio_issues(Inspector.inspect(broken_only)).is_empty(), "置き直した後の再検査で指摘が消える")
		var repaired := Document.new()
		repaired.data = broken_only.duplicate(true)
		var repaired_out := _folder.path_join("直した配布")
		_check(repaired.export_portable(repaired_out) == OK, "置き直した後は配布を作り直せる：" + repaired.problem)
	_finish()


# 見本の作品に、音の帯を持つ場面だけのイベントを足す。
func _scenario(scenes: Dictionary) -> Dictionary:
	var data: Dictionary = Loader.load_json(WORKSHOP)
	var nodes: Array = []
	var ids: Array = scenes.keys()
	for i in ids.size():
		var node: Dictionary = scenes[ids[i]].duplicate(true)
		node.id = ids[i]
		node.next = ids[i + 1] if i + 1 < ids.size() else "done"
		nodes.append(node)
	nodes.append({"id": "done", "kind": "end", "text": "完"})
	data.events = [{"id": "audio_check", "name": "音の確認", "start": ids[0], "nodes": nodes}]
	data.intro_events = {"blue": "audio_check", "red": "audio_check"}
	return data


# 1秒の場面。
func _scene(title: String, tracks: Array) -> Dictionary:
	return {"title": title, "kind": "shot", "shot": {"duration": 1.0, "tracks": tracks}}


func _audio(id: String, title: String, source: String, start: float, end: float) -> Dictionary:
	return {"kind": "audio", "id": id, "title": title, "source": source, "start": start, "end": end}


# 音声ファイルの状態についての指摘（音源の範囲外の「注意」などは除く）だけを集める。
func _audio_issues(found: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for issue: Dictionary in found:
		if "音声ファイル" in String(issue.get("message", "")):
			result.append(issue)
	return result


func _find(found: Array[Dictionary], node: String) -> Dictionary:
	for issue: Dictionary in found:
		if issue.get("node") == node:
			return issue
	return {}


# 1秒・16ビットの正常なPCM WAVを書き出す。
func _save_wav(path: String) -> bool:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 8000
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(16000)
	for i in 8000:
		samples.encode_s16(i * 2, roundi(3000.0 * sin(TAU * i / 40.0)))
	wav.data = samples
	return wav.save_to_wav(path) == OK


# 無音のMP3（MPEG1 Layer III・128kbps・44.1kHz のフレームを並べたもの）。
func _silent_mp3() -> PackedByteArray:
	var bytes := PackedByteArray()
	for i in 20:
		var frame := PackedByteArray([0xFF, 0xFB, 0x90, 0x00])
		frame.resize(417)
		bytes.append_array(frame)
	return bytes


func _save_bytes(path: String, bytes: PackedByteArray) -> bool:
	if bytes.is_empty():
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true


func _remove(path: String) -> void:
	for dir: String in DirAccess.get_directories_at(path):
		_remove(path.path_join(dir))
	for leaf: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(leaf))
	DirAccess.remove_absolute(path)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗：", label)
	return ok


func _finish() -> void:
	_remove(_folder)
	print("壊れた演出の音　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
