# 声の大きさから口のキーを打つ計算（#1125）。
extends SceneTree

const Lip := preload("res://scripts/strategy/cutscene_lip_sync.gd")
const Waveform := preload("res://scripts/strategy/cutscene_waveform.gd")
const TICK := 1.0 / 30.0

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# parts は [[秒, 大きさ0〜1], …]。16ビットのモノラルPCM。
static func make_wav(path: String, parts: Array) -> void:
	var rate := 8000
	var data := PackedByteArray()
	for part: Array in parts:
		var count := roundi(float(part[0]) * rate)
		var start := data.size()
		data.resize(start + count * 2)
		for i in count:
			data.encode_s16(start + i * 2, int(float(part[1]) * 32000.0) * (1 if i % 2 == 0 else -1))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data.size())
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(rate)
	file.store_32(rate * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data.size())
	file.store_buffer(data)
	file.close()


func _wave(name: String, parts: Array) -> Waveform:
	var path := "user://lip-%s-%s.wav" % [name, Time.get_ticks_usec()]
	make_wav(path, parts)
	var wave := Waveform.new(path)
	while not wave.done:
		wave.advance()
	return wave


func _run() -> void:
	var basic := _wave("basic", [[0.5, 0.0], [0.5, 0.8], [0.5, 0.0]])
	var pairs := Lip.spans(basic.peaks, basic.seconds, 0.1)
	_check(pairs.size() == 2 and pairs[0][1] and not pairs[1][1] and absf(pairs[0][0] - 0.5) <= TICK
		and absf(pairs[1][0] - 1.0) <= TICK, "0.5秒で開き1.0秒で閉じる %s" % str(pairs))
	var silent := _wave("silent", [[1.0, 0.0]])
	_check(Lip.spans(silent.peaks, silent.seconds, 0.1).is_empty(), "全部無音は開かない")
	var tail := _wave("tail", [[0.5, 0.0], [0.5, 0.8]])
	pairs = Lip.spans(tail.peaks, tail.seconds, 0.1)
	_check(pairs.size() == 2 and not pairs[-1][1] and absf(pairs[-1][0] - 1.0) <= TICK, "音のまま終わっても閉じる")
	var parts: Array = []
	for i in 40:
		parts.append([0.01 + (i % 3) * 0.012, 0.2 if i % 2 == 0 else 0.01])
	parts.append_array([[0.3, 0.0], [0.02, 0.9], [0.3, 0.0]])
	var shaky := _wave("shaky", parts)
	pairs = Lip.spans(shaky.peaks, shaky.seconds, 0.1)
	var short := false
	for i in range(1, pairs.size()):
		short = short or pairs[i][0] - pairs[i - 1][0] < 0.06
	_check(not pairs.is_empty() and not short, "0.06秒より短い開閉が無い %s" % str(pairs))

	var portrait := {"id": "p", "kind": "portrait", "start": 1.0, "end": 6.0,
		"keys": {"mouth": [[0.0, "b", "step"], [1.7, "b", "step"], [4.5, "b", "step"]]}}
	var voice := {"origin": 2.0, "end": 5.0, "base": 0.0, "rate": 1.0, "text": false}
	var none: Array[float] = []
	var made := Lip.plan(portrait, voice, basic.peaks, basic.seconds, 0.1, "a", "", none)
	# 帯の開始 1.0 なので、場面の 2.5秒は帯の 1.5秒。前の口「b」があるので最初に閉じる。
	_check(made.keys == [[1.0, "", "step"], [1.5, "a", "step"], [2.0, "", "step"]], "帯の時刻で打つ %s" % str(made.keys))
	_check(made.removed == 1 and made.mouth[0][0] == 0.0 and made.mouth[-1][0] == 4.5, "声の範囲の外は残る")
	portrait.keys = {}
	made = Lip.plan(portrait, voice, basic.peaks, basic.seconds, 0.1, "a", "", none)
	_check(made.keys == [[1.5, "a", "step"], [2.0, "", "step"]], "開きと閉じの2つ")
	voice.base = 0.25
	made = Lip.plan(portrait, voice, basic.peaks, basic.seconds, 0.1, "a", "", none)
	_check(_at(made, 1.25, 1.75), "途中から使う音 %s" % str(made.keys))
	voice.base = 0.0
	voice.rate = 2.0
	made = Lip.plan(portrait, voice, basic.peaks, basic.seconds, 0.1, "a", "", none)
	_check(_at(made, 1.25, 1.5), "2倍速の音 %s" % str(made.keys))
	voice.rate = 1.0
	var stops: Array[float] = [2.75]
	made = Lip.plan(portrait, voice, basic.peaks, basic.seconds, 0.1, "a", "", stops)
	_check(_at(made, 1.5, 1.75 - TICK) and "クリック待ちより後の声には口が合いません" in made.notes,
		"待ちの直前で閉じる %s" % str(made.keys))
	made = Lip.plan(portrait, voice, silent.peaks, silent.seconds, 0.1, "a", "", none)
	_check(not made.problem.is_empty() and made.keys.is_empty(), "無音は理由を出す")
	var long := Lip.plan(portrait, voice, basic.peaks, 40.0, 0.1, "a", "", none)
	_check("長い声なので、口の動きが粗くなります" in long.notes, "長い声の注意")
	print("口のキーの計算　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _at(made: Dictionary, from: float, to: float) -> bool:
	return made.keys.size() == 2 and absf(made.keys[0][0] - from) <= TICK + 0.001 and absf(made.keys[1][0] - to) <= TICK + 0.001


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
