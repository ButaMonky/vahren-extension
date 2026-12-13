extends RefCounted
## 戦闘中の台詞の声を、1人ずつ順番に鳴らす列（#1862）。
##
## 原作の決まり（研究リポ REF_SIMPLE_BATTLE_ENGINE.md §23.5、静的）：
## - 台詞の声は列に入れ、先頭の声が鳴り終わってから次を鳴らす（同時には鳴らない）。
## - 同じユニットの声が鳴っている間は、そのユニットの新しい声は足さない。
## - 同じユニットの声が列で待っていれば、新しく足さず、待っている声を新しい声に入れ替える。
## Ex の決まり（仮）：待てるのは MAX_WAITING 人まで。あふれた声は鳴らさない（古い台詞の声が遅れて鳴り続けないように）。

const MAX_WAITING := 3

var play: Callable      # func(voice: String) -> int　鳴らした声の番号（鳴らせなければ -1）
var playing: Callable   # func(number: int) -> bool　まだ鳴っているか

var _now_unit := -1
var _now_number := -1
var _waiting: Array[Array] = []   # [ユニットの番号, 声の名前]


func _init(p_play: Callable, p_playing: Callable) -> void:
	play = p_play
	playing = p_playing


## 声を列に入れる。鳴らす・待たせる・入れ替える・捨てるのどれかになる。
func add(unit: int, voice: String) -> void:
	if voice.is_empty():
		return
	update()
	if unit == _now_unit and _now_number >= 0:
		return
	for w: Array in _waiting:
		if int(w[0]) == unit:
			w[1] = voice
			return
	if _now_number < 0:
		_start(unit, voice)
		return
	if _waiting.size() >= MAX_WAITING:
		return
	_waiting.append([unit, voice])


## 鳴り終わったら次の声を鳴らす。毎コマ呼ぶ。
func update() -> void:
	if _now_number >= 0 and bool(playing.call(_now_number)):
		return
	_now_unit = -1
	_now_number = -1
	while not _waiting.is_empty():
		var w: Array = _waiting.pop_front()
		if _start(int(w[0]), String(w[1])):
			return


## 列を空にする（戦闘のやり直しなど）。
func clear() -> void:
	_now_unit = -1
	_now_number = -1
	_waiting.clear()


func waiting_count() -> int:
	return _waiting.size()


func speaking_unit() -> int:
	return _now_unit


func _start(unit: int, voice: String) -> bool:
	var number := int(play.call(voice))
	if number < 0:
		return false
	_now_unit = unit
	_now_number = number
	return true
