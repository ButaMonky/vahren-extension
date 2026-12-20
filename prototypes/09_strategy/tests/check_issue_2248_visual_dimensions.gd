extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
func _initialize():
 var k:="dtswk3_expand_prpr1"
 var inputs := {"image":"res://senaka_1.png","func":"missile","vt_draw":true,
  "w":64,"h":107,"damage":-3,"time":40,"resize_w":6,"resize_h":10,"resize_interval":3,"resize_start":10}
 var marks:=0
 var n:=0
 for case in ["exact","off","string","altered","other_ref","child","before_resize","bad_native_size","wrong_ref_true","wrong_fields_true"]:
  var p:=inputs.duplicate(true)
  var ref:="hk_dtswk3_expand#"+k
  if case=="off":p.vt_decorative_dimensions=false
  if case=="string":p.vt_decorative_dimensions="on"
  if case=="altered":p.resize_interval=2
  if case=="other_ref":ref="hk_dtswk3_onbashira#"+k
  if case=="child":p.next=["another"]
  if case=="wrong_ref_true":ref="hk_dtswk3_onbashira#"+k; p.vt_decorative_dimensions=true
  if case=="wrong_fields_true":p.resize_interval=2; p.vt_decorative_dimensions=true
  var out:=Classic._imported_decorative_dimensions(ref,p)
  var actual:=Vector2(70,117) if case!="bad_native_size" else Vector2(71,117)
  var active:=11 if case!="before_resize" else 10
  var got:=Looks.decorative_dimensions(actual,active) if Looks.style(out).decorative_dimensions else actual
  var ok:=got==(Vector2(64,107) if case=="exact" else actual)
  marks+=int(ok)
  n+=1
  print("DIM_SCOPE ",case," ",ok," ",got)
 print("DIM_SCOPE ",marks,"/",n)
 quit(0 if marks==n else 2)
