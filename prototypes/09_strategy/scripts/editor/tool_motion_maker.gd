# PNG、2Dボーン、動きの編集画面を開く。
extends "res://scripts/editor/editor_tool.gd"


func _init() -> void:
	title = "ボーン・動き"


func uses_brush() -> bool:
	return false
