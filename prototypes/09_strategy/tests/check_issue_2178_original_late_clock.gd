extends SceneTree
const Talk := preload("res://scripts/battle_talk.gd")

class ClockOnly extends RefCounted:
	var native_tick := 0
	func rate() -> int:
		return 30
	func time_limit_ticks() -> int:
		return 15600
	func remaining_seconds() -> int:
		return ceili(float(time_limit_ticks()-native_tick)/rate())

func verify(flag: Variant, mode: int) -> Array:
	var sim := ClockOnly.new()
	var talk := Talk.new()
	talk.setup([], {"talk_mood": {"original_late_clock":flag}}, 3)
	talk._checks[0] = 11
	var stages: Array = []
	for tick in [12479,12480,12491,12492,12510,12511]:
		sim.native_tick = tick
		stages.append(talk._recode(sim, 0, mode))
	return stages

func _initialize() -> void:
	var unmarked := verify(false, 1)
	var invalid := verify("true", 1)
	var ordinary := verify(true, 1)
	var hold := verify(true, 0)
	var other := verify(true, 2)
	var yes: bool = unmarked == [1,1,1,1,6,6] and invalid == unmarked \
		and ordinary == [1,1,1,6,6,6] and hold == [0,0,0,0,0,0] and other == [2,2,2,2,2,2]
	print("A4 boundary legacy ",unmarked," invalid ",invalid," original ",ordinary," hold ",hold," other ",other)
	quit(0 if yes else 1)
