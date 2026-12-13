# 合図の係（#1539 段階 H1・H2、仕様 docs/codex/tasks/BATTLE-HOOKS.md §1・§2・§3・§6）。
#   「倒れた」「攻撃を受けた」など戦闘の出来事が起きた瞬間に、登録された Lua だけを動かすための帳面。
#   Lua の watch(...) で付けた見張り（list）と、常に効く合図の使った回数（used）、前の刻みから持ち越した出来事（queue）を持つ。
#   時刻は C++ の刻み（sim.native_tick。巻き戻しで戻る時計）。巻き戻しでも見張りと回数は戻らない（時限の印と同じ）。
#   技の欄 hooks の常に効く合図そのものは型（types[n].hooks）にあり、ここには入れない。
#   途中保存（版9）には入れる。C++ のチェックポイントには入れない。
#   見張り1件：{"unit", "on", "name", "skill", "source", "params", "times_left", "until", "seq"}。list は seq の小さい順。
#   params は様子の合図（H2）の条件の欄（percent・status・area・distance・to・origin・same_origin・side）を
#   normalize_params で整えた形。ほかの合図は空。
#   持ち越し1件：{"on", "unit", "other", "amount", "detail", "reg"}。reg は {"t": "own", "skill", "index"}・
#   {"t": "watch", "seq"}・{"t": "drop"}（倒れた人の見張りを外す印）のどれか。
extends RefCounted

const LIMIT := 256           # 1戦闘で同時に持てる見張り（技の欄の常に効く合図は数えない）
const FIRE_LIMIT := 64       # 1刻みで動かす合図の Lua の数
const CARRY_LIMIT := 1024    # 次の刻みへ持ち越せる件数
const NAME_BYTES := 64
const ENTRY_LIMIT := 16      # 1つの技の hooks の件数
const TARGET_LIMIT := 64     # watch の相手の配列の件数
const TIMES_MAX := 9999
const SECONDS_MAX := 3600
const ENTRY_KEYS := ["on", "name", "lua", "times", "seconds"]
# 条件の欄（段階 H2。skill は H3、event は H4 から）。on を書いた行にだけ、その合図で使えるものを書ける。
const PARAM_KEYS := {
	"hp_below": ["percent"],
	"status_added": ["status"], "status_removed": ["status"],
	"area_enter": ["area"], "area_exit": ["area"],
	"touch": ["distance", "to", "origin", "same_origin", "side"],
	"cast": ["skill"],
	"event_done": ["event"],
}
const ALL_PARAM_KEYS := ["percent", "status", "area", "distance", "to", "origin", "same_origin", "side", "skill", "event"]
const STATE_IDS := {"hp_below": true, "status_added": true, "status_removed": true, "area_enter": true,
	"area_exit": true, "touch": true}
const TOUCH_PAIR_LIMIT := 4096       # 1刻みに比べる「触れた」の組の数
const TOUCH_DISTANCE_DEFAULT := 0.5
const TOUCH_DISTANCE_MAX := 20.0
const ROW_KEYS := ["unit", "on", "name", "skill", "source", "params", "times_left", "until", "seq"]
const QUEUE_KEYS := ["on", "unit", "other", "amount", "detail", "reg"]
# 戦闘のイベントの要求（段階 H4、§4・§6）。待っている要求は最大 EVENT_LIMIT 件。
const EVENT_LIMIT := 16
const EVENT_KEYS := ["seq", "name", "unit", "watcher", "skill", "origin", "tick"]
# 英字の ID → 日本語の名前（H1 の6つ・H2 の6つ・H3 の2つ・H4 の1つ）。Lua・データはどちらでも書ける。保存・内部は ID にそろえる。
const NAMES := {
	"fallen": "倒れた", "kill": "敵を倒した", "attacked": "攻撃を受けた", "hit": "攻撃を当てた",
	"summoned": "召喚した", "level_up": "レベルが上がった",
	"hp_below": "体力が○％を切った", "status_added": "状態が付いた", "status_removed": "状態が外れた",
	"area_enter": "区域に入った", "area_exit": "区域を出た", "touch": "触れた",
	"cast": "技を使った", "endured": "踏みとどまった",
	"event_done": "イベントが終わった",
}

