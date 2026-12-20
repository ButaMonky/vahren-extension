extends SceneTree
## #2532 regression: no source assets and no renderer required.
const View := preload("res://scripts/battle_view.gd")

class NativeStub extends RefCounted:
	var shots := PackedFloat32Array()
	var ids := PackedInt32Array()
	var looks := PackedFloat32Array()
	func get_classic_shots() -> PackedFloat32Array: return shots
	func get_classic_shot_ids() -> PackedInt32Array: return ids
	func get_classic_shot_looks() -> PackedFloat32Array: return looks

class SimStub extends RefCounted:
	var tick := 0
	var map_switches := 0
	var pos := [Vector2.ZERO, Vector2.ZERO]
	var classic_hit_flashes: Array = []
	var support_icons: Array = []
	var native := NativeStub.new()
	var classic_part_looks: Array = []
	func rate() -> int: return 60

class Board extends RefCounted:
	var cull_rect := Rect2(0, 0, 400, 300)
	var sim := SimStub.new()
	var renderer:
		get: return self
	func ground_at(_x, _y) -> float: return 0.0
	func world(x, y, _z) -> Vector2: return Vector2(x, y)

var board := Board.new()
var layer := View.ClassicShotLayer.new()
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		failures += 1
		push_error("%s: got %s, expected %s" % [label, actual, expected])

# [ID, part, owner, width, height, alpha]
func step(tick: int, entries: Array, report_ids := true) -> void:
	var sim := board.sim
	sim.tick = tick
	sim.native.shots = PackedFloat32Array()
	sim.native.looks = PackedFloat32Array()
	sim.native.ids = PackedInt32Array()
	for row in entries:
		sim.native.shots.append_array(PackedFloat32Array([row[1], 140, 80, 1, 0, row[3], row[4], row[2]]))
		sim.native.looks.append_array(PackedFloat32Array([0, row[5], 0, 0]))
		if report_ids:
			sim.native.ids.append(row[0])
	layer.refresh()

func _run() -> void:
	layer.view = board
	layer._ready()
	var reverses := {"w": 0, "h": 0, "resize_w": 15, "resize_h": 15, "resize_reverse": 4}
	# 描画キャッシュではなく戦闘側の部品データを与え、初期化や切替後も正規経路で読む。
	var fields: Array = [reverses, {}, {"ground": true}, reverses,
		{"w": 12, "h": 192, "resize_h": -72},
		{"image": "@@", "w": 12, "h": 192, "resize_h": -72}]
	board.sim.classic_part_looks = fields
	check("authored shrink may collapse", layer.style_of(4).get("collapse_height"), 1)
	check("caster-size fallback is not a shrink", layer.style_of(5).get("collapse_height"), 0)
	check("ordinary missing dimensions retain fallback", layer.style_of(1).get("collapse_height"), 0)
	check("reversible zero requires a prior positive sample", layer.style_of(0).get("collapse_height"), 2)
	# Guards let us finish with an explicit failure on the unpatched version.
	if layer.get("_collapse_history") == null:
		check("missing collapse tracking", false, true)
		layer.free()
		quit(failures)
		return
	var zero := [7, 0, 0, 0, 0, 255]
	var positive := [7, 0, 0, 20, 20, 255]
	step(1, [zero])
	check("first zero retains fallback", layer._collapsed_rows, {})
	step(2, [positive])
	check("positive is visible", layer._collapsed_rows, {})
	step(3, [[11, 1, 0, 10, 10, 255], zero, [12, 2, 0, 10, 10, 255],
		[8, 0, 0, 0, 0, 255], [13, 1, 0, 0, 0, 0], [14, 1, 0, 0, 0, 255]])
	check("returned zero is the only suppressed row", layer._collapsed_rows, {1: true})
	check("normal pass preserves underlying draw order and alpha-zero rejection", layer._rows[0], [0, 1, 3, 5])
	check("ground pass remains independent", layer._rows[2], [2])
	step(4, [[9, 1, 0, 20, 30, 255]])
	check("only reversible live IDs are tracked", layer._collapse_history, {})
	step(5, [zero])
	check("ID reuse after disappearance retains fallback", layer._collapsed_rows, {})
	step(6, [positive])
	step(6, [zero])
	check("pause on same tick keeps existing snapshot", layer.shots[5], 20.0)
	board.sim.map_switches += 1
	step(6, [zero])
	check("same tick map change reads the replacement snapshot", layer.shots[5], 0.0)
	check("same ID in new map retains fallback", layer._collapsed_rows, {})
	check("same ID in new map has no positive history", layer._collapse_history, {})
	step(7, [positive])
	check("new map reads authored resize fields", layer._collapse_history, {7: Vector3i(0, 0, 3)})
	step(8, [[7, 3, 0, 0, 0, 255]])
	check("same ID, different source part", layer._collapsed_rows, {})
	step(9, [positive])
	step(10, [[7, 0, 1, 0, 0, 255]])
	check("same ID, different owner", layer._collapsed_rows, {})
	step(11, [positive])
	step(12, [zero], false)
	check("missing native IDs retains fallback", layer._collapsed_rows, {})
	check("missing native IDs clears history", layer._collapse_history, {})
	step(13, [positive])
	step(1, [zero])
	check("rewind clears history", layer._collapsed_rows, {})
	step(2, [positive])
	board.sim = SimStub.new()
	board.sim.classic_part_looks = fields
	step(3, [zero])
	check("new simulation clears history", layer._collapsed_rows, {})
	step(4, [positive])
	step(5, [zero])
	check("new simulation still honors its own resize fields", layer._collapsed_rows, {0: true})
	layer.free()
	print("#2532 collapse regression failures: ", failures)
	quit(failures)
