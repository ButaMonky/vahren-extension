extends RefCounted
## 戦況の台詞（原作式）：コンピュータの軍の「方針」が変わると、その軍の兵が少し間をおいて方針に合う台詞を話す。
##
## 原作の流れ（研究資料 §23.6）：
##   1. 軍の考え（原作の Enemy）が方針を決める。方針は hold（待つ）・advance（前進）・even（五分）・push（押している）・back（押されている）の5つ。
##   2. 方針が変わると、軍の兵ごとに「話すまでの待ち」を乱数で決める（方針ごとに長さが違う）。
##   3. 待ちが 0 になった兵が、自分の台詞の表（兵種の talk の、その方針の欄）から1つ選んで話す。
##   4. 技の台詞を話した兵は、しばらく（原作 75 コマ）戦況の台詞を話さない。待ちが残っていれば、そこまで延ばす。
##   5. 同じ台詞を続けて話さないよう、最近話した台詞は選び直す（2回まで）。
## 戦闘の始まりには、話せる兵を混ぜて1人ずつ見て、5つの方針から1つを選び、声の付いた台詞があれば1つだけ話す（原作は声が出る設定のときだけ）。
##
## 方針の決め方は、原作の軍の考えを移すまでの仮の決まり（_mood）。体力の合計の比で決め、数は決まりの talk_mood で変えられる。
## 台詞は表示だけの物なので、戦闘の結果（照合値）を変えない。乱数は戦闘の乱数と別の物を使う。

const MOODS := ["hold", "advance", "even", "push", "back"]

# 決まり（rules）の talk_mood で変えられる数の既定。時間はすべて原作のコマ（frames_per_sec で秒にする）。
const DEFAULTS := {
	"check_frames": 125,          # 方針を見直す間隔（仮）
	"advance_frames": 250,        # 始まってからこの間は advance（仮）
	"push_ratio": 1.25,           # 自軍の体力の合計 ÷ 敵の合計 がこれ以上なら push（仮）
	"back_ratio": 0.8,            # これより下なら back。間は even（仮）
	"wait_frames": 200,           # 話すまでの待ちの元（原作 0x65C150 の既定 200）
	"wait_scale": {"hold": 0.6, "advance": 0.3, "even": 0.8, "push": 0.8, "back": 0.8},   # 原作 0x44B8F2〜
	"skill_hold_frames": 75,      # 技の台詞の後に戦況の台詞を待つ長さ（原作 0x57C101）
	"retry": 2,                   # 最近話した台詞を避けて選び直す回数（原作 0x57B380）
	"remember": 3,                # 最近話した台詞として覚えておく数（仮）
	"opening": true,              # 戦闘の始まりの台詞
}

var active := false
var options := DEFAULTS.duplicate(true)
var _rng := RandomNumberGenerator.new()
var _mood := {}            # 軍 → 今の方針
var _next_check := 0.0     # 次に方針を見直す戦闘の秒
var _wait := {}            # 兵 → 話すまでの残り秒
var _say_mood := {}        # 兵 → 話す方針
var _hold_until := {}      # 兵 → この秒までは戦況の台詞を話さない
var _recent := {}          # 兵 → 最近話した台詞の配列
var _opened := false
var _clock := 0.0


static func has_talk(def: Dictionary) -> bool:
	var talk: Variant = def.get("talk")
	if not talk is Dictionary:
		return false
	for mood in MOODS:
		if talk.get(mood) is Array and not talk[mood].is_empty():
			return true
	return false


func setup(types: Array, rules: Dictionary, seed_value: int) -> void:
	active = false
	for def in types:
		if def is Dictionary and has_talk(def):
			active = true
			break
	options = DEFAULTS.duplicate(true)
	var custom: Variant = rules.get("talk_mood")
	if custom is Dictionary:
		for key in custom:
			if options.has(key):
				options[key] = custom[key]
	_rng.seed = hash([seed_value, "talk"])
	_mood.clear()
	_wait.clear()
	_say_mood.clear()
	_hold_until.clear()
	_recent.clear()
	_opened = false
	_clock = 0.0
	_next_check = 0.0


func _seconds(frames: float, fps: float) -> float:
	return frames / maxf(1.0, fps)


# 技の台詞を話した兵：しばらく戦況の台詞を待たせ、残っている待ちを延ばす（原作 0x57C101〜0x57C11A）。
func on_skill_line(unit: int, fps: float) -> void:
	var until := _clock + _seconds(float(options.skill_hold_frames), fps)
	_hold_until[unit] = until
	if _wait.has(unit):
		_wait[unit] = maxf(float(_wait[unit]), until - _clock)


