extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Classic := preload("res://scripts/classic_skill.gd")

var ok := 0
var bad := 0

func _initialize() -> void:
 for spin: int in [-30, 30]:
  var ref := "hk_m_dark#m_dark_nt4" + ("b" if spin > 0 else "")
  var part := {"func":"missile","center":true,"d360":true,"damage":-3,"w":53,"h":53,"time":23,"start_random_degree":360,"rotate":spin,"image":"res://synthetic/d_darklay_2.png"}
  var copy := part.duplicate()
  var native := Classic.native_part(part,{})
  var changed := Sim._classic_spin_look_fields(ref, part)
  check(not is_same(part,changed) and changed.rotate == -float(spin), "appearance copy with inverse sign")
  check(part==copy and native == Classic.native_part(part,{}),"source and native fields unchanged")
  check(is_same(Sim._classic_spin_look_fields("other#m_dark_nt4",part),part),"different reference unaffected")
  for invalid: Dictionary in [{"rotate":0},{"rotate":-spin},{"w":54},{"h":12},{"time":100},{"start_random_degree":0},{"d360":"on"},{"d360":false},{"center":false},{"damage":0},{"func":"heal"},{"image":"res://synthetic/other.png"},{"movetype":"drop"},{"follow":true},{"homing":true},{"wave":"on*300,rotate"},{"send_image_degree":true},{"vt_d360_hitbox":true}]:
   var edited := part.merged(invalid,true)
   check(is_same(Sim._classic_spin_look_fields(ref,edited),edited),"different contract unaffected")
  for fps: float in [25.0,100.0]:
   Looks.original_fps=fps
   for count in range(4):
    var at:=float(count)/fps
    var base:=Vector2.RIGHT
    var before:=Looks.angle(Looks.style(part),base,at)
    var after:=Looks.angle(Looks.style(changed),base,at)
    check(is_equal_approx(before,PI/2+deg_to_rad(spin*count)) and is_equal_approx(after,PI/2-deg_to_rad(spin*count)), "scope, sign and age respected")
 print("rma visual only ",ok," passed, ",bad," failed")
 quit(bad)

func check(yes: bool, message: String) -> void:
 if yes:
  ok+=1
 else:
  bad+=1
  printerr(message)