var list: Array[Dictionary] = []
var seq := 0                           # 次に使う通し番号（戦闘の中で増えるだけ）
var used := {}                         # [unit, skill, entry_index] → 動いた回数（times のある常に効く合図だけ）
var queue: Array[Dictionary] = []      # 前の刻みから持ち越した出来事（順番どおり）
var _warned_full := false


# 日本語の名前か ID から ID を返す。知らなければ ""。
static func resolve(on: Variant) -> String:
	if not on is String:
		return ""
	var text: String = on
	if NAMES.has(text):
		return text
	for id: String in NAMES:
		if NAMES[id] == text:
			return id
	return ""


# 技の欄 hooks の検査（CombatSkill.valid から）。配列・各行の欄・名前の重なり・Lua 本文。passive は空を許さない。
static func valid_entries(value: Variant, allow_empty: bool, source_limit: int) -> bool:
	if not value is Array:
		return false
	var entries: Array = value
	if entries.size() > ENTRY_LIMIT or (entries.is_empty() and not allow_empty):
		return false
	var names := {}
	for entry: Variant in entries:
		if not entry is Dictionary:
			return false
		for key: Variant in entry:
			if not key is String or not (ENTRY_KEYS.has(key) or ALL_PARAM_KEYS.has(key)):
				return false
		var has_on: bool = entry.has("on")
		if has_on and resolve(entry.on).is_empty():
			return false
		if not has_on and not entry.has("name"):
			return false
		if entry_params(entry) == null:
			return false
		if entry.has("name"):
			var hook_name: Variant = entry.name
			if not hook_name is String or hook_name.is_empty() or hook_name.to_utf8_buffer().size() > NAME_BYTES \
					or names.has(hook_name):
				return false
			names[hook_name] = true
		var lua: Variant = entry.get("lua")
		if not lua is String or lua.strip_edges().is_empty() or lua.to_utf8_buffer().size() > source_limit:
			return false
		if entry.has("times") and not _whole(entry.times, 0, TIMES_MAX):
			return false
		if entry.has("seconds") and not ((entry.seconds is int or entry.seconds is float)
				and is_finite(float(entry.seconds)) and float(entry.seconds) >= 0.0 and float(entry.seconds) <= SECONDS_MAX):
			return false
	return true


# 技の欄の1行の条件の欄を整えた形（on を書いていない行は条件を持てない）。誤りなら null。
static func entry_params(entry: Dictionary) -> Variant:
	var raw := {}
	for key: String in ALL_PARAM_KEYS:
		if entry.has(key):
			raw[key] = entry[key]
	if not entry.has("on"):
		return null if not raw.is_empty() else {}
	return normalize_params(resolve(entry.on), raw)


static func _label(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.to_utf8_buffer().size() <= NAME_BYTES


# 合図 on の条件の欄 raw を整える（保存・照合用の正しい形）。誤りなら null。
#   hp_below：percent（1〜99、必須）。status_*：status（省略＝どれでも）。cast：skill（技の ID、省略＝どれでも）。area_*：area（必須）。
#   touch：distance（0〜20、既定 0.5）・相手の指定は to／origin／same_origin のどれか1つまで（side は to 以外と組める。
#   指定が1つも無ければ side の既定は "enemy"）。ほかの合図は欄を持てない。
static func normalize_params(on: String, raw: Variant) -> Variant:
	if not raw is Dictionary:
		return null
	var src: Dictionary = raw
	var allowed: Array = PARAM_KEYS.get(on, [])
	for key: Variant in src:
		if not key is String or not allowed.has(key):
			return null
	var out := {}
	match on:
		"cast":
			if src.has("skill"):
				if not _label(src.skill):
					return null
				out["skill"] = String(src.skill)
		"event_done":
			if src.has("event"):
				if not _label(src.event):
					return null
				out["event"] = String(src.event)
		"hp_below":
			if not src.has("percent") or not _whole(src.percent, 1, 99):
				return null
			out["percent"] = int(src.percent)
		"status_added", "status_removed":
			if src.has("status"):
				if not _label(src.status):
					return null
				out["status"] = String(src.status)
		"area_enter", "area_exit":
			if not src.has("area") or not _label(src.area):
				return null
			out["area"] = String(src.area)
		"touch":
			var distance: Variant = src.get("distance", TOUCH_DISTANCE_DEFAULT)
			if not (distance is int or distance is float) or not is_finite(float(distance)) or float(distance) < 0.0 \
					or float(distance) > TOUCH_DISTANCE_MAX:
				return null
			out["distance"] = float(distance)
			var picks := 0
			if src.has("to"):
				if not _whole(src.to, 0, 2000000000):
					return null
				out["to"] = int(src.to)
				picks += 1
			if src.has("origin"):
				if not _label(src.origin):
					return null
				out["origin"] = String(src.origin)
				picks += 1
			if src.has("same_origin"):
				if not src.same_origin is bool:
					return null
				if src.same_origin:
					out["same_origin"] = true
					picks += 1
			if picks > 1:
				return null
			if src.has("side"):
				if not src.side is String or not ["ally", "enemy", "both"].has(src.side) or out.has("to"):
					return null
				out["side"] = String(src.side)
			elif not out.has("to") and picks == 0:
				out["side"] = "enemy"
	return out


static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) \
		and float(value) >= low and float(value) <= high


