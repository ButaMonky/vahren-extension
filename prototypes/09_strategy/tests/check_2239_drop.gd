extends SceneTree
const C=preload("res://scripts/classic_skill.gd")
const KEY="vt_drop_selected_stat"
func _initialize():
 var failed:=0
 for mode in ["save_A","save_B","no_target","off","absent","bad_int","bad_string","native_bad","guard_stat"]:
  if not run(mode):failed+=1
 print("selected stat drop: ",9-failed,"/9")
 quit(0 if failed==0 else 1)
func run(mode)->bool:
 var b=ClassDB.instantiate("BattleNative")
 var h=PackedInt32Array();h.resize(1200)
 var walk=PackedByteArray();walk.resize(1200);walk.fill(1)
 var costs=h.duplicate();costs.fill(10)
 b.set_map(40,30,h,walk,costs,h)
 b.set_vt_rules({"combat":"vt","vt":{"frames_per_sec":25}})
 var typ=b.add_unit_type({"hp":5000.0,"atk":250.0,"def":250.0,"speed":0.0,"range":0.04})
 b.set_unit_type_vt(typ,{"dext":100.0,"stat_max":PackedInt32Array([0,0,130,130,0,0,0,130,0,0,0])})
 var part={"func":"heal","w":32,"h":32,"movetype":"drop","height":1,"speed":1,"range":32,"time":0,"send_target":true,"next_last":true,"hard":1,"add2":"defense,dext","add_all":true,"str":{"type":"fix","pct":-2}}
 if mode!="absent":part[KEY]=1 if mode=="bad_int" else ("true" if mode=="bad_string" else mode!="off")
 if mode=="guard_stat":part["add2"]="attack,dext"
 var valid=C.part_problem(part).is_empty()
 var np=C.native_part(part,{})
 if mode=="native_bad":np[KEY]="true"
 var id=b.add_classic_part(np)
 b.begin(1);b.add_squad(0,typ,Vector2(4,5),Vector2.RIGHT);b.add_squad(1,typ,Vector2(4.75,5),Vector2.LEFT);b.add_squad(1,typ,Vector2(5,5),Vector2.LEFT)
 b.finish_setup();b.set_auto_team(0,false);b.set_auto_team(1,false)
 var row=Array(b.get_unit_stats());var hp=Array(b.get_hp())
 var dst=-1 if mode=="no_target" else (1 if mode=="save_A" else 2)
 var n=b.fire_classic_part(id,0,dst,-1,false)
 var immediate=Array(b.get_unit_stats())
 var elapsed={}
 var has_visual=false
 var no_repeat=true
 for tick in range(16):
  b.step()
  if Array(b.get_unit_stats())!=immediate:no_repeat=false
  if not b.get_classic_shot_ids().is_empty():has_visual=true
 var after=Array(b.get_unit_stats())
 var stride=int(row.size()/3)
 for i in after.size():
  if not is_equal_approx(row[i],after[i]):elapsed[str(int(i/stride))+":"+str(i%stride)]=after[i]-row[i]
 var active=mode in ["save_A","save_B","no_target"]
 var want={}
 if mode in ["save_A","save_B"]:want={str(dst)+":3":-2.0,str(dst)+":7":-2.0}
 elif mode=="guard_stat": want={"1:2":-2.0,"1:7":-2.0}
 elif not active:want={"1:3":-2.0,"1:7":-2.0}
 var correct=n==1 and has_visual and hp==Array(b.get_hp()) and valid==(mode not in ["bad_int","bad_string"]) and elapsed==want
 if active:correct=correct and no_repeat and immediate==after
 if not correct:printerr(mode," expected ",want," actual ",elapsed," valid=",valid," visual=",has_visual," immediate=",immediate==after)
 return correct
