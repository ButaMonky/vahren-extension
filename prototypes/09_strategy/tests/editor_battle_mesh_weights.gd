# 中央のピンに、2本の骨を指定した時も通常戦闘で同じ布の位置を使う。
extends "res://tests/editor_battle_mesh_pins.gd"


# 主骨を2倍動かし、副骨の固定点を50%混ぜる。元の四方向の画素検査で戦場の位置を比較する。
func _motion() -> Dictionary:
	var motion := super._motion()
	var center: Dictionary = motion.parts[0].mesh[4]
	center.blend = {"bone":"root", "weight":0.5}
	motion.clips.idle.tracks.pull.x[1][1] = CENTER_TRAVEL * 2.0
	return motion
