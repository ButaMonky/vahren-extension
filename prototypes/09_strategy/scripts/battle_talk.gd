extends RefCounted
## 戦況の台詞（原作式）：コンピュータの軍の「方針」が変わると、その軍の兵が少し間をおいて方針に合う台詞を話す。
##
## 原作の流れ（研究資料 REF_SIMPLE_BATTLE_ENGINE §23.6）：
##   1. 軍の考え（0x44B240 など）が、決まった間隔（period_frames コマ）ごとに方針を決める。
##      敵と自軍の「戦力」（兵種の strength、生きている兵の合計）の比 R＝敵÷自軍 と閾値で決める（_raw_mode）。
##      決めた番号は、始めのうち・残り時間が少ないときは前進（advance）に置き換える（_recode）。
##   2. 番号を台詞の札にする：0 hold、1・2・7 even、3 push、6 advance、8 back。札が変わると、軍の兵ごとに
##      「話すまでの待ち」を乱数で決めて上書きする（待ちの元＝period_frames × 札ごとの倍率）。
##   3. 待ちが 0 になった兵が、その札の台詞の組を混ぜて最初の組を選び、その中から台詞を選んで話す。
##      話した声（@ の後ろ）は兵ごとの履歴に入れ、しばらく同じ声を選ばない。話した後は数回話さない（間隔の印）。
##   4. 技の台詞を話した兵は、しばらく（原作 75 コマ）戦況の台詞を話さない。待ちが残っていれば、そこまで延ばす。
## 戦闘の始まりには、兵を混ぜて1人ずつ見て、5つの札から1つ選び、声の付いた台詞があれば1つだけ話す（0x4922A0）。
##
## 兵種の欄 talk：{"hold": [組, 組…], "advance": […], "even": […], "push": […], "back": […]}。組は台詞の配列。
##   台詞をそのまま並べた形（["台詞", …]）も、1つの組として読む。
## 兵種の欄 talk_chance：戦況の台詞を話す兵の候補になる % （原作の force_voice。on は 100）。書かなければ 100。
##   候補は兵ごとに初めて見たとき1回だけ決める（原作 0x447810 の候補の配列。毎回の抽選ではない）。
## 兵種の欄 strength：方針の計算に使う戦力（原作 0x587CC0 の値）。無ければ最大体力を使う。
## 数は決まりのデータ（rules）の talk_mood で変えられる（DEFAULTS）。
## 台詞は表示だけの物なので、戦闘の結果（照合値）を変えない。乱数は戦闘の乱数と別の物を使う。

const MOODS := ["hold", "advance", "even", "push", "back"]
const MOOD_OF_MODE := {0: "hold", 1: "even", 2: "even", 3: "push", 4: "hold", 5: "hold", 6: "advance", 7: "even", 8: "back"}

# 決まり（rules）の talk_mood で変えられる数の既定。時間はすべて原作のコマ（frames_per_sec で秒にする）。
const DEFAULTS := {
	"period_frames": 200,         # 方針を見直す間隔・待ちの元（原作 0x65C150。unit_keep_form が on なら 400）
	"wait_scale": {"hold": 0.6, "advance": 0.3, "even": 0.8, "push": 0.8, "back": 0.8},   # 原作 0x44B8F2〜
	"mode_coe": 33,               # btl_mode_coe
	"kosen": 50,                  # 軍の好戦の値（仮。勢力ごとの値は未対応）
	"charge_mode": 25,            # btl_chargemode
	"attack_mode": 100,           # btl_attackmode
	"think": 1,                   # 方針の考え方（原作のモード 1・2・3）
	"early_checks": 10,           # 見直しがこの回数までは前進（原作 manager+0x98 ≤ 10）
	"original_late_clock": false, # 原作通常戦闘の終盤判定に10コマ単位の時計を使う。
	"late_pct": 20,               # 残り時間がこの % を切ったら、五分のとき前進（原作 0.2 × btl_limit）
	"skill_hold_frames": 75,      # 技の台詞の後に戦況の台詞を待つ長さ（原作 0x57C101）
	"voice_ttl": 20000,           # 話した声を覚えておく回数（原作 0x57B380）
	"no_repeat": 20,              # 新しく話したとき、覚えている声の残りをここまで縮める（b_sound_no_repeat）
	"draws": 2,                   # 覚えている声を避けて選び直す回数
	"gap_min": 1,                 # 話した後に話さない回数の下限（b_sound_itv_min）
	"gap_max": 10,                # 上限（b_sound_itv_max。この数の 1 つ前まで）
	"original_silent_no_gap": false, # 原作由来の発言で無音台詞を音声の間隔に含めない。
	"opening": true,              # 戦闘の始まりの台詞
}
const GAP := "#gap"               # 履歴の中の「間隔の印」