# 1刻み分。sim は戦闘（battle_sim.gd）。返すのは話す台詞 [兵, 台詞] の配列。
func step(sim, fps: float) -> Array:
	var said: Array = []
	if not active or sim.winner != -1:
		return said
	_clock += sim.dt
	if not _opened:
		_opened = true
		if options.opening:
			var first := _opening(sim)
			if not first.is_empty():
				said.append(first)
	if _clock >= _next_check:
		_next_check = _clock + _seconds(float(options.check_frames), fps)
		for side in range(sim.auto_teams.size()):
			if not sim.auto_teams[side]:
				continue
			var mood := _mood_for(sim, side, fps)
			if mood != String(_mood.get(side, "")):
				_mood[side] = mood
				_reserve(sim, side, mood, fps)
	for unit in _wait.keys():
		var left: float = float(_wait[unit]) - sim.dt
		if left > 0.0:
			_wait[unit] = left
			continue
		_wait.erase(unit)
		if unit >= sim.n or not sim.alive[unit] or _clock < float(_hold_until.get(unit, -1.0)):
			continue
		var text := _pick(sim, unit, String(_say_mood.get(unit, "")))
		if not text.is_empty():
			said.append([unit, text])
	return said


# 仮の方針：始めのうちは advance、後は体力の合計の比で push・even・back（原作の軍の考えを移すまで）。
func _mood_for(sim, side: int, fps: float) -> String:
	if _clock < _seconds(float(options.advance_frames), fps):
		return "advance"
	var mine := 0.0
	var theirs := 0.0
	for u in sim.n:
		if not sim.alive[u]:
			continue
		if sim.team[u] == side:
			mine += sim.hp[u]
		else:
			theirs += sim.hp[u]
	var ratio: float = mine / maxf(1.0, theirs)
	if ratio >= float(options.push_ratio):
		return "push"
	if ratio < float(options.back_ratio):
		return "back"
	return "even"


# 方針が変わった軍の兵に、話すまでの待ちを付ける（原作 0x44B8E8〜0x44B928、0x577220）。
func _reserve(sim, side: int, mood: String, fps: float) -> void:
	var scale := float((options.wait_scale as Dictionary).get(mood, 0.8))
	var most := maxi(1, int(float(options.wait_frames) * scale))
	for u in sim.n:
		if not sim.alive[u] or sim.team[u] != side or _lines(sim, u, mood).is_empty():
			continue
		var wait: float = _seconds(float(_rng.randi_range(1, most)), fps)
		wait = maxf(wait, float(_hold_until.get(u, -1.0)) - _clock)
		_wait[u] = wait
		_say_mood[u] = mood


func _lines(sim, unit: int, mood: String) -> Array:
	var type_number: int = sim.utype[unit]
	if type_number < 0 or type_number >= sim.types.size():
		return []
	var talk: Variant = sim.types[type_number].get("talk")
	if not talk is Dictionary or not talk.get(mood) is Array:
		return []
	return talk[mood]


# 最近話した台詞を避けて選ぶ（決まりの retry 回まで。全部最近なら話さない）。
func _pick(sim, unit: int, mood: String) -> String:
	var lines := _lines(sim, unit, mood)
	if lines.is_empty():
		return ""
	var recent: Array = _recent.get(unit, [])
	for attempt in maxi(1, int(options.retry)):
		var text := String(lines[_rng.randi_range(0, lines.size() - 1)])
		if text in recent and lines.size() > 1:
			continue
		recent.append(text)
		while recent.size() > maxi(0, int(options.remember)):
			recent.pop_front()
		_recent[unit] = recent
		return text
	return ""


# 戦闘の始まり（原作 0x4922A0）：兵を混ぜ、1人ずつ5つの方針から1つ選び、台詞を混ぜて先頭2つを見る。声の付いた台詞があれば話して終わり。
func _opening(sim) -> Array:
	var order: Array = range(sim.n)
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var keep = order[i]
		order[i] = order[j]
		order[j] = keep
	for u in order:
		if not sim.alive[u]:
			continue
		var lines := _lines(sim, u, MOODS[_rng.randi_range(0, MOODS.size() - 1)]).duplicate()
		if lines.is_empty():
			continue
		for i in range(lines.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var keep = lines[i]
			lines[i] = lines[j]
			lines[j] = keep
		for k in mini(2, lines.size()):
			var text := String(lines[k])
			var at := text.rfind("@")
			if at >= 0 and not text.substr(at + 1).strip_edges().is_empty():
				return [u, text]
	return []
