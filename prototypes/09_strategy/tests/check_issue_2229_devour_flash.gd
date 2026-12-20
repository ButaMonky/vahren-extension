extends SceneTree

const View := preload("res://scripts/battle_view.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

class Fixture:
	var classic_devour_flash_parts := {7: true, 11: true, 17: true, 21: true}
	var pos := [Vector2(16, 24), Vector2(64, 40)]
	var alive := [1, 1]

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(pass_check: bool, label: String) -> void:
	checks += 1
	if not pass_check:
		failures += 1
		printerr("FAIL ", label)

func _run() -> void:
	var layer := View.ClassicShotLayer
	var fixture := Fixture.new()
	var dir := "user://issue_2229_synthetic"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var path := dir.path_join("pipochi_9.png")
	var img := Image.create_empty(18, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_check(img.save_png(path) == OK, "write synthetic image, not original asset")
	var look := {"flash_size": 32.0, "flash_anime": 9, "flash_image": path}
	for id in [7, 11, 17, 21]:
		_check(layer._devour_attached_flash(fixture, id, look), "duplicate registrations by distinct casters retain both refs")
	for id in [-1, 0, 3, 8]:
		_check(not layer._devour_attached_flash(fixture, id, look), "unrelated or invalid index")
	for state in [{"flash_size": 48.0}, {"flash_anime": 8}, {"flash_image": ""}, {"flash_image":"user://unavailable/pipochi_9.png"}]:
		_check(not layer._devour_attached_flash(fixture, 7, look.merged(state, true)), "different or missing art/settings stay legacy")
	var base := {"pos": fixture.pos[0], "style": look}
	var attached := base.merged({"attached_unit": 0})
	_check(layer._flash_position(attached, fixture) == base.pos, "same placement at hit")
	fixture.pos[0] = Vector2(52, 113)
	_check(layer._flash_position(attached, fixture) == fixture.pos[0], "follow a living unit")
	_check(layer._flash_position(base, fixture) == base.pos, "legacy world-anchored")
	_check(layer._flash_target_valid(attached, fixture), "alive target remains visible")
	fixture.alive[0] = 0
	_check(not layer._flash_target_valid(attached, fixture), "dead target removes attached flash rather than jumping to impact position")
	_check(layer._flash_target_valid(base, fixture), "dead target does not clear unrelated legacy effect")
	_check(layer._flash_position(base.merged({"attached_unit": 15}), fixture) == base.pos, "invalid index remains anchored")
	for rate in [25.0, 100.0]:
		Looks.original_fps = rate
		_check(is_equal_approx(layer._flash_frame_seconds(attached) * rate, 6.0), "original six updates per frame")
		_check(is_equal_approx(layer._flash_life(attached) * rate, 54.0), "original expiration after 54 updates")
		_check(is_equal_approx(layer._flash_frame_seconds(base) * rate, 4.0), "legacy four updates per frame")
		_check(is_equal_approx(layer._flash_life(base) * rate, 36.0), "legacy expiration after 36 updates")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("check_issue_2229_devour_flash: ", checks - failures, " passed, ", failures, " failed")
	quit(failures)
