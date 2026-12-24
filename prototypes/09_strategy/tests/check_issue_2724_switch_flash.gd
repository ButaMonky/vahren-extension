# #2724 戦闘内の地図切替と同じ更新で当たった命中の光（原作式の技の flash）が、切替で作り直した表示の最初の描画で消えない。
#   ・切替の直後に作り直した表示：新しい地図の命中（地図の世代が今と同じ）は1回だけ出す。前の地図の命中は出さない。
#   ・切替の無い普通の更新・切替の1つ後の更新は今までどおり出す。巻き戻しでは出さない。
#   画面の部品だけを使い、素材と描画は使わない（計算の代わりに小さな見本の sim を渡す）。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2724_switch_flash.gd
extends SceneTree

const View := preload("res://scripts/battle_view.gd")


class NativeStub extends RefCounted:
	func get_classic_shots() -> PackedFloat32Array: return PackedFloat32Array()
	func get_classic_shot_ids() -> PackedInt32Array: return PackedInt32Array()
	func get_classic_shot_looks() -> PackedFloat32Array: return PackedFloat32Array()


class SimStub extends RefCounted:
	var tick := 0
	var map_switches := 0
	var pos := [Vector2(3, 3), Vector2(5, 5)]
	var alive := [1, 1]
	var classic_hit_flashes: Array = []
	var support_icons: Array = []
	var native := NativeStub.new()
	var classic_part_looks: Array = [{"flash": 2}]
	var classic_drop_landing_parts := {}
	var classic_devour_flash_parts := {}
	func rate() -> int: return 30


class Board extends RefCounted:
	var cull_rect := Rect2(-100, -100, 400, 300)
	var sim := SimStub.new()
	var renderer:
		get: return self
	func ground_at(_x, _y) -> float: return 0.0
	func world(x, y, _z) -> Vector2: return Vector2(x, y)


var passed := 0
var failed := 0
var board := Board.new()
var layers: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)


func _layer() -> Object:
	var layer = View.ClassicShotLayer.new()
	layer.view = board
	layers.append(layer)
	return layer


func _run() -> void:
	var sim := board.sim
	# 切替なし：t10 で作り、t11 の命中を出す。
	var plain = _layer()
	sim.tick = 10
	plain.refresh()
	sim.tick = 11
	sim.classic_hit_flashes = [[0, 0, 0]]
	plain.refresh()
	_check(plain.flashes.size() == 1, "切替なしの命中は出る")
	# 切替が t12、同じ t12 に新しい地図で命中。前の地図の命中（世代0）も残っている。表示は切替で作り直す。
	sim.tick = 12
	sim.map_switches = 1
	sim.classic_hit_flashes = [[1, 0, 0], [0, 0, 1]]
	var fresh = _layer()
	fresh.refresh()
	_check(fresh.flashes.size() == 1, "切替と同じ更新の新しい地図の命中は最初の描画で1回出る（%d）" % fresh.flashes.size())
	_check(fresh.flashes.size() == 1 and fresh.flashes[0].pos == sim.pos[0], "前の地図の命中は出さない")
	_check(sim.classic_hit_flashes.is_empty(), "出した命中は消費する")
	# 次の更新：同じ命中を二重に出さず、新しい命中は出す。
	sim.tick = 13
	fresh.refresh()
	_check(fresh.flashes.size() == 1, "次の更新で二重に出さない")
	sim.tick = 14
	sim.classic_hit_flashes = [[1, 0, 1]]
	fresh.refresh()
	_check(fresh.flashes.size() == 2, "切替の次の更新の命中は出る")
	# 前の地図の命中だけが残ったまま作り直した表示は何も出さない。
	sim.tick = 20
	sim.map_switches = 2
	sim.classic_hit_flashes = [[0, 0, 1]]
	var old_only = _layer()
	old_only.refresh()
	_check(old_only.flashes.is_empty(), "前の地図の命中だけなら出さない")
	# 巻き戻し（刻みが戻る）では出さない。
	sim.tick = 15
	sim.classic_hit_flashes = [[0, 0, 2]]
	old_only.refresh()
	_check(old_only.flashes.is_empty(), "巻き戻しでは出さない")
	# 開戦の最初の描画（切替前）も今までどおり出さない。
	sim.map_switches = 0
	sim.tick = 0
	sim.classic_hit_flashes = [[0, 0, 0]]
	var start = _layer()
	start.refresh()
	_check(start.flashes.is_empty(), "開戦の最初の描画では出さない")
	for layer in layers:
		layer.free()
	print("check_issue_2724_switch_flash: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
