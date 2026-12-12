# 戦闘の巻き戻し（時間を戻す技）の保存の係（#1447、仕様 docs/codex/tasks/BATTLE-REWIND.md）。
#   技の Lua の rewind_save() で、その時の戦場全体を写して「使い手」に結びつけて持つ（1人につき1つ、新しく呼べば上書き）。
#   使い手が倒れたら、戦闘側（battle_sim）がその刻みの最後に1回だけ保存の時へ戻す。戻ったら保存は使い切り（1人1回）。
#   1秒ごとの記録（#1427 のリングバッファ）はやめた。ファイルには保存しない（メモリの中だけ）。
#   1件の中身：{"native_tick", "story_tick", "core", "growth", "siege_plans", "structures", "units", "squads", "bytes",
#   "objective_progress"}。同じ刻みに保存した人どうしは同じ1件を共有する。
extends RefCounted

const DEFAULTS := {"memory_mb": 64}
const RANGES := {"memory_mb": [8, 512]}
# 使わなくなった欄（#1447 で1秒ごとの記録と回数・待ち時間をやめた）。書いてあれば1回だけ知らせて無視する。
const RETIRED := ["interval_sec", "keep_sec", "max_per_battle", "cooldown_sec", "always_record"]
# 区切りの決まり（作者に相談中のおすすめ案）。true：区切りの刻みの最後に、生きている使い手の保存を自動で取り直す。
#   false にすると「区切りで保存が消える」になる。決まりはここと cut() の1か所だけ。
const RESAVE_AFTER_CUT := true

var memory_limit := 64 * 1024 * 1024
var saves := {}        # 使い手のユニット番号 → 保存（上の1件）
var pending := {}      # 使い手のユニット番号 → true：この刻みの最後に写す（技の要求・区切りの取り直し）
var used := {}         # 使い手のユニット番号 → true：この戦闘で戻った人（1人1回）
var rewinds := 0       # この戦闘で戻った回数（途中保存の版6の rewind_used に書く）
var last_cut := ""     # 最後に区切った理由（同じ刻みの区切りは「、」でつなぐ）
var stopped := false   # 1件だけで上限を超えたので保存をやめた
var _cut_open := false # 区切りの後、まだ刻みの最後を通っていない
var _warned := false


# 作品の rules.json の battle_rewind を読む（欄はすべて省略可）。範囲外・型違いは既定値にして警告。
func setup(rules: Dictionary) -> void:
	var raw: Variant = rules.get("battle_rewind", {})
	if not raw is Dictionary:
		push_warning("rules の battle_rewind は {…} で書いてください。既定値を使います。")
		raw = {}
	var values := DEFAULTS.duplicate()
	for key: String in DEFAULTS:
		if not raw.has(key):
			continue
		var value: Variant = raw[key]
		var limits: Array = RANGES[key]
		if (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) \
				and float(value) >= limits[0] and float(value) <= limits[1]:
			values[key] = int(value)
		else:
			push_warning("battle_rewind.%s は %d〜%d の整数で書いてください。既定値 %s を使います。" % [key, limits[0], limits[1], str(DEFAULTS[key])])
	for key: String in RETIRED:
		if raw.has(key):
			push_warning("battle_rewind.%s は使わなくなりました（巻き戻しは技で保存し、倒れたら1人1回戻る形です）。" % key)
	memory_limit = int(values.memory_mb) * 1024 * 1024


# 使い手が保存できるか（この戦闘でまだ戻っていない・上限で止まっていない）。生死・勝敗は戦闘側が見る。
func can_save(holder: int) -> bool:
	return not stopped and not used.has(holder)


# 保存を持っているか（この刻みの最後に写す予定も含む）。
func has_save(holder: int) -> bool:
	return saves.has(holder) or pending.has(holder)


# この刻みの最後に写す。
func request(holder: int) -> void:
	if can_save(holder):
		pending[holder] = true


# 写した1件を、待っていた使い手全員に結びつける（上書き）。メモリの上限を超えるなら結びつけない。
func store(holders: Array, snapshot: Dictionary) -> void:
	pending.clear()
	if stopped or holders.is_empty():
		return
	var size := int(snapshot.bytes)
	if size > memory_limit:
		stopped = true
		saves.clear()
		_warn("巻き戻しの保存1件（%d バイト）がメモリの上限を超えるため、この戦闘では巻き戻せません。" % size)
		return
	var old := {}
	for holder: int in holders:
		old[holder] = saves.get(holder)
		saves[holder] = snapshot
	if total_bytes() > memory_limit:
		for holder: int in holders:
			if old[holder] == null:
				saves.erase(holder)
			else:
				saves[holder] = old[holder]
		_warn("巻き戻しの保存の合計がメモリの上限を超えるため、新しい保存をしませんでした。")


# 持っている保存の合計の大きさ（同じ1件を共有する人は1回だけ数える）。
func total_bytes() -> int:
	var seen := {}
	var total := 0
	for holder: int in saves:
		var snapshot: Dictionary = saves[holder]
		var at := int(snapshot.native_tick)
		if not seen.has(at):
			seen[at] = true
			total += int(snapshot.bytes)
	return total


# 倒れた使い手のうち、いちばん古い保存の人（同じ刻みならユニット番号の小さい人）。無ければ -1。
static func oldest(saves_by_holder: Dictionary, fallen: Array) -> int:
	var best := -1
	var best_tick := 0
	for holder: int in fallen:
		if not saves_by_holder.has(holder):
			continue
		var at := int(saves_by_holder[holder].native_tick)
		if best < 0 or at < best_tick or (at == best_tick and holder < best):
			best = holder
			best_tick = at
	return best


# 戻った後：使い手の保存を使い切り、戻った時より後に取ったほかの人の保存と、この刻みの要求を消す。
func consume(holder: int, native_tick: int) -> void:
	saves.erase(holder)
	used[holder] = true
	rewinds += 1
	pending.clear()
	for other: int in saves.keys():
		if int(saves[other].native_tick) > native_tick:
			saves.erase(other)


# 使い手の保存を捨てる（倒れたのに戻れなかった・撤退した）。
func drop(holder: int) -> void:
	saves.erase(holder)
	pending.erase(holder)


# 区切り：これより前の保存へは戻れない。RESAVE_AFTER_CUT なら、使い手をこの刻みの最後に写し直す予定に入れる。
func cut(reason: String) -> void:
	if RESAVE_AFTER_CUT:
		for holder: int in saves:
			pending[holder] = true
	saves.clear()
	if _cut_open and not last_cut.is_empty():
		if reason not in last_cut.split("、"):
			last_cut += "、" + reason
	else:
		last_cut = reason
	_cut_open = true


# 途中保存の読み込み：保存はファイルに無いので全部消す（取り直しもしない）。
func clear(reason: String) -> void:
	saves.clear()
	pending.clear()
	last_cut = reason
	_cut_open = true


# 刻みの最後に毎回1回（区切りの理由をつなぐのはこの刻みの中だけ）。
func end_step() -> void:
	_cut_open = false


func _warn(message: String) -> void:
	if not _warned:
		_warned = true
		push_warning(message)
