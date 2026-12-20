extends SceneTree
const Playback := preload("res://scripts/strategy/classic_skill_playback.gd")
var fail := 0
var count := 0
func _initialize() -> void:
	call_deferred("_run")
func _check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		fail += 1
		printerr("FAIL ", label)
func _skill(speed: float, lifetime: int, flash: int) -> RefCounted:
	var p := {"func":"missile", "check": 200, "range": 240, "speed":speed, "w":16, "h":16, "d360":true, "bright":true, "flash":flash,
		"str":{"type":"attack","pct":100}}
	if lifetime > 0:p["range"]=64
	var g := {"kind":"classic","entry":"s","parts":{"s":p}}
	return Playback.new(g,"flash_probe",{"flash_probe":g})
func _run() -> void:
	var miss := _skill(8.0, 3, 2)
	_check(miss.problem.is_empty() and miss.most_shots() > 0, "miss has visible moving ammo")
	_check(miss.hits[-1] == 0, "expiry only is not contact")
	_check(miss.flashes.is_empty(), "expiry without contact never lights")
	var hit := _skill(8.0, 0, 2)
	_check(hit.problem.is_empty() and hit.hits[-1] > 0, "positive control hits naturally")
	var first := -1
	for f in hit.hits.size():
		if hit.hits[f] > 0:
			first = f
			break
	_check(not hit.flashes.is_empty(), "native-contact flash recorded")
	if not hit.flashes.is_empty():
		var row:Dictionary = hit.flashes[0]
		_check(row.frame == first, "first light is at its contact, not when its ammo later expires")
		_check(row.pos == hit.target and row.size == Vector2(48,48), "true target anchor and flash-specific size")
		_check(hit.most_shots() > 0, "contact skill has visible ammo")
		var prev: Array = hit.flashes_at(first - 1)
		var now: Array = hit.flashes_at(first)
		var later: Array = hit.flashes_at(first + 8).filter(func(r: Dictionary) -> bool: return r.frame == first)
		_check(prev.is_empty() and not now.is_empty() and now[0].fade == 1.0 and later.is_empty(),"seek reversible with existing preview duration")
		_check(now == hit.flashes_at(first), "repeat seek is deterministic")
	var off := _skill(8.0, 0, 0)
	_check(off.hits == hit.hits and off.frames == hit.frames, "flash opt-out does not change hits or motion")
	_check(off.flashes.is_empty(), "flash off is silent")
	print("check_issue_2229_preview_contact: ",count-fail," passed, ",fail," failed")
	quit(fail)