# 型の hooks 欄の、名前が name の行の番号。無ければ -1。
static func entry_index(entries: Variant, hook_name: String) -> int:
	if not entries is Array or hook_name.is_empty():
		return -1
	for i in (entries as Array).size():
		var entry: Variant = entries[i]
		if entry is Dictionary and String(entry.get("name", "")) == hook_name:
			return i
	return -1


func is_empty() -> bool:
	return list.is_empty()


# 保存・早い抜けの判断：見張りも使った回数も持ち越しも無い。
func is_idle() -> bool:
	return list.is_empty() and used.is_empty() and queue.is_empty()


# (unit, skill, name) の見張りの位置。無ければ -1。
func find(unit: int, skill: String, hook_name: String) -> int:
	for i in list.size():
		var row: Dictionary = list[i]
		if int(row.unit) == unit and String(row.name) == hook_name and String(row.skill) == skill:
			return i
	return -1


func find_seq(row_seq: int) -> int:
	for i in list.size():
		if int(list[i].seq) == row_seq:
			return i
	return -1


# 見張りを付ける（同じ (unit, skill, name) は上書きし、通し番号も新しくする）。上限で付けられなければ false（1戦闘1回警告）。
func put(unit: int, on: String, hook_name: String, skill: String, source: int, times: int, until: int,
		params := {}) -> bool:
	var index := find(unit, skill, hook_name)
	if index >= 0:
		list.remove_at(index)
	elif list.size() >= LIMIT:
		if not _warned_full:
			_warned_full = true
			push_warning("合図の見張りは1戦闘で同時に%d件までです。超えた分は付けません。" % LIMIT)
		return false
	list.append({"unit": unit, "on": on, "name": hook_name, "skill": skill, "source": source, "params": params.duplicate(),
		"times_left": times, "until": until, "seq": seq})
	seq += 1
	return true


# この技の (unit, name) の見張りを外す。外したら true。
func remove(unit: int, skill: String, hook_name: String) -> bool:
	var index := find(unit, skill, hook_name)
	if index < 0:
		return false
	list.remove_at(index)
	return true


# unit を見張る登録を全部外す（倒れた人の fallen の後）。
func remove_unit(unit: int) -> void:
	var kept: Array[Dictionary] = []
	for row: Dictionary in list:
		if int(row.unit) != unit:
			kept.append(row)
	list = kept


# いま見張りのある合図の ID の集合。
func watched_ons() -> Dictionary:
	var result := {}
	for row: Dictionary in list:
		result[String(row.on)] = true
	return result


# 戻る・新しい戦闘：持ち越しだけ捨てる（見張りと回数は残す）。
func clear_carry() -> void:
	queue.clear()


func reset() -> void:
	list.clear()
	seq = 0
	used.clear()
	queue.clear()
	_warned_full = false


# 途中保存に書く見張りの一覧（seq の順）。
func checkpoint_rows() -> Array:
	var rows: Array = []
	for row: Dictionary in list:
		rows.append(row.duplicate(true))
	return rows


