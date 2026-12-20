# Devourの命中光が対象ごとに最新8件だけ残ることを、素材なしで確認する。
# 別対象・通常光の順序、死亡とID再利用も対象に含める。
extends SceneTree
const View := preload("res://scripts/battle_view.gd")
class SimStub:
	var pos := PackedVector2Array([Vector2(1, 2), Vector2(3, 4)])
	var alive := PackedByteArray([1, 1])

var layer := View.ClassicShotLayer.new()
var fail := 0
var checks := 0

func _initialize() -> void:
	call_deferred("check")

func feed(serial: int, target := -1) -> void:
	var record := {"serial": serial}
	if target >= 0:
		record["attached_unit"] = target
	if layer.has_method("_append_hit_flash"):
		layer.call("_append_hit_flash", record)
	else:
		layer.flashes.append(record) # 修正前の追加経路を対照にする。

func eq(name: String, seen: Variant, expected: Variant) -> void:
	checks += 1
	if seen != expected:
		fail += 1
		print("FAIL ", name, " got=", seen, " expected=", expected)

func serials() -> Array:
	return layer.flashes.map(func(entry: Dictionary): return entry.serial)

func check() -> void:
	for i in range(7):
		feed(i, 0)
	eq("exact-seven", serials(), range(7))
	feed(100, 1)
	feed(101)
	feed(7, 0)
	eq("exact-eight-with-other-target-and-ordinary", serials(), [0,1,2,3,4,5,6,100,101,7])
	feed(8, 0)
	eq("ninth-evicts-only-oldest", serials(), [1,2,3,4,5,6,100,101,7,8])
	feed(9, 0)
	eq("tenth-keeps-order", serials(), [2,3,4,5,6,100,101,7,8,9])
	for i in range(102, 110):
		feed(i, 1)
	eq("second-target-has-its-own-eight", serials(), [2,3,4,5,6,101,7,8,9,102,103,104,105,106,107,108,109])
	for i in range(200, 211):
		feed(i)
	eq("ordinary-flashes-remain-unlimited", layer.flashes.filter(func(entry: Dictionary): return not entry.has("attached_unit")).size(), 12)
	var sim := SimStub.new()
	sim.alive[0] = 0
	layer.flashes = layer.flashes.filter(func(entry: Dictionary): return View.ClassicShotLayer._flash_target_valid(entry, sim))
	eq("death-purges-only-specific-target", serials(), [101,102,103,104,105,106,107,108,109,200,201,202,203,204,205,206,207,208,209,210])
	sim.alive[0] = 1
	feed(300, 0)
	eq("reused-target-id-has-fresh-slot", layer.flashes.filter(func(entry: Dictionary): return entry.get("attached_unit",-1)==0).map(func(entry: Dictionary): return entry.serial), [300])
	eq("other-target-order-preserved-after-reuse", layer.flashes.filter(func(entry: Dictionary): return entry.get("attached_unit",-1)==1).map(func(entry: Dictionary): return entry.serial), range(102,110))
	layer.free()
	print("DEVOUR_FLASH_SLOTS ", checks - fail, "/", checks, " failures=", fail)
	quit(0 if fail==0 else 1)
