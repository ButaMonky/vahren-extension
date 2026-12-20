extends SceneTree

const Battle := preload("res://scripts/battle_sim.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

var checks:=0
var failures:=0

func _check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var part := {"vt_draw":true, "flash":1, "flash_anime":9, "flash_image":"pipochi_9.png",
		"image":"generic_body.png", "bright":true, "color":"50,50,50", "func":"missile"}
	var old:=Looks.style(part)
	for skill: String in ["hk_misya_devour", "hk_misya_devour__mute"]:
		for node: String in ["misya_devour_nt2","misya_devour_nt3"]:
			var label:=skill+"#"+node
			var new:=Looks.style(Battle._classic_misya_flash_look_fields(label, part))
			_check(new.get("flash_color")==Color.WHITE, label+" original white flash")
			_check(new.color==Color8(50,50,50), label+" body color retained")
			new.erase("flash_color")
			_check(new==old, label+" all other style fields retained")
	for label: String in ["hk_devour#devour_nt2","hk_yum_ch#yum_ch_nt","hk_misya_devour#misya_devour_nt2_2","hk_misya_devour#misya_sitaago"]:
		_check(Looks.style(Battle._classic_misya_flash_look_fields(label, part))==old, label+" unmodified")
	for change: Dictionary in [{"flash":0},{"flash_anime":8},{"flash_image":"other_9.png"},{"vt_draw":1},{"color":"255,0,0"}]:
		var input:=part.merged(change,true)
		_check(Looks.style(Battle._classic_misya_flash_look_fields("hk_misya_devour#misya_devour_nt2",input))==Looks.style(input),"edited definitions unchanged")
	_check(not part.has("vt_misya_white_hit_flash"), "do not mutate native part or source definition")
	print("check_issue_2229_misya_light: ", checks-failures," passed, ",failures," failed")
	quit(failures)
