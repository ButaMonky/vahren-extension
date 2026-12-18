# 動き方の型（move_style、#1813）の表。部隊・兵がどう敵へ向かうかの「行動の決まり」をまとめて切り替える。
#   ・"ex"：今の動き（既定）。部隊は隊長の行き先へ隊形のまま進み、隊長は技の射程に敵が入ると止まる。
#     兵は自分の近く（rules の engage_radius）の敵だけを狙う。
#   ・"classic"：原作の動き（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22、静的解析だけで実機の照合はまだ）。
#     兵は戦場全体でいちばん近い敵を狙い、部隊は隊形のまま狙った敵の所へ進む。着いた所で近接の兵は自分で敵を追い、
#     射撃の兵は近づかれると下がる。隊長も特別扱いしない（部隊の中心になるだけ）。
# 書ける所（強い順）：戦闘の設定の部隊の欄 squads[].move_style ＞ 隊長の兵種の欄 move_style ＞ 戦闘の設定の move_style ＞ "ex"。
# 型を足すとき：この表に1行（番号は C++ の enum MoveStyle と同じ）、C++ の battle_core.h の enum に1つ、
#   battle_core.cpp の Battle::move_by_style（と部隊の Battle::update_squad の切り替え）に1つ足す。
extends RefCounted

const FIELD := "move_style"
const KEEP_FORM := "keep_form"
const DEFAULT := "ex"
# 名前 → 番号・画面に出す名前・短い説明。番号は C++ の MoveStyle と同じにする。
const STYLES := {
	"ex": {"number": 0, "label": "今の動き（Ex）",
		"description": "隊長の行き先へ隊形のまま進む。隊長は技の射程で止まり、兵は近くの敵だけを狙う。"},
	"classic": {"number": 1, "label": "原作の動き",
		"description": "戦場でいちばん近い敵を狙い、部隊ごと進む。近接の兵は着いた所で敵を追い、射撃の兵は近づかれると下がる。"},
}


static func ids() -> Array:
	return STYLES.keys()


# 名前 → 番号。知らない名前・文字でない値は −1。
static func number(value: Variant) -> int:
	if value is String and STYLES.has(value):
		return int(STYLES[value].number)
	return -1


static func label(value: Variant) -> String:
	return String(STYLES[value].label) if value is String and STYLES.has(value) else ""


# 欄の値の問題（無ければ空）。書いていない（null）は問題なし。where は「戦闘の設定」などの場所の説明。
static func value_problem(value: Variant, where: String) -> String:
	if value == null or number(value) >= 0:
		return ""
	return "%sの動き方（move_style）「%s」は使えません。使える名前：%s" % [where, str(value), ", ".join(ids())]


# 戦闘の設定（stage）の move_style と、部隊ごとの move_style の問題を並べる。unit_defs は兵種の表（兵種の欄も調べる）。
static func stage_problems(stage: Dictionary, unit_defs: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var problem := value_problem(stage.get(FIELD), "戦闘の設定")
	if not problem.is_empty():
		out.append(problem)
	var squads: Variant = stage.get("squads", [])
	if squads is Array:
		for i in squads.size():
			if squads[i] is Dictionary:
				problem = value_problem(squads[i].get(FIELD), "%d 番目の部隊" % (i + 1))
				if not problem.is_empty():
					out.append(problem)
	for id: Variant in unit_defs:
		if unit_defs[id] is Dictionary:
			problem = unit_problem(str(id), unit_defs[id])
			if not problem.is_empty():
				out.append(problem)
	return out


static func unit_problem(id: String, definition: Dictionary) -> String:
	return value_problem(definition.get(FIELD), "兵種「%s」" % id)


# 部隊の型を決める：部隊の欄 > 隊長の兵種の欄 > 戦闘の欄 > "ex"。いちばん強い所に書いた名前が知らない名前なら "ex"
#   （問題は stage_problems で別に出す）。
static func resolve(squad_row: Dictionary, leader_def: Dictionary, stage: Dictionary) -> int:
	for value: Variant in [squad_row.get(FIELD), leader_def.get(FIELD), stage.get(FIELD)]:
		if value != null:
			return maxi(number(value), int(STYLES[DEFAULT].number))
	return int(STYLES[DEFAULT].number)


# 隊列を保つ（keep_form、§22.5）：部隊の欄 > 隊長の兵種の欄 > 戦闘の欄。真偽か数（0 でなければ真）で書く。既定は切。
#   入りの部隊は 100 コマ（原作の 1 秒のコマの数 vt.frames_per_sec で秒に直す。迫真戦記は 25 なので 4 秒）ごとに、半分以上の兵が隊長の近くにいなければ、隊長が待って隊列を組み直す。classic だけが使う。
static func keep_form(squad_row: Dictionary, leader_def: Dictionary, stage: Dictionary) -> bool:
	for value: Variant in [squad_row.get(KEEP_FORM), leader_def.get(KEEP_FORM), stage.get(KEEP_FORM)]:
		if value is bool:
			return value
		if value is int or value is float:
			return float(value) != 0.0
	return false
