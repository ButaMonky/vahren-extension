extends SceneTree
## #2178 A7: 実素材なしで顔の優先順、退場表示の境界を確認する。
const View = preload("res://scripts/battle_view.gd")
class FakeSim:
	var rules: Dictionary = {}
	var n := 2
	var alive := PackedInt32Array([1, 1])
	var hp := PackedFloat32Array([12.0, 18.0])
class FakeView extends Node2D:
	var sim := FakeSim.new()
	func foot_of(_unit: int) -> Vector2:
		return Vector2(120, 80)

var checked := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, label: String) -> void:
	checked += 1
	if not value:
		failed += 1
		printerr("FAIL #2178 A7: ", label)

func _load_cached(layer: View.LineLayer, path: String) -> ImageTexture:
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	var out := ImageTexture.create_from_image(image)
	layer._faces[path] = out
	return out

func _face(layer: View.LineLayer, key: String) -> Variant:
	layer.windows.clear()
	layer.add(0, "test", key, 50)
	return layer.windows[0].face

func _run() -> void:
	var view := FakeView.new()
	var layer := View.LineLayer.new()
	root.add_child(view)
	view.add_child(layer)
	layer.view = view
	var good := _load_cached(layer, "synthetic-real")
	var fallback := _load_cached(layer, "synthetic-fallback")
	layer._faces["synthetic-invalid"] = null
	_check(_face(layer, "synthetic-real") == good, "explicit existing portrait")
	_check(_face(layer, "") == null, "absent fallback leaves face blank")
	view.sim.rules["classic_line_face_fallback"] = "synthetic-fallback"
	_check(_face(layer, "synthetic-real") == good, "valid face survives fallback")
	_check(_face(layer, "") == fallback, "blank face obtains fallback")
	_check(_face(layer, "synthetic-invalid") == fallback, "failed face obtains fallback")
	for disabled: Variant in [false, true, 1, "", "synthetic-invalid", null]:
		view.sim.rules["classic_line_face_fallback"] = disabled
		_check(_face(layer, "") == null, "invalid fallback remains blank: " + str(disabled))
		_check(_face(layer, "synthetic-real") == good, "invalid fallback does not remove valid face")
	for disabled: Variant in [false, "true", 1, null]:
		view.sim.rules["classic_line_death_outro"] = disabled
		view.sim.alive[0] = 0
		_check(not layer._classic_death_outro(0), "non-bool or false does not enable outro")
	view.sim.rules["classic_line_death_outro"] = true
	view.sim.alive[0] = 1
	_check(not layer._classic_death_outro(0), "alive (including retreat order) does not use death outro")
	_check(not layer._classic_death_outro(-1), "invalid unit outside classic outro")
	_face(layer, "synthetic-real")
	layer.advance(82.0 / 60.0)
	_check(layer.windows.size() == 1 and is_same(layer.windows[0].get("classic_outro_expired"), true),
		"old window completes visible lifetime before death")
	view.sim.alive[0] = 0
	_check(not layer._classic_death_outro(0), "dismissed with positive HP is not dead")
	view.sim.hp[0] = 0.0
	layer.advance(1.0 / 60.0)
	_check(is_same(layer.windows[0].get("classic_outro_expired"), true), "old window cannot reappear")
	# 別の生存者と、同じ話者の終了済み台詞がある状態で通常の置換を通す。
	layer.add(1, "other living speaker", "synthetic-real", 50)
	layer.add(0, "new death line", "", 50)
	_check(layer.windows.size() == 2 and layer.windows[0].unit == 1 and layer.windows[1].unit == 0,
		"new death line replaces its old window without removing another speaker")
	_check(layer.windows[1].text == "new death line" and layer.windows[1].age == 0.0
		and not layer.windows[1].has("classic_outro_expired"), "new window does not inherit expiry")
	_check(layer._classic_death_outro(0) and not layer._classic_death_outro(1),
		"dead speaker only uses classic outro")
	layer.advance(97.0 / 60.0)
	_check(layer.windows.size() == 2 and is_same(layer.windows[0].get("classic_outro_expired"), true)
		and not layer.windows[1].has("classic_outro_expired"), "new death line remains while living line ends normally")
	layer.advance(1.0 / 60.0)
	_check(layer.windows.is_empty(), "same stored lifetime ends on 98")
	print("#2178 A7: ", checked - failed, "/", checked)
	view.free()
	quit(0 if failed == 0 else 1)
