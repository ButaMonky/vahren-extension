# 長さ超過だけをRIFFヘッダーで早く拒否し、分からないときは今までの検査へ進む。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Reader := preload("res://scripts/strategy/cutscene_visible_wav_waveform.gd")
const LIMIT_MESSAGE := "一度に取り込める音声は合計10分までです。"
const PRECHECK := &"clearly_exceeds_drop_limit"
const SNAPSHOT := &"_drop_length_snapshot"
const RATE := 8000
const FORMAT_EXTRA := [22,0,16,0,4,0,0,0,1,0,0,0,0,0,16,0,128,0,0,170,0,56,155,113]

var good := 0
var bad := 0
var folder := ""
var owned := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		good += 1
		print("確認 ", label)
	else:
		bad += 1
		print("不一致 ", label)

func _chunk(tag: String, body: PackedByteArray) -> PackedByteArray:
	var b := tag.to_ascii_buffer()
	b.resize(8)
	b.encode_u32(4, body.size())
	b.append_array(body)
	if body.size() % 2 != 0:
		b.append(0)
	return b

func _wav(name: String, frames: int, rate := RATE, options := {}) -> String:
	var channels: int = int(options.get("channels", 1))
	var bits: int = int(options.get("bits", 16))
	@warning_ignore("integer_division")
	var stride := channels * (bits / 8)
	var claimed_frames: int = int(options.get("declared", frames))
	var format := PackedByteArray()
	format.resize(16)
	format.encode_u16(0, int(options.get("format", 1)))
	format.encode_u16(2, channels)
	format.encode_u32(4, rate)
	format.encode_u32(8, rate * stride)
	format.encode_u16(12, stride)
	format.encode_u16(14, bits)
	if int(options.get("format", 1)) == 65534:
		format.append_array(PackedByteArray(FORMAT_EXTRA))
	var leading := "WAVE".to_ascii_buffer()
	if options.get("junk", false):
		leading.append_array(_chunk("JUNK", PackedByteArray([65, 66, 67])))
		leading.append_array(_chunk("JUNK", PackedByteArray([65, 66, 67, 68])))
	if options.get("list", false):
		var list := "INFO".to_ascii_buffer()
		list.append_array(_chunk("INAM", PackedByteArray([65, 66, 0])))
		leading.append_array(_chunk("LIST", list))
	leading.append_array(_chunk("fmt ", format))
	var data_header := "data".to_ascii_buffer()
	data_header.resize(8)
	data_header.encode_u32(4, claimed_frames * stride)
	leading.append_array(data_header)
	var tail := PackedByteArray()
	if options.get("junk", false) or options.get("cut_tail", false):
		tail = _chunk("JUNK", PackedByteArray([91]))
	var riff := "RF64".to_ascii_buffer() if options.get("rf64", false) else "RIFF".to_ascii_buffer()
	riff.resize(8)
	riff.encode_u32(4, leading.size() + claimed_frames * stride + tail.size())
	var p := folder.path_join(name)
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return ""
	owned.append(p)
	f.store_buffer(riff)
	f.store_buffer(leading)
	var physical_end := f.get_position() + frames * stride
	var resized := f.resize(physical_end + tail.size())
	if resized == OK and not tail.is_empty():
		f.seek(physical_end)
		f.store_buffer(tail)
		if options.get("cut_tail", false):
			f.flush()
			resized = f.resize(physical_end + tail.size() - 1)
	f.close()
	return p if resized == OK else ""

func _precheck(reader: RefCounted, path: String, confirmed := 0.0, cancelled := Callable()) -> bool:
	return reader.has_method(PRECHECK) and bool(reader.call(PRECHECK, path, confirmed, Canvas.NATIVE_AUDIO_MAX_SECONDS, cancelled))

func _result(paths: Array[String]) -> Dictionary:
	return Board.MediaDropJob.new().read(PackedStringArray(paths), 32, true)

func _durations(result: Dictionary) -> Array[float]:
	var values: Array[float] = []
	for entry: Dictionary in result.entries:
		values.append(float(entry.audio_duration))
	return values

func _swap(reader: RefCounted) -> void:
	var old := ""
	var next := ""
	for i in range(3):
		old = _wav("old%d.wav" % i, 610 * RATE)
		next = _wav("new%d.wav" % i, 610 * RATE, RATE * 2)
		if FileAccess.get_modified_time(old) == FileAccess.get_modified_time(next):
			break
	_check(FileAccess.get_size(old) == FileAccess.get_size(next) and
		FileAccess.get_modified_time(old) == FileAccess.get_modified_time(next), "同名差し替え用の入力は同サイズ・同更新秒")
	_check(_precheck(reader, old), "差し替えの前は610秒で超過")
	var state := {"calls": 0, "rename": ERR_CANT_CREATE}
	var changed := _precheck(reader, old, 0.0, func() -> bool:
		state.calls += 1
		if state.calls == 2:
			state.rename = DirAccess.rename_absolute(next, old)
		return false)
	_check(state.rename == OK, "1回目確認の後、同じパスを違うヘッダーへ差し替え")
	_check(not changed, "更新時刻と量が同じでも旧610秒結果で拒否しない")
	if state.rename == OK:
		var replacement := _result([old])
		_check(replacement.problem.is_empty() and _durations(replacement) == [305.0], "旧処理で新しい305秒の元音源を受理")
	else:
		_check(false, "差し替え後の実デコーダ確認には成功した差し替えが必要")

