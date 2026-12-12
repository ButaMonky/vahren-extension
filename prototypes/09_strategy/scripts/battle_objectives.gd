# 戦闘の勝ち条件（全滅・時間切れのほかに足せる条件）。拠点の戦闘設定に並べ、どれかが成立した時点で決着する。
# 形（docs/codex/tasks/BATTLE-OBJECTIVES-2.md §1）：
#   {"kind": "defeat",  "person": "人材ID" または "mark": "目印の名前", "winner": ...}  倒す
#   {"kind": "destroy", "object": "物の名前", "winner": ...}                            物を壊す
#   {"kind": "take",    "object": "物の名前" または "point": "地点", "seconds": 0〜3600, "range": 0〜8, "winner": ...}  取る
#   {"kind": "hold",    "area": "区域", "seconds": 1〜3600, "winner": ...}               区域を占領する
#   winner は "attack" か "defend"。take・hold は winner 側がそこを取ったら winner 側の勝ち。
#   負け条件は「相手側の勝ち」として同じ形で書く。物の名前は地図の物の「イベントで使う名前」（event_name）。
extends RefCounted

const BASE_FIELD := "battle_objectives"
const RULE_FIELD := "objectives"
const SIDES := ["attack", "defend"]
const MAX_ENTRIES := 16
const MAX_SECONDS := 3600
const MAX_RANGE := 8
# 種類ごとの対象の欄（どれか1つだけ必須）と、ほかに書ける欄。
const TARGETS := {"defeat": ["person", "mark"], "destroy": ["object"], "take": ["object", "point"], "hold": ["area"]}
const ALL_TARGETS := ["person", "mark", "object", "point", "area"]


static func valid_entry(value: Variant) -> bool:
	if not value is Dictionary or not TARGETS.has(value.get("kind")) or not String(value.get("winner", "")) in SIDES:
		return false
	var kind: String = value.kind
	var allowed: Array = TARGETS[kind]
	var target: Variant = null
	for key: String in ALL_TARGETS:
		if not value.has(key):
			continue
		if not key in allowed or target != null:
			return false   # 種類に合わない欄、または対象が2つ
		target = value[key]
	if not target is String or target.strip_edges().is_empty():
		return false
	match kind:
		"take":
			return (not value.has("seconds") or _whole(value.seconds, 0, MAX_SECONDS)) \
				and (not value.has("range") or _whole(value.range, 0, MAX_RANGE))
		"hold":
			return value.has("seconds") and _whole(value.seconds, 1, MAX_SECONDS) and not value.has("range")
	return not value.has("seconds") and not value.has("range")


static func _whole(value: Variant, low: int, high: int) -> bool:
	if value is int:
		return value >= low and value <= high
	return value is float and floorf(value) == value and value >= low and value <= high


# 秒数・範囲の既定（take は 0 秒・1 マス）。
static func seconds_of(entry: Dictionary) -> int:
	return int(entry.get("seconds", 0))


static func range_of(entry: Dictionary) -> int:
	return int(entry.get("range", 1))


# 保存・出撃前に使う。空の一覧は有効（条件なし）。
static func valid(value: Variant) -> bool:
	if not value is Array or value.size() > MAX_ENTRIES:
		return false
	return value.all(func(entry: Variant) -> bool: return valid_entry(entry))


# 戦闘に渡す前に、使える条件だけにする。
static func clean(value: Variant) -> Array:
	var result: Array = []
	if value is Array:
		for entry: Variant in value:
			if valid_entry(entry) and result.size() < MAX_ENTRIES:
				result.append(entry.duplicate(true))
	return result


# #1350：戦略の通常出撃（strategy_battle.gd の build_stage）で戦場に出る部隊が持つ目印の名前。
# 部隊は人材から作り、今は目印（squad の mark）を付けないので空。作品の検査が「目印の部隊を倒す」と照合する。
# 目印を通常出撃へ受け渡すようにしたら、ここも同じ名前を返すようにする。
static func sortie_marks(_base: Dictionary) -> Dictionary:
	return {}