var active := false
var options := DEFAULTS.duplicate(true)
var _rng := RandomNumberGenerator.new()
var _mood := {}            # 軍 → 今の札
var _checks := {}          # 軍 → 方針を見直した回数
var _next_check := 0.0     # 次に方針を見直す戦闘の秒
var _wait := {}            # 兵 → 話すまでの残り秒
var _say_mood := {}        # 兵 → 話す札
var _hold_until := {}      # 兵 → この秒までは戦況の台詞を話さない
var _heard := {}           # 兵 → {声: 残りの回数}
var _candidate := {}       # 兵 → 戦況の台詞の候補か（初めて見たときに決める）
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
	_checks.clear()
	_wait.clear()
	_say_mood.clear()
	_hold_until.clear()
	_heard.clear()
	_candidate.clear()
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
		_next_check = _clock + _seconds(float(options.period_frames), fps)
		for side in range(sim.auto_teams.size()):
			if not sim.auto_teams[side]:
				continue
			_checks[side] = int(_checks.get(side, 0)) + 1
			var mood: String = MOOD_OF_MODE.get(_recode(sim, side, _raw_mode(sim, side), fps), "hold")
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


# 兵の戦力（兵種の strength。無ければ最大体力）。
static func strength(sim, unit: int) -> float:
	var type_number: int = sim.utype[unit]
	if type_number >= 0 and type_number < sim.types.size():
		var value: Variant = sim.types[type_number].get("strength")
		if value is float or value is int:
			return float(value)
	return float(sim.max_hp[unit]) if unit < sim.max_hp.size() else 0.0


# 方針の番号（原作 0x44B240・0x44BBB0・0x44CD70）。R＝敵の戦力÷自軍の戦力（自軍が 0 なら 1）。
func _raw_mode(sim, side: int) -> int:
	var mine := 0.0
	var theirs := 0.0
	for u in sim.n:
		if not sim.alive[u]:
			continue
		if sim.team[u] == side:
			mine += strength(sim, u)
		else:
			theirs += strength(sim, u)
	var ratio: float = theirs / mine if mine > 0.0 else 1.0
	var base := float(options.mode_coe) / 100.0 * float(options.kosen) / 100.0
	var low := float(options.charge_mode) / 100.0 + base
	var high := float(options.attack_mode) / 100.0 + base
	match int(options.think):
		2:
			var high2 := float(options.attack_mode) / 100.0 + 2.0 * base
			if ratio < low:
				return 3
			if ratio < high2:
				return 2
			return 7 if is_equal_approx(ratio, high2) else 8
		3:
			return 3 if ratio <= low else 1
		_:
			if ratio < low:
				return 3
			if ratio < high:
				return 1
			return 8 if ratio > low + 1.0 else 7


# 置き換え（原作 0x449500）：見直しが始めのうちは前進。五分（1・7）で残り時間が少なければ前進。
func _recode(sim, side: int, mode: int, fps := 25.0) -> int:
	if mode != 0 and int(_checks.get(side, 0)) <= int(options.early_checks):
		return 6
	if mode == 1 or mode == 7:
		var limit := float(sim.time_limit_ticks()) / maxf(1.0, float(sim.rate())) if sim.has_method("time_limit_ticks") else 0.0
		var original: Variant = options.original_late_clock
		if original is bool and original and limit > 0.0:
			var clock: Variant = sim.get("native_tick")
			if clock is int and clock >= 0:
				# 残り秒の表示は切り上げ。原作の台詞判断だけは表示秒でなく10コマ単位の時計を見る。
				var unit_per_second := maxf(1.0, fps) / 10.0
				var full := roundi(limit * unit_per_second)
				var elapsed := floori(float(clock) / float(sim.rate()) * unit_per_second + 1e-8)
				var threshold := roundi(float(full) * float(options.late_pct) / 100.0)
				return 6 if full - elapsed < threshold else mode
		if limit > 0.0 and float(sim.remaining_seconds()) < limit * float(options.late_pct) / 100.0:
			return 6
	return mode


# 札が変わった軍の兵に、話すまでの待ちを付ける（上書き。原作 0x44B8E8〜0x44B928、0x577220）。
func _reserve(sim, side: int, mood: String, fps: float) -> void:
	var scale := float((options.wait_scale as Dictionary).get(mood, 0.8))
	var most := maxi(1, int(0.5 + float(options.period_frames) * scale))
	for u in sim.n:
		if not sim.alive[u] or sim.team[u] != side or not _is_candidate(sim, u) or _sets(sim, u, mood).is_empty():
			continue
		var wait: float = _seconds(float(1 + _rng.randi_range(0, most - 2) if most > 1 else 1), fps)
		wait = maxf(wait, float(_hold_until.get(u, -1.0)) - _clock)
		_wait[u] = wait
		_say_mood[u] = mood