# 使った回数 [[unit, skill, index, used], ...]（番号の順）。
func checkpoint_used() -> Array:
	var rows: Array = []
	for key: Array in used:
		rows.append([int(key[0]), String(key[1]), int(key[2]), int(used[key])])
	rows.sort_custom(_used_before)
	return rows


static func _used_before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return String(a[1]) < String(b[1])
	return a[2] < b[2]


func checkpoint_queue() -> Array:
	var rows: Array = []
	for row: Dictionary in queue:
		rows.append(row.duplicate(true))
	return rows


# 途中保存の欄を確かめる。unit_count は保存の C++ の状態のユニット数、skills は今の戦闘の型 ID（type_ids）、
#   types は型の定義（hooks の欄を見る）。
static func checkpoint_valid(rows: Variant, next_seq: Variant, used_rows: Variant, queue_rows: Variant,
		unit_count: int, skills: Array, types: Array) -> bool:
	if not rows is Array or not next_seq is int or next_seq < 0 or next_seq > 2000000000 or rows.size() > LIMIT:
		return false
	if not used_rows is Array or not queue_rows is Array or queue_rows.size() > CARRY_LIMIT:
		return false
	var seen_seq := {}
	var seen_key := {}
	for row: Variant in rows:
		if not row is Dictionary or row.size() != ROW_KEYS.size():
			return false
		for key: String in ROW_KEYS:
			if not row.has(key):
				return false
		if not row.unit is int or not row.source is int or not row.times_left is int or not row.until is int \
				or not row.seq is int or not row.on is String or not row.name is String or not row.skill is String \
				or not row.params is Dictionary:
			return false
		if row.unit < 0 or row.unit >= unit_count or row.source < 0 or row.source >= unit_count:
			return false
		if not NAMES.has(row.on):
			return false
		var canonical: Variant = normalize_params(row.on, row.params)
		if canonical == null or canonical != row.params:
			return false
		var bytes: int = String(row.name).to_utf8_buffer().size()
		if bytes < 1 or bytes > NAME_BYTES:
			return false
		if not _has_entry(skills, types, row.skill, row.name):
			return false
		if row.times_left < 0 or row.times_left > TIMES_MAX or row.until < 0 or row.until > 2000000000:
			return false
		if row.seq < 0 or row.seq >= next_seq or seen_seq.has(row.seq):
			return false
		var key := [row.unit, row.skill, row.name]
		if seen_key.has(key):
			return false
		seen_seq[row.seq] = true
		seen_key[key] = true
	var seen_used := {}
	for row: Variant in used_rows:
		if not row is Array or row.size() != 4 or not row[0] is int or not row[1] is String or not row[2] is int \
				or not row[3] is int:
			return false
		if row[0] < 0 or row[0] >= unit_count or row[2] < 0 or row[2] >= ENTRY_LIMIT or row[3] < 1 or row[3] > TIMES_MAX:
			return false
		if not _has_used_index(skills, types, row[1], row[2]):
			return false
		var key := [row[0], row[1], row[2]]
		if seen_used.has(key):
			return false
		seen_used[key] = true
	for row: Variant in queue_rows:
		if not _valid_queue_row(row, unit_count, next_seq, skills, types):
			return false
	return true


static func _valid_queue_row(row: Variant, unit_count: int, next_seq: int, skills: Array, types: Array) -> bool:
	if not row is Dictionary or row.size() != QUEUE_KEYS.size():
		return false
	for key: String in QUEUE_KEYS:
		if not row.has(key):
			return false
	if not row.on is String or not NAMES.has(row.on) or not row.unit is int or not row.other is int \
			or not (row.amount is int or row.amount is float) or not is_finite(float(row.amount)) \
			or not (row.detail == null or row.detail is String) or not row.reg is Dictionary:
		return false
	if row.unit < 0 or row.unit >= unit_count or row.other < -1 or row.other >= unit_count:
		return false
	var reg: Dictionary = row.reg
	match reg.get("t"):
		"drop":
			return reg.size() == 1
		"watch":
			return reg.size() == 2 and reg.get("seq") is int and reg.seq >= 0 and reg.seq < next_seq
		"own":
			if reg.size() == 4 and reg.get("type") is int:
				# 戦闘中に付けた常に効く技の運び手の型（段階 S5b）。
				return reg.get("skill") is String and reg.get("index") is int \
					and _type_has_index(skills, types, reg.type, reg.skill, reg.index)
			return reg.size() == 3 and reg.get("skill") is String and reg.get("index") is int \
				and _has_index(skills, types, reg.skill, reg.index)
	return false


