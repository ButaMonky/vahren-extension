# Private acceptance: stock Cuts splitting and sampled portrait expression in the original Watergate shot.
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const SEED_SHA := "c531aa5b72d6e9fc9fdcafc88d84c753a3958aabb7c413c0c68e89e60b9018b7"
const BASE_RIG := "res://library/共通/motions/temae_yarare_sample/motion.json"
const BASE_RIG_SHA := "f3ab5d5a19ab892a470b0691864e247b9277103d92bc620eb43629a2e1e04af7"
const OTHER_RIG := "res://library/共通/motions/workshop_spearman/motion.json"
const OTHER_RIG_SHA := "59162e6cff7fe83daa148d96934642884fda7d3a48c19344332eed8f1dc64b21"
const STILL := "res://data/strategy/assets/harbor_lantern_keeper.png"
const MIO := "portrait_1"
const RIGHT := "portrait_split_probe"
const YUNO := "portrait_2"
const AT := 1.2
const FRAME := 1.0 / 60.0
const CONTROL_COUNT := 12
const TARGET_COUNT := 3
const MIO_IDS := [MIO, RIGHT]

var _controls := 0
var _targets := 0
var _known_missing := 0
var _unexpected := 0
var _seed_path := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_seed_path = OS.get_environment("DOT4_WATERGATE_MIO_FIXTURE").simplify_path()
	if (OS.get_cmdline_user_args() != PackedStringArray(["--watergate-motion-split-expression"])
			or not _seed_path.is_absolute_path() or not FileAccess.file_exists(_seed_path)
			or FileAccess.get_sha256(_seed_path) != SEED_SHA
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy"):
		_hold("seed_gate")
		return
	var version := Engine.get_version_info()
	if (version.major != 4 or version.minor != 7 or version.patch != 2
			or not FileAccess.file_exists(BASE_RIG) or FileAccess.get_sha256(BASE_RIG) != BASE_RIG_SHA
			or not FileAccess.file_exists(OTHER_RIG) or FileAccess.get_sha256(OTHER_RIG) != OTHER_RIG_SHA
			or not FileAccess.file_exists(STILL)):
		_hold("version_or_media_gate")
		return
	var decoded: Variant = JSON.parse_string(FileAccess.get_file_as_string(_seed_path))
	if not decoded is Dictionary or decoded.get("format") != "vahren-strategy" or decoded.get("version") != 1:
		_hold("document")
		return
	var event := _by_id(decoded.get("events", []), "dot4_min_dialogue")
	var talk := _by_id(event.get("nodes", []), "talk")
	var old_shot: Dictionary = talk.get("shot", {})
	if old_shot.is_empty() or not Cuts.validate(old_shot).is_empty():
		_hold("source_shot")
		return
	var original_copy := old_shot.duplicate(true)
	var actor := _band(old_shot, MIO)
	var original_tracks: Array = old_shot.get("tracks", [])
	var actor_index := original_tracks.find(actor)
	if (actor_index < 0 or actor.get("kind") != "portrait" or actor.get("source") != BASE_RIG
			or not _band(old_shot, RIGHT).is_empty() or _band(old_shot, YUNO).get("source") != STILL
			or _band(old_shot, "text_3").get("expressions", {}).get(MIO) != "dizzy"
			or _band(old_shot, "text_5").get("expressions", {}).get(MIO) != "blush"):
		_hold("original_roles")
		return
	var split: Dictionary = Cuts.split_track(old_shot, actor_index, AT, RIGHT)
	var shot: Dictionary = split.get("shot", {})
	if not String(split.get("problem", "")).is_empty() or shot.is_empty():
		_hold("stock_split")
		return
	var left := _band(shot, MIO)
	var right := _band(shot, RIGHT)
	var split_tracks: Array = shot.get("tracks", [])
	_control("split_shape", old_shot == original_copy and split_tracks.size() == original_tracks.size() + 1
			and left.get("end") == AT and right.get("start") == AT
			and left.get("split_group") == MIO and right.get("split_group") == MIO
			and left.get("source") == BASE_RIG and right.get("source") == BASE_RIG
			and left.get("keys") == actor.get("keys") and right.get("keys") == actor.get("keys")
			and _band(shot, "text_3") == _band(old_shot, "text_3")
			and _band(shot, "text_5") == _band(old_shot, "text_5"))

	_pose("original_ouch", old_shot, 0.30, MIO_IDS, MIO, BASE_RIG, "ouch")
	_pose("original_dizzy", old_shot, AT, MIO_IDS, MIO, BASE_RIG, "dizzy")
	_pose("original_blush", old_shot, 2.00, MIO_IDS, MIO, BASE_RIG, "blush")
	_pose("left_dizzy", shot, AT - FRAME, MIO_IDS, MIO, BASE_RIG, "dizzy")
	_pose("right_no_current_face", shot, 2.60, MIO_IDS, RIGHT, BASE_RIG, "")
	_pose("bystander_yuno", shot, AT, [YUNO], YUNO, STILL, "")

	_pose("right_boundary_dizzy", shot, AT, MIO_IDS, RIGHT, BASE_RIG, "dizzy", true)
	_pose("right_one_frame_dizzy", shot, AT + FRAME, MIO_IDS, RIGHT, BASE_RIG, "dizzy", true)
	_pose("right_later_blush", shot, 2.00, MIO_IDS, RIGHT, BASE_RIG, "blush", true)

	var explicit_right := shot.duplicate(true)
	var line := _band(explicit_right, "text_3")
	var faces: Dictionary = line.get("expressions", {})
	faces[RIGHT] = "ouch"
	_pose("explicit_right_wins", explicit_right, AT, MIO_IDS, RIGHT, BASE_RIG, "ouch")
	faces[RIGHT] = ""
	_pose("explicit_empty_right_wins", explicit_right, AT, MIO_IDS, RIGHT, BASE_RIG, "")

	var replace := shot.duplicate(true)
	var replacement := _band(replace, RIGHT)
	replacement.source = OTHER_RIG
	_pose("different_motion_isolated", replace, AT, MIO_IDS, RIGHT, OTHER_RIG, "")
	replacement.source = STILL
	_pose("still_image_isolated", replace, AT, MIO_IDS, RIGHT, STILL, "")

	var without_left := shot.duplicate(true)
	var retained: Array = without_left.get("tracks", [])
	retained.erase(_band(without_left, MIO))
	_pose("deleted_origin_is_not_inferred", without_left, AT, MIO_IDS, RIGHT, BASE_RIG, "")

	if old_shot != original_copy or FileAccess.get_sha256(_seed_path) != SEED_SHA:
		_hold("seed_or_memory_changed")
		return
	var green := _controls == CONTROL_COUNT and _targets == TARGET_COUNT and _known_missing == 0 and _unexpected == 0
	var reproduced := _controls == CONTROL_COUNT and _targets == 0 and _known_missing == TARGET_COUNT and _unexpected == 0
	var state := "passed" if green else ("old_missing_expression" if reproduced else "hold")
	print("WATERGATE_SPLIT_EXPRESSION " + JSON.stringify({"state":state, "controls":_controls,
			"matched_targets":_targets, "known_missing":_known_missing, "unexpected":_unexpected,
			"pixels":false, "input":false, "sound":false, "saved":false}))
	quit(0 if green else (1 if reproduced else 2))


func _by_id(items: Array, id: String) -> Dictionary:
	for item: Dictionary in items:
		if item.get("id") == id:
			return item
	return {}


func _band(shot: Dictionary, id: String) -> Dictionary:
	return _by_id(shot.get("tracks", []), id)


func _hold(reason: String) -> void:
	print("WATERGATE_SPLIT_EXPRESSION " + JSON.stringify({"state":"hold", "reason":reason}))
	quit(2)


func _control(name: String, ok: bool) -> void:
	if ok:
		_controls += 1
	else:
		_unexpected += 1
	print("WATERGATE_SPLIT_ROW " + JSON.stringify({"name":name, "state":"control_ok" if ok else "hold"}))


func _pose(name: String, shot: Dictionary, at: float, ids: Array, id: String, asset: String,
		expected: String, target := false) -> void:
	var validation := Cuts.validate(shot)
	var entries: Array[Dictionary] = []
	if validation.is_empty():
		var sample: Dictionary = Cuts.sample(shot, at, false)
		for frame: Dictionary in sample.get("portraits", []):
			if frame.get("id") in ids:
				entries.append(frame)
	var found: Dictionary = entries[0] if entries.size() == 1 else {}
	var pose: Dictionary = found.get("pose", {})
	var received: Variant = pose.get("expression")
	var real_receiver: bool = (validation.is_empty() and entries.size() == 1 and found.get("id") == id
			and found.get("source") == asset and received is String and pose.has("x") and pose.has("y"))
	var state := "hold"
	if real_receiver and received == expected:
		if target:
			_targets += 1
			state = "target_ok"
		else:
			_controls += 1
			state = "control_ok"
	elif target and real_receiver and received == "":
		_known_missing += 1
		state = "known_old_empty"
	else:
		_unexpected += 1
	print("WATERGATE_SPLIT_ROW " + JSON.stringify({"name":name, "state":state, "time":at, "id":found.get("id", ""),
			"source":found.get("source", ""), "receivers":entries.size(), "expression":received, "expected":expected,
			"x":pose.get("x"), "y":pose.get("y"), "validated":validation.is_empty()}))
