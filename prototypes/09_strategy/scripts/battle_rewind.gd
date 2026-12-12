# 戦闘の巻き戻し（時間を戻す技）のための記録（#1427 段階①、仕様 docs/codex/tasks/BATTLE-REWIND.md）。
#   決まった間隔で戦闘の計算の状態（スナップショット）を写し、決まった秒数だけ持つ「リングバッファ」。
#   満杯になったら一番古いものから捨てる。ファイルには保存しない（メモリの中だけ）。
#   1件の中身：{"native_tick", "story_tick", "core", "growth", "siege_plans", "structures", "units", "squads", "bytes"}
#   刻みは C++ の刻み（native_tick）で数える。巻き戻すと C++ の刻みも一緒に戻るため。
extends RefCounted

const DEFAULTS := {"interval_sec": 1, "keep_sec": 10, "memory_mb": 64, "max_per_battle": 3,
	"cooldown_sec": 3, "always_record": false}
# 整数の欄の範囲 [最小, 最大]。cooldown_sec は仕様に範囲が無いので 0〜60 とする。
const RANGES := {"interval_sec": [1, 5], "keep_sec": [1, 30], "memory_mb": [8, 512],
	"max_per_battle": [0, 99], "cooldown_sec": [0, 60]}
const NEVER := -(1 << 40)

var tick_rate := 30
var interval_ticks := 30
var keep_sec := 10
var keep_ticks := 300
var memory_limit := 64 * 1024 * 1024
var max_per_battle := 3
var cooldown_sec := 3
var always_record := false

var records: Array[Dictionary] = []   # 古い順
var used := 0                         # この戦闘で使った回数
var last_cut := ""                    # 最後に区切った理由（同じ刻みの区切りは「、」でつなぐ）
var total_bytes := 0
var stopped := false                  # 1件だけで上限を超えたので記録をやめた
var _last_record := NEVER
var _cut_open := false                # 区切りの後、まだ記録していない
var _warned := false


# 作品の rules.json の battle_rewind を読む（欄はすべて省略可）。範囲外・型違いは既定値にして警告。
func setup(rules: Dictionary, p_tick_rate: int) -> void:
	tick_rate = maxi(1, p_tick_rate)
	var raw: Variant = rules.get("battle_rewind", {})
	if not raw is Dictionary:
		push_warning("rules の battle_rewind は {…} で書いてください。既定値を使います。")
		raw = {}
	var values := DEFAULTS.duplicate()
	for key: String in DEFAULTS:
		if not raw.has(key):
			continue
		var value: Variant = raw[key]
		if key == "always_record":
			if value is bool:
				values[key] = value
			else:
				push_warning("battle_rewind.always_record は true か false で書いてください。既定値を使います。")
			continue
		var limits: Array = RANGES[key]
		if (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) \
				and float(value) >= limits[0] and float(value) <= limits[1]:
			values[key] = int(value)
		else:
			push_warning("battle_rewind.%s は %d〜%d の整数で書いてください。既定値 %s を使います。" % [key, limits[0], limits[1], str(DEFAULTS[key])])
	interval_ticks = int(values.interval_sec) * tick_rate
	keep_sec = int(values.keep_sec)
	keep_ticks = keep_sec * tick_rate
	memory_limit = int(values.memory_mb) * 1024 * 1024
	max_per_battle = int(values.max_per_battle)
	cooldown_sec = int(values.cooldown_sec)
	always_record = bool(values.always_record)


# 前回の記録から間隔以上たったか（区切りの直後と、記録が空で飛ばした次の刻みは true）。
func want_record(native_tick: int) -> bool:
	return not stopped and native_tick - _last_record >= interval_ticks


# 入れて、keep 秒より古い分（入れた記録の刻みが基準）とメモリの上限を超えた分を古い順に捨てる。
func push(snapshot: Dictionary) -> void:
	if stopped:
		return
	var size := int(snapshot.bytes)
	if size > memory_limit:
		stopped = true
		records.clear()
		total_bytes = 0
		if not _warned:
			_warned = true
			push_warning("戦闘の記録1件（%d バイト）が巻き戻しのメモリの上限を超えるため、この戦闘では巻き戻せません。" % size)
		return
	records.append(snapshot)
	total_bytes += size
	_last_record = int(snapshot.native_tick)
	_cut_open = false
	var now := int(snapshot.native_tick)
	while records.size() > 1 and (now - int(records[0].native_tick) > keep_ticks or total_bytes > memory_limit):
		total_bytes -= int(records[0].bytes)
		records.pop_front()


# 今から seconds 秒前（以前）の一番新しい記録。無ければ戻れるところまで（一番古い記録）。keep 秒より前は選ばない。
func pick(native_tick: int, seconds: int) -> Dictionary:
	var target := native_tick - seconds * tick_rate
	var best := {}
	var oldest := {}
	for row: Dictionary in records:
		var at := int(row.native_tick)
		if native_tick - at > keep_ticks or at >= native_tick:
			continue
		if oldest.is_empty():
			oldest = row
		if at <= target:
			best = row
	return best if not best.is_empty() else oldest


# 戻した先より新しい記録を捨てる（その「未来」は無くなったので）。戻した先の記録は残す。
func drop_after(native_tick: int) -> void:
	var kept: Array[Dictionary] = []
	total_bytes = 0
	for row: Dictionary in records:
		if int(row.native_tick) <= native_tick:
			kept.append(row)
			total_bytes += int(row.bytes)
	records = kept
	_last_record = native_tick


# 区切り：これより前へは戻れない。全部捨てて理由を残す。
func cut(reason: String) -> void:
	records.clear()
	total_bytes = 0
	_last_record = NEVER
	if _cut_open and not last_cut.is_empty():
		if reason not in last_cut.split("、"):
			last_cut += "、" + reason
	else:
		last_cut = reason
	_cut_open = true


# 今から何秒前まで戻れるか（切り捨て）。
func available_seconds(native_tick: int) -> int:
	for row: Dictionary in records:
		var at := int(row.native_tick)
		if native_tick - at > keep_ticks or at >= native_tick:
			continue
		return mini(keep_sec, floori(float(native_tick - at) / float(tick_rate)))
	return 0


func latest() -> Dictionary:
	return records[-1] if not records.is_empty() else {}
