# RU光線の表示幅と、対象外・古いDLL・欠測時の既存動作を検査する。
extends SceneTree

const Sim = preload("res://scripts/battle_sim.gd")
const View = preload("res://scripts/battle_view.gd")
const REF := "hk_b_sakenomi#b_sakenomi_nt7"
const SIZE := Vector2(32, 300)

class ViewBoard:
	var sim := {"native": RefCounted.new()}

class WithVisualFrames extends RefCounted:
	var calls := 0
	func get_classic_visual_frames(_parts: PackedInt32Array) -> Dictionary:
		calls += 1
		return {7: 9, 8: -1, 9: "invalid"}

var seen := 0
var failures := 0

func _initialize() -> void:
	_run()

func _check(value: bool, label: String) -> void:
	seen += 1
	if not value:
		failures += 1
		print("FAIL: ", label)

func _part() -> Dictionary:
	return {"d360": true, "center": "end", "func": "missile", "damage": -3.0, "h": 300.0,
		"resize_interval": 3.0, "resize_w": 1.0, "resize_w_max": 6.0, "time": 16.0,
		"a": 220.0, "image": "res://fixture/laser_1.png", "far": true, "force_fire": true}

func _eligible(ref: String, part: Dictionary) -> bool:
	var gate := Callable(Sim, "_classic_ru_laser_render_eligible")
	return bool(gate.call(ref, part)) if gate.is_valid() else false

func _width(layer: Object, size: Vector2, activity: int) -> Vector2:
	var method := Callable(layer, "_ru_laser_render_size")
	if not method.is_valid():
		return size
	layer._decorative_queried = true
	layer._decorative_frames = {7: activity} if activity >= 0 else {}
	return method.call(7, size)

func _run() -> void:
	var raw := _part()
	var layer := View.ClassicShotLayer.new()
	_check(_eligible(REF, raw), "exact imported part activates")
	_check(not raw.has("w"), "raw fields remain untouched")
	for activity in range(20):
		var expect := Vector2(mini(6, floori(float(activity) / 3.0)), 300)
		var body := _width(layer, SIZE, activity)
		_check(body == expect, "original width at frame %d" % activity)
		_check((body.x == 0) == (activity < 3), "visibility at frame %d" % activity)
		_check(_width(layer, SIZE, activity) == body, "same tick sampling %d" % activity)
	_check(_width(layer, SIZE, -1) == SIZE, "missing activity keeps normal dimensions")
	for ref in ["user#b_sakenomi_nt7", "hk_b_sakenomi#b_sakenomi_nt7b", "hk_b_whip#b_whip_pr1",
			"hk_sp_abe#sp_abe", "#hk_b_sakenomi#b_sakenomi_nt7"]:
		_check(not _eligible(ref, raw), "other ref not opted in: " + ref)
	var mismatches := {"w": 0, "h": 301, "d360": 1, "center": true, "resize_interval": 2,
		"resize_w": 2, "resize_w_max": 7, "time": 17, "a": 200, "homing": 1, "wave": "on",
		"image": "res://fixture/not_laser_1.png", "func": "none", "height": 8, "ground": true, "damage": "not a number"}
	for field in mismatches:
		var tampered := _part()
		tampered[field] = mismatches[field]
		_check(not _eligible(REF, tampered), "raw mismatch " + field)
	var board := ViewBoard.new()
	layer.view = board
	layer._decorative_parts = PackedInt32Array([4])
	layer._decorative_queried = false
	layer._decorative_frames = {}
	_check(layer._ru_laser_render_size(7, SIZE) == SIZE, "old DLL keeps dimensions")
	var fake := WithVisualFrames.new()
	board.sim.native = fake
	layer._decorative_queried = false
	_check(layer._ru_laser_render_size(7, SIZE) == Vector2(3, 300), "sparse clock row")
	_check(layer._ru_laser_render_size(8, SIZE) == SIZE, "invalid clock row")
	_check(layer._ru_laser_render_size(9, SIZE) == SIZE, "malformed clock row")
	_check(layer._ru_laser_render_size(10, SIZE) == SIZE, "unlisted row")
	_check(layer._ru_laser_render_size(7, SIZE) == Vector2(3, 300) and fake.calls == 1, "same tick never re-queries")
	layer.free()
	print("2290 RU draw checks: %d/%d" % [seen - failures, seen])
	quit(0 if failures == 0 else 2)