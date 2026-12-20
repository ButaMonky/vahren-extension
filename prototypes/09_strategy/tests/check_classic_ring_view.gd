# 固定半径の演出のみ術者の中央を回り、同じ系列の攻撃判定は従来の投影を保つ。
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")


func _initialize() -> void:
	var base := {"movetype":"circle", "damage":-3, "center":true, "homing":true, "range":100, "yorozu":"radius*40"}
	var chip := {"w":50, "h":46, "foot_x":20, "foot_y":39}
	var failures := 0
	for radius in [40.0, 60.0]:
		var part := base.duplicate()
		if radius == 60.0:
			part.circle_radius = radius
		var value := Looks.owner_ring_radius(part)
		if value != radius:
			failures += 1
		for degree in 360:
			var dir := Vector2.RIGHT.rotated(deg_to_rad(degree))
			var point := Looks.ring_center(Vector2(100, 80), chip, dir, value)
			if not point.is_equal_approx(Vector2(105, 64) + dir.rotated(PI / 4.0) * radius):
				failures += 1
	for change in [{"damage":1}, {"center":false}, {"homing":false}, {"movetype":"swing"},
			{"height":1}, {"ground":0}, {"time":20}, {"range":40}]:
		if Looks.owner_ring_radius(base.merged(change, true)) != 0.0:
			failures += 1
	print("ring_view failures=", failures)
	quit(int(failures > 0))
