# 同じ水路戦で戦闘中の手動撤退から章の再開までを確認する。
extends "res://tests/check_issue_1115_same_tick_resume.gd"


# 共通の会話と橋の台本を使い、決着を切り替える。
func _outcome() -> String:
	return "retreat"
