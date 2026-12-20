extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")

func _initialize() -> void:
	var base := {"image": "example", "anime": 3}
	var marked := base.merged({"vt_missing_numbered_image": true}, true)
	var rows: Array = [
		[base, false], [marked, true],
		[marked.merged({"vt_missing_numbered_image": false}, true), false],
		[marked.merged({"vt_missing_numbered_image": "true"}, true), false],
		[marked.merged({"vt_missing_numbered_image": 1}, true), false],
		[marked.merged({"anime": 0}, true), false],
		[marked.merged({"anime": -1}, true), false],
		[marked.merged({"image": ""}, true), false],
		[marked.merged({"image": "@@"}, true), false],
	]
	var passed := 0
	for row in rows:
		var before: Dictionary = row[0].duplicate(true)
		var look: Dictionary = Looks.style(row[0])
		if look.get("skip_numbered_body", false) == row[1] and before == row[0]:
			passed += 1
		else:
			print("FAIL missing artwork classification ", row, " got ", look.get("skip_numbered_body", false))
	print("numbered-art flags: ", passed, "/", rows.size())
	quit(rows.size() - passed)
