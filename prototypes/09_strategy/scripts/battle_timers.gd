# 巻き戻しでも消えない時限の印の係（#1468 段階B、仕様 docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.3・§3）。
#   技の Lua の timer_set / timer_set_after で、ユニットに「この C++ の刻みになったら、その技の印の Lua を動かす」予約を付ける。
#   時刻は C++ の刻み（sim.native_tick。巻き戻しで戻る時計）。印の表そのものは巻き戻しで戻らない。
#   途中保存（版8）には入れる。C++ のチェックポイントには入れない。
#   1件の中身：{"unit", "name", "at", "source", "skill", "type", "seq"}。list は seq の小さい順（付け直すと末尾へ）。
#   type は印を付けた Lua の技の型番号、skill はその型ID（type_ids[type]）。人材の技（leader_skill）の型は
#   元の兵種と同じIDで別の番号に登録されるため、印の Lua は型番号 type で引く（#1489）。
extends RefCounted

const LIMIT := 256          # 1戦闘で同時に持てる印の数
const FIRE_LIMIT := 64      # 1刻みで動かす印の Lua の数（残りは次の刻みへ）
const NAME_BYTES := 64      # 印の名前の上限（バイト）
const ROW_KEYS := ["unit", "name", "at", "source", "skill", "type", "seq"]
# 版8の初めの保存の行（type が無い）。読み込みでは type_ids.find(skill) で補う（#1489 の互換）。
const OLD_ROW_KEYS := ["unit", "name", "at", "source", "skill", "seq"]

var list: Array[Dictionary] = []
var seq := 0                # 次に使う通し番号（戦闘の中で増えるだけ）
var _warned_full := false


func is_empty() -> bool:
	return list.is_empty()


func size() -> int:
	return list.size()


# (unit, name) の印の位置。無ければ -1。
func find(unit: int, timer_name: String) -> int:
	for i in list.size():
		if int(list[i].unit) == unit and String(list[i].name) == timer_name:
			return i
	return -1


# 印を付ける（同じ (unit, name) は上書きし、通し番号も新しくする）。上限で付けられなければ false（1戦闘1回だけ警告）。
#   skill は技の型ID、type はその型番号（印の Lua を引く。type_ids[type] == skill）。
func put(unit: int, timer_name: String, at: int, source: int, skill: String, type: int) -> bool:
	var index := find(unit, timer_name)
	if index >= 0:
		list.remove_at(index)
	elif list.size() >= LIMIT:
		if not _warned_full:
			_warned_full = true
			push_warning("時限の印は1戦闘で同時に%d件までです。超えた印は付けません。" % LIMIT)
		return false
	list.append({"unit": unit, "name": timer_name, "at": at, "source": source, "skill": skill, "type": type,
		"seq": seq})
	seq += 1
	return true


# 印を外す（無ければ何もしない）。
func remove(unit: int, timer_name: String) -> void:
	var index := find(unit, timer_name)
	if index >= 0:
		list.remove_at(index)


# 残りの刻み数（0 以上）。無ければ null。
func left(unit: int, timer_name: String, now: int) -> Variant:
	var index := find(unit, timer_name)
	if index < 0:
		return null
	return maxi(0, int(list[index].at) - now)


# 時刻が来た印（at <= now）のうち、at の小さい順・同じなら seq の小さい順の先頭を外して返す。無ければ {}。
func pop_due(now: int) -> Dictionary:
	var best := -1
	for i in list.size():
		var row: Dictionary = list[i]
		if int(row.at) > now:
			continue
		if best < 0 or int(row.at) < int(list[best].at) \
				or (int(row.at) == int(list[best].at) and int(row.seq) < int(list[best].seq)):
			best = i
	if best < 0:
		return {}
	var due: Dictionary = list[best]
	list.remove_at(best)
	return due


# 途中保存に書く印の一覧（seq の順）。
func checkpoint_rows() -> Array:
	var rows: Array = []
	for row: Dictionary in list:
		rows.append(row.duplicate())
	return rows


# 途中保存の印の欄を確かめる。unit_count・now は保存の C++ の状態のユニット数と刻み、skills は今の戦闘の型ID（type_ids）。
#   type のある行は 0 <= type < 型の数 かつ skills[type] == skill。type の無い行（版8の初め）は skill が型にあれば読める。
static func checkpoint_valid(rows: Variant, next_seq: Variant, unit_count: int, now: int, skills: Array) -> bool:
	if not rows is Array or not next_seq is int or next_seq < 0 or next_seq > 2000000000 or rows.size() > LIMIT:
		return false
	var seen_seq := {}
	var seen_key := {}
	for row: Variant in rows:
		if not row is Dictionary:
			return false
		var keys: Array = ROW_KEYS if row.has("type") else OLD_ROW_KEYS
		if row.size() != keys.size():
			return false
		for key: String in keys:
			if not row.has(key):
				return false
		if not row.unit is int or not row.source is int or not row.at is int or not row.seq is int \
				or not row.name is String or not row.skill is String:
			return false
		if row.unit < 0 or row.unit >= unit_count or row.source < 0 or row.source >= unit_count:
			return false
		var bytes: int = String(row.name).to_utf8_buffer().size()
		if bytes < 1 or bytes > NAME_BYTES:
			return false
		# at <= now も許す（1刻み64件の打ち切りで過ぎた印や、勝敗の刻みの印が残るため。次の刻みで pop_due が拾う）。
		if row.at < 1 or row.at > 2000000000:
			return false
		if not skills.has(row.skill):
			return false
		if row.has("type") and (not row.type is int or row.type < 0 or row.type >= skills.size()
				or String(skills[row.type]) != String(row.skill)):
			return false
		if row.seq < 0 or row.seq >= next_seq or seen_seq.has(row.seq):
			return false
		var key := [row.unit, row.name]
		if seen_key.has(key):
			return false
		seen_seq[row.seq] = true
		seen_key[key] = true
	return true


# 途中保存から読み直す（checkpoint_valid を通った値だけ渡す）。seq の順に並べ直す。
#   type の無い行（版8の初め）は skills（今の戦闘の type_ids）から skill の最初の番号で補う。
func restore(rows: Array, next_seq: int, skills: Array = []) -> void:
	list.clear()
	for row: Dictionary in rows:
		var type: int = int(row.type) if row.has("type") else skills.find(String(row.skill))
		list.append({"unit": int(row.unit), "name": String(row.name), "at": int(row.at), "source": int(row.source),
			"skill": String(row.skill), "type": type, "seq": int(row.seq)})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.seq) < int(b.seq))
	seq = next_seq
