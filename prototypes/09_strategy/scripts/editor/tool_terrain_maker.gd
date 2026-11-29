# 地形の定義を編集するタブ。地図のマスには描き込まない。
extends "res://scripts/editor/editor_tool.gd"

func _init() -> void:
	title = "地形を作る"

func uses_brush() -> bool:
	return false
