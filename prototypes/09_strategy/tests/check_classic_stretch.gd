# 静止した伸縮演出の長さを、向きごとに戦場と同じ比率で画面に写す。
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")
const View := preload("res://scripts/battle_view.gd")


# 画面の原点や段差による平行移動は、支点からの差に含めない。
class Board:
	func world(x: float, y: float, h: float) -> Vector2:
		return Vector2((x - y) * 16.0 + 240.0, (x + y) * 8.0 - h + 60.0)


func _initialize() -> void:
	var part := {"damage": -3, "center": "end", "homing": true, "d360": true, "resize_h": 100}
	var layer := View.ClassicShotLayer.new()
	layer.view = Board.new()
	var failures := 0
	for edit: Dictionary in [{}, {"resize_h": -40}, {"resize_h": 0, "resize_y": 30, "homing": "on"},
			{"resize_h": 0, "w": 2, "h": 400}]:
		if not Looks.style(part.merged(edit, true)).stretch_from_owner:
			push_error("伸縮する演出の選択に失敗 %s" % edit)
			failures += 1
	for edit: Dictionary in [{"damage": 0}, {"homing": "fix"}, {"homing": "hold"}, {"homing": false},
			{"speed": 0.25}, {"resize_h": 0}, {"d360": false}, {"rotate": 1}, {"center": true},
			{"resize_h": 0, "w": 64, "h": 64}]:
		if Looks.style(part.merged(edit, true)).stretch_from_owner:
			push_error("通常の画像まで支点を変更 %s" % edit)
			failures += 1
	for i in 8:
		var direction := Vector2.RIGHT.rotated(i * PI / 4.0)
		for length_px in [0, 40, 100, 200, 400]:
			var span: Vector2 = layer._stretch_vector(direction, length_px)
			var end := direction * float(length_px) / 32.0
			var expected := Vector2((end.x - end.y) * 16, (end.x + end.y) * 8)
			if span.distance_to(expected) > 0.001:
				push_error("伸縮の画面上の長さが不一致 %s / %s" % [span, expected])
				failures += 1
	layer.free()
	print("check_classic_stretch: 54件中、失敗 %d" % failures)
	quit(1 if failures else 0)
