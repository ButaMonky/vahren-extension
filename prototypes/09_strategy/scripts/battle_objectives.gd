# 戦闘の勝ち条件（全滅・時間切れのほかに足せる条件）。拠点の戦闘設定に並べ、どれか1つが成立した時点で決着する。
# 形：[{"kind": "defeat", "person": "人材ID" または "mark": "目印の名前", "winner": "attack" か "defend"}]
#   kind は今は defeat（倒す）だけ。person は出撃した人材の本人、mark は戦場データの部隊に付けた「目印」。
#   winner はその相手が倒れたとき勝つ側。負け条件は、守る相手を倒されたら相手側の勝ち、として同じ形で書く。
extends RefCounted

const BASE_FIELD := "battle_objectives"
const RULE_FIELD := "objectives"
const SIDES := ["attack", "defend"]
const MAX_ENTRIES := 16


static func valid_entry(value: Variant) -> bool:
	if not value is Dictionary or value.get("kind") != "defeat" or not String(value.get("winner", "")) in SIDES:
		return false
	var person: Variant = value.get("person")
	var mark: Variant = value.get("mark")
	if (person == null) == (mark == null):
		return false   # 人材か目印のどちらか1つだけ
	var target: Variant = person if person != null else mark
	return target is String and not target.strip_edges().is_empty()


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
