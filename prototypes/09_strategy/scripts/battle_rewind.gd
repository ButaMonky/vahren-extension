# 戦闘の巻き戻し（時間を戻す技）の保存の係（#1447、仕様 docs/codex/tasks/BATTLE-REWIND.md）。
#   技の Lua の rewind_save([u]) で、その時の戦場全体を写して「使い手」ごとに1件持つ（新しく呼べば持ち主が別の人でも上書き）。
#   持ち主（#1468 段階C。省略すると使い手）が倒れたら、戦闘側（battle_sim）がその刻みの最後に1回だけ保存の時へ戻す。
#   「1戦闘1回」は使い手で数える（戻った使い手は、だれを持ち主にしてももう保存できない）。
#   1秒ごとの記録（#1427 のリングバッファ）はやめた。ファイルには保存しない（メモリの中だけ）。
#   1件の中身：{"native_tick", "story_tick", "core", "growth", "siege_plans", "structures", "units", "squads", "bytes",
#   "objective_progress", "holder", "caster", "skill_type"}。同じ刻みに保存した人どうしは写し（core など）を共有し、
#   holder・caster・skill_type だけを使い手ごとに持つ（skill_type はその Lua の技の型番号。戻る直前の Lua を引く。無ければ -1）。
extends RefCounted

const DEFAULTS := {"memory_mb": 64}
const RANGES := {"memory_mb": [8, 512]}
# 使わなくなった欄（#1447 で1秒ごとの記録と回数・待ち時間をやめた）。書いてあれば1回だけ知らせて無視する。
const RETIRED := ["interval_sec", "keep_sec", "max_per_battle", "cooldown_sec", "always_record"]
# 区切りの決まり（作者に相談中のおすすめ案）。true：区切りの刻みの最後に、生きている使い手の保存を自動で取り直す。
#   false にすると「区切りで保存が消える」になる。決まりはここと cut() の1か所だけ。
const RESAVE_AFTER_CUT := true
# 写す予定の1件の既定（使い手が持ち主、技なし）。
const NO_SKILL := -1

var memory_limit := 64 * 1024 * 1024
var saves := {}        # 使い手のユニット番号 → 保存（上の1件）
var pending := {}      # 使い手のユニット番号 → {"holder", "skill_type"}：この刻みの最後に写す（技の要求・区切りの取り直し）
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


# 使い手が保存できるか（この戦闘でまだ戻っていない・上限で止まっていない）。生死・陣営・勝敗は戦闘側が見る。
func can_save(caster: int) -> bool:
	return not stopped and not used.has(caster)


# 保存を持っているか（この刻みの最後に写す予定も含む）。
func has_save(caster: int) -> bool:
	return saves.has(caster) or pending.has(caster)


# 使い手の保存の持ち主（この刻みの最後に写す予定を先に見る）。無ければ -1。
func holder_of(caster: int) -> int:
	if pending.has(caster):
		return int(pending[caster].holder)
	if saves.has(caster):
		return int(saves[caster].holder)
	return -1


# この刻みの最後に写す。holder は持ち主（省略・負なら使い手）、skill_type はその Lua の技の型番号（無ければ -1）。
func request(caster: int, holder := -1, skill_type := NO_SKILL) -> void:
	if can_save(caster):
		pending[caster] = {"holder": caster if holder < 0 else holder, "skill_type": skill_type}


# 写した1件を、待っていた使い手全員に結びつける（上書き）。メモリの上限を超えるなら結びつけない。
#   casters は使い手の番号の配列。持ち主・技は pending の値から取る（無ければ使い手が持ち主、技なし）。
func store(casters: Array, snapshot: Dictionary) -> void:
	var plan := pending.duplicate()
	pending.clear()
	if stopped or casters.is_empty():
		return
	var size := int(snapshot.bytes)
	if size > memory_limit:
		stopped = true
		saves.clear()
		_warn("巻き戻しの保存1件（%d バイト）がメモリの上限を超えるため、この戦闘では巻き戻せません。" % size)
		return
	var old := {}
	for caster: int in casters:
		old[caster] = saves.get(caster)
		var info: Dictionary = plan.get(caster, {})
		var entry := snapshot.duplicate()
		entry["caster"] = caster
		entry["holder"] = int(info.get("holder", caster))
		entry["skill_type"] = int(info.get("skill_type", NO_SKILL))
		saves[caster] = entry
	if total_bytes() > memory_limit:
		for caster: int in casters:
			if old[caster] == null:
				saves.erase(caster)
			else:
				saves[caster] = old[caster]
		_warn("巻き戻しの保存の合計がメモリの上限を超えるため、新しい保存をしませんでした。")


# 持っている保存の合計の大きさ（同じ1件を共有する人は1回だけ数える）。
func total_bytes() -> int:
	var seen := {}
	var total := 0
	for caster: int in saves:
		var snapshot: Dictionary = saves[caster]
		var at := int(snapshot.native_tick)
		if not seen.has(at):
			seen[at] = true
			total += int(snapshot.bytes)
	return total


# 持ち主が倒れた使い手（fallen）のうち、いちばん古い保存の使い手（同じ刻みなら使い手の番号の小さい人）。無ければ -1。
#   表は使い手 → 保存（保存の中に持ち主）。
static func oldest(saves_by_caster: Dictionary, fallen: Array) -> int:
	var best := -1
	var best_tick := 0
	for caster: int in fallen:
		if not saves_by_caster.has(caster):
			continue
		var at := int(saves_by_caster[caster].native_tick)
		if best < 0 or at < best_tick or (at == best_tick and caster < best):
			best = caster
			best_tick = at
	return best


# 戻った後：使い手の保存を使い切り（もう戻った印は使い手に付く）、戻った時より後に取ったほかの人の保存と、この刻みの要求を消す。
func consume(caster: int, native_tick: int) -> void:
	saves.erase(caster)
	used[caster] = true
	rewinds += 1
	pending.clear()
	for other: int in saves.keys():
		if int(saves[other].native_tick) > native_tick:
			saves.erase(other)


# 使い手の保存を捨てる（持ち主が倒れたのに戻れなかった・撤退した）。
func drop(caster: int) -> void:
	saves.erase(caster)
	pending.erase(caster)


# 区切り：これより前の保存へは戻れない。RESAVE_AFTER_CUT なら、使い手ごとに同じ持ち主でこの刻みの最後に写し直す予定に入れる
#   （持ち主が生きていなければ写す時に飛ばす。battle_sim の _rewind_capture）。
func cut(reason: String) -> void:
	if RESAVE_AFTER_CUT:
		for caster: int in saves:
			if pending.has(caster):
				continue  # この刻みの新しい要求（持ち主が別の人でも）を優先する
			var saved: Dictionary = saves[caster]
			pending[caster] = {"holder": int(saved.get("holder", caster)), "skill_type": int(saved.get("skill_type", NO_SKILL))}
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