func _run() -> void:
	folder = OS.get_user_data_dir().path_join("pcm16-limit-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_check(false, "独立の合成素材場所を確保")
		_finish()
		return
	var r := Reader.new()
	var exact := _wav("600.wav", 600 * RATE)
	var one_more := _wav("600-and-one-frame.wav", 600 * RATE + 1)
	var plain := _wav("610.wav", 610 * RATE)
	var variable := _wav("610-variable-riff.wav", 610 * RATE, RATE, {"junk": true})
	var truncated := _wav("610-promised-590-real.wav", 590 * RATE, RATE, {"declared": 610 * RATE})
	var tail := _wav("tail-cut.wav", 610 * RATE, RATE, {"cut_tail": true})
	var info := _wav("list.wav", 610 * RATE, RATE, {"list": true})
	var rf64 := _wav("rf64.wav", 610 * RATE, RATE, {"rf64": true})
	var extensible := _wav("extensible.wav", 610 * RATE, RATE, {"format": 65534})
	var bits24 := _wav("24bit.wav", 610 * RATE, RATE, {"bits": 24})
	var first := _wav("first310.wav", 310 * RATE)
	var next := _wav("next300.wav", 300 * RATE)
	var exact_next := _wav("next290.wav", 290 * RATE)
	var bad_file := folder.path_join("missing-earlier.wav")
	_check(not plain.is_empty() and not variable.is_empty() and not truncated.is_empty() and not exact.is_empty(), "独立の合成WAVを作成")
	_check(r.has_method(PRECHECK), "Readerに拒否専用入口が存在する")
	_check(_precheck(r, plain), "通常610秒を全読み込み前に超過判定")
	_check(_precheck(r, variable), "奇数・偶数JUNKつきPCM16も超過判定")
	_check(not _precheck(r, exact), "ちょうど600秒は早期拒否しない")
	_check(_precheck(r, one_more), "600秒に1フレーム足すと超過")
	var tail_file := FileAccess.open(tail, FileAccess.READ)
	var tail_header := tail_file.get_buffer(12) if tail_file != null else PackedByteArray()
	if tail_file != null:
		tail_file.close()
	_check(tail_header.size() == 12 and FileAccess.get_size(tail) + 1 == 8 + tail_header.decode_u32(4), "末尾切断素材は実ファイルが宣言より1バイト短い")
	_check(not _precheck(r, truncated) and not _precheck(r, tail), "途中または末尾切断は古い処理へ")
	_check(not _precheck(r, info) and not _precheck(r, rf64) and not _precheck(r, extensible) and not _precheck(r, bits24), "解釈が必要なLIST・RF64・拡張PCM・24ビットは古い処理へ")
	_check(not _precheck(r, "res://610.wav") and not _precheck(r, folder.path_join("missing.wav")), "プロジェクト内や存在しないファイルは早期拒否しない")
	_check(not _precheck(r, plain, 0.0, func() -> bool: return true), "開始前に取消なら早期拒否しない")
	var after_first := {"n": 0}
	_check(not _precheck(r, plain, 0.0, func() -> bool:
		after_first.n += 1
		return after_first.n >= 2), "2回目の確認前に取消なら結果を返さない")
	_check(_precheck(r, next, 310.0) and not _precheck(r, exact_next, 310.0), "合算610は拒否し、310+290は通す")
	var guard: Dictionary = r.call(SNAPSHOT, variable) if r.has_method(SNAPSHOT) else {}
	_check(int(guard.get("header_read", 0)) > 0 and int(guard.get("header_read", 9999)) <= 80 and int(guard.get("pcm_read", -1)) == 0, "実際に読むのは構造情報だけ")
	var normal := _result([exact])
	_check(normal.problem.is_empty() and _durations(normal) == [600.0], "実Jobは600秒を従来のデコーダで受理")
	var long := _result([plain])
	_check(long.problem == LIMIT_MESSAGE and long.entries.is_empty(), "実Jobは既存文言で610秒の単体を拒否")
	var over := _result([first, next])
	var within := _result([first, exact_next])
	_check(over.problem == LIMIT_MESSAGE and _durations(over) == [310.0], "順序を維持して実Jobで合算だけを拒否")
	_check(within.problem.is_empty() and _durations(within) == [310.0, 290.0], "実Jobの合算600秒は従来どおり受理")
	var wrong_first := _result([bad_file, plain])
	_check(not wrong_first.problem.is_empty() and wrong_first.problem != LIMIT_MESSAGE and wrong_first.entries.is_empty(), "先にある不正音声のエラーを優先")
	_swap(r)
	_finish()

func _finish() -> void:
	for p in owned:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if not folder.is_empty():
		DirAccess.remove_absolute(folder)
	print("成功 ", good, " 件、失敗 ", bad, " 件")
	call_deferred("quit", 0 if bad == 0 else 1)
