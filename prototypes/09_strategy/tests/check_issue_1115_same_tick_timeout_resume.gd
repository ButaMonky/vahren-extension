# 同刻の橋崩落・増援・会話待ちを、時間切れの戦果から章の再開まで照合する。
extends "res://tests/check_issue_1115_same_tick_resume.gd"


# 同じ台本で時間切れ専用の決着分岐を使う。
func _timeout_case() -> bool:
	return true