# 戦況の台詞の候補か（兵種の talk_chance %。原作 0x44808B〜0x4480AF：floor(乱数 × 100) < 値）。
func _is_candidate(sim, unit: int) -> bool:
	if not _candidate.has(unit):
		var chance := 100.0
		var type_number: int = sim.utype[unit]
		if type_number >= 0 and type_number < sim.types.size():
			var value: Variant = sim.types[type_number].get("talk_chance")
			if value is float or value is int:
				chance = float(value)
		_candidate[unit] = float(_rng.randi_range(0, 99)) < chance
	return bool(_candidate[unit])


# その札の台詞の組（古い形の「台詞の配列」は1つの組にする）。
func _sets(sim, unit: int, mood: String) -> Array:
	var type_number: int = sim.utype[unit]
	if type_number < 0 or type_number >= sim.types.size():
		return []
	var talk: Variant = sim.types[type_number].get("talk")
	if not talk is Dictionary or not talk.get(mood) is Array or talk[mood].is_empty():
		return []
	var sets: Array = talk[mood]
	return sets if sets[0] is Array else [sets]


# 声の ID（@ の後ろ）。声の無い台詞は ""（原作は声の無い台詞を履歴に入れない）。
static func voice_of(text: String) -> String:
	var at := text.rfind("@")
	return text.substr(at + 1).strip_edges() if at >= 0 else ""


# 台詞を選ぶ（原作 0x57B380）：組を1つ選び、その中から選ぶ。声の履歴を見て、話したら履歴を進める。
func _pick(sim, unit: int, mood: String) -> String:
	var sets := _sets(sim, unit, mood)
	if sets.is_empty():
		return ""
	var lines: Array = sets[_rng.randi_range(0, sets.size() - 1)]
	if lines.is_empty():
		return ""
	var heard: Dictionary = _heard.get(unit, {})
	var text := ""
	if heard.is_empty():
		# 履歴が空：1回選び、声があれば入れるだけ（減らす・間隔の印は無し）。
		text = String(lines[_rng.randi_range(0, lines.size() - 1)])
		if not voice_of(text).is_empty():
			heard[voice_of(text)] = int(options.voice_ttl)
			_heard[unit] = heard
		return text
	if not heard.has(GAP):
		for attempt in maxi(1, int(options.draws)):
			var tried := String(lines[_rng.randi_range(0, lines.size() - 1)])
			if voice_of(tried).is_empty() or not heard.has(voice_of(tried)):
				text = tried
				break
	if not text.is_empty():
		for key in heard:
			if int(heard[key]) >= int(options.voice_ttl) / 2:
				heard[key] = mini(int(heard[key]), int(options.no_repeat))
		if not voice_of(text).is_empty():
			heard[voice_of(text)] = int(options.voice_ttl)
		# 明示された作品では、無声台詞の表示は次の音声を止めない。
		var original: Variant = options.original_silent_no_gap
		if not (original is bool and original and voice_of(text).is_empty()):
			var gap_max := maxi(int(options.gap_min) + 1, int(options.gap_max))
			heard[GAP] = _rng.randi_range(int(options.gap_min), gap_max - 1)
	for key in heard.keys():
		heard[key] = int(heard[key]) - 1
		if int(heard[key]) <= 0:
			heard.erase(key)
	_heard[unit] = heard
	return text


# 戦闘の始まり（原作 0x4922A0）：兵を混ぜ、1人ずつ5つの札から1つ選び、台詞を混ぜて先頭2つを見る。声の付いた台詞があれば話して終わり。
func _opening(sim) -> Array:
	var initial := _rng.state
	var first := _pick_opening(sim, false)
	if first.is_empty() or _opening_eligible(sim, int(first[0])):
		return first
	# 除外対象が実際に選ばれたときだけ選び直す。戦況台詞の乱数は従来の続きへ戻す。
	var after := _rng.state
	_rng.state = initial
	var eligible := _pick_opening(sim, true)
	_rng.state = after
	return eligible


# 原作の開幕対象外だと明示された兵種だけを除外する。
func _opening_eligible(sim, unit: int) -> bool:
	var type_number: int = sim.utype[unit]
	if type_number < 0 or type_number >= sim.types.size():
		return true
	var eligible: Variant = sim.types[type_number].get("original_opening_eligible")
	return not (eligible is bool and not eligible)


func _pick_opening(sim, eligible_only: bool) -> Array:
	var order: Array = range(sim.n)
	_shuffle(order)
	for u in order:
		if not sim.alive[u] or (eligible_only and not _opening_eligible(sim, u)):
			continue
		var sets := _sets(sim, u, MOODS[_rng.randi_range(0, MOODS.size() - 1)])
		if sets.is_empty():
			continue
		var lines: Array = (sets[_rng.randi_range(0, sets.size() - 1)] as Array).duplicate()
		_shuffle(lines)
		for k in mini(2, lines.size()):
			var text := String(lines[k])
			var at := text.rfind("@")
			if at >= 0 and not text.substr(at + 1).strip_edges().is_empty():
				return [u, text]
	return []


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var keep = list[i]
		list[i] = list[j]
		list[j] = keep
