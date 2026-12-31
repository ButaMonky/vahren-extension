# 同じ側の歩兵2部隊だけが敵への到達判定を共有する。区域、移動種、陣営、判断回の境界を確認。
extends SceneTree

const Siege := preload("res://scripts/siege_ai.gd")

class Field:
	extends RefCounted
	var reads := 0
	var connected := false
	var orders := []
	var squad_n := 5
	var squad_team := [0, 0, 0, 0, 1]
	var squad_alive := [1, 1, 1, 1, 1]
	var squad_leader := [0, 1, 2, 3, 4]
	var pos := [Vector2.ZERO, Vector2.ZERO, Vector2.RIGHT, Vector2.ZERO, Vector2.RIGHT]
	var alive := [1, 1, 1, 1, 1]
	var fly := [0, 0, 0, 0, 0]
	var utype := [0, 0, 0, 1, 0]
	var types := [{"move":"foot"}, {"move":"swim"}]
	var move_ids := ["swim"]
	var auto_teams := [true, true]
	var structures := {"list":[]}
	var scripted_squad_holds := {}
	var ai_scripts := {"moves":{}}
	var tick := 29
	var native:
		get: return self
	var map:
		get: return self

	# 水泳だけが最初から両岸へ行ける。
	func get_regions(mt: int) -> PackedInt32Array:
		return PackedInt32Array([0, 0 if connected or mt == 2 else 1])

	# 位置を区域に変換した回数を数える。
	func in_bounds(c: Vector2i) -> bool:
		reads += 1
		return c.x >= 0 and c.x < 2

	# 横2マスの地図。
	func idx(c: Vector2i) -> int:
		return c.x

	# 待機と解除の順序を記録。
	func order_move(q: int, _at: Vector2) -> void:
		orders.append(q)

	# 通行できるようになった時の解除。
	func release_squad(q: int) -> void:
		orders.append(-q - 1)

# 最初の判断では左岸の歩兵だけが待機し、次の判断で同じ順に解除する。
func _initialize() -> void:
	var field := Field.new()
	var siege := Siege.new()
	siege.sim = field
	siege.think()
	var ok := field.orders == [0, 1] and field.reads == 11
	print("区域照会 ",field.reads," 待機 ",field.orders)
	field.connected = true
	field.tick += 30
	siege.think()
	ok = ok and field.orders == [0, 1, -1, -2] and siege.plans.is_empty()
	print("解除後 ",field.orders," 合格 ",ok)
	quit(0 if ok else 1)