# skills の中の skill という型のどれかが、名前 hook_name の hooks の行を持つか。
static func _has_entry(skills: Array, types: Array, skill: String, hook_name: String) -> bool:
	for t in skills.size():
		if String(skills[t]) == skill and t < types.size() and entry_index(types[t].get("hooks"), hook_name) >= 0:
			return true
	return false


# 型 type_number が型ID skill で、index 行目の hooks を持つか。
static func _type_has_index(skills: Array, types: Array, type_number: int, skill: String, index: int) -> bool:
	if type_number < 0 or type_number >= skills.size() or type_number >= types.size() or String(skills[type_number]) != skill:
		return false
	var entries: Variant = types[type_number].get("hooks")
	return entries is Array and index >= 0 and index < (entries as Array).size()


# 使った回数の行の型ID。運び手の型（段階 S5b）は "型ID#型番号"。
static func _has_used_index(skills: Array, types: Array, skill: String, index: int) -> bool:
	var mark := skill.rfind("#")
	if mark > 0 and skill.substr(mark + 1).is_valid_int():
		return _type_has_index(skills, types, int(skill.substr(mark + 1)), skill.substr(0, mark), index)
	return _has_index(skills, types, skill, index)


static func _has_index(skills: Array, types: Array, skill: String, index: int) -> bool:
	for t in skills.size():
		if String(skills[t]) == skill and t < types.size():
			var entries: Variant = types[t].get("hooks")
			if entries is Array and index >= 0 and index < (entries as Array).size():
				return true
	return false


# 途中保存の battle_events（段階 H4 §6）を確かめる。rows は待っている要求の一覧、next_seq は次に使う通し番号、
#   unit_count は保存の C++ の状態のユニット数、skills は今の戦闘の型 ID。
static func events_valid(rows: Variant, next_seq: Variant, unit_count: int, skills: Array) -> bool:
	if not rows is Array or not next_seq is int or next_seq < 0 or next_seq > 2000000000 or rows.size() > EVENT_LIMIT:
		return false
	var seen := {}
	var last := -1
	for row: Variant in rows:
		if not row is Dictionary or row.size() != EVENT_KEYS.size():
			return false
		for key: String in EVENT_KEYS:
			if not row.has(key):
				return false
		if not row.seq is int or not row.unit is int or not row.watcher is int or not row.tick is int \
				or not row.name is String or not row.skill is String or not row.origin is String:
			return false
		if row.seq < 0 or row.seq >= next_seq or seen.has(row.seq) or row.seq <= last:
			return false
		if row.unit < 0 or row.unit >= unit_count or row.watcher < 0 or row.watcher >= unit_count or row.tick < 0:
			return false
		var bytes: int = String(row.name).to_utf8_buffer().size()
		if bytes < 1 or bytes > NAME_BYTES or String(row.origin).to_utf8_buffer().size() > 256:
			return false
		if not skills.has(row.skill):
			return false
		seen[row.seq] = true
		last = row.seq
	return true


# 途中保存から読み直す（checkpoint_valid を通った値だけ渡す）。見張りは seq の順に並べ直す。
func restore(rows: Array, next_seq: int, used_rows: Array, queue_rows: Array) -> void:
	reset()
	for row: Dictionary in rows:
		list.append({"unit": int(row.unit), "on": String(row.on), "name": String(row.name), "skill": String(row.skill),
			"source": int(row.source), "params": (row.params as Dictionary).duplicate(), "times_left": int(row.times_left), "until": int(row.until),
			"seq": int(row.seq)})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.seq) < int(b.seq))
	seq = next_seq
	for row: Array in used_rows:
		used[[int(row[0]), String(row[1]), int(row[2])]] = int(row[3])
	for row: Dictionary in queue_rows:
		queue.append(row.duplicate(true))
