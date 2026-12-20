# #2248: synthetic fields only; no imported asset is required.
extends "res://tests/check_classic_wave.gd"

const TARGET := "hk_sp_subier"
const CONTROL := "hk_sp_subier__subier"
const ENTRY := "sp_subier"
const RAW := {"func":"missile", "vt_draw":true, "w":256, "h":256,
 "resize_w":-32, "resize_h":-32, "resize_interval":3, "damage":-2, "time":17,
 "range":500, "check":300, "force_fire":true,"special":999,"a":200, "next_first":true, "next":["child"]}

func _initialize()->void:
 call_deferred("probe")

func graph(s: Dictionary) -> Dictionary:
 return {"kind":"classic","entry":ENTRY,"parts":{ENTRY:s, "child":
  {"func":"missile","damage":-3,"w":16,"h":16,"a":150,"time":10}}}

func direct(s: Dictionary, key: String) -> Dictionary:
 var g := graph(s)
 return Classic.resolve(g,key,{key:g})

func make(key: String) -> Sim:
 var stage_map:=Map.new()
 stage_map.setup(Map.blank_dict(32,24),data.terrains,data.rules,data.objects)
 var units:Dictionary=data.units.duplicate(true)
 units["synthetic_caster"] = data.units.archer.merged({"hp":3000,"atk":30,"speed":50,"move":0,"ranged":true},true)
 units["synthetic_foe"] = data.units.soldier.merged({"hp":100000,"atk":0,"def":0,"speed":0,"move":0},true)
 var g:=graph(RAW.duplicate())
 var stage:={"_owners":["a","b"],"_attack_team":0,"combat":"vt","_growth_rules":Growth.rules_with(NO_LEVEL),"squads":[
  {"team":0,"leader":"synthetic_caster","x":6,"y":12,"facing":[1,0],"hold":true,"troops":[],
   "leader_skill":g,"leader_classic":Classic.resolve(g,key,{key:g})},
  {"team":1,"leader":"synthetic_foe","x":10,"y":12,"facing":[-1,0],"hold":true,"troops":[]}]}
 var rules:Dictionary=data.rules.duplicate(true)
 rules["combat"]="vt"
 rules["vt"]={"frames_per_sec":25}
 var sim:=Sim.new()
 sim.setup(stage_map,stage,units,rules,7,[],EffectData.effects_v2(data.effects),data.move_types)
 var resolved:=Classic.resolve(g,key,{key:g})
 var added:=PackedInt32Array()
 for part:Dictionary in resolved.parts:
  added.append(sim.native.add_classic_part(Classic.native_part(part,{})))
 for link:Array in resolved.next:
  var native_targets:=PackedInt32Array()
  for ix:int in link[2]:native_targets.append(added[ix])
  sim.native.set_classic_part_next(added[link[0]],link[1],native_targets)
 _check(added.size()==2 and added[0]>=0 and added[1]>=0,"both resolver parts accepted on native ingress")
 _check(sim.native.fire_classic_part(added[0],0,1,-1)==1,"registered synthetic graph can launch")
 return sim

func probe()->void:
 data=Loader.load_all()
 var src := RAW.duplicate()
 var exact := direct(src,TARGET)
 var plain := direct(src,CONTROL)
 _check(not exact.is_empty() and not plain.is_empty(),"same real graph resolver accepts synthetic inputs")
 if exact.is_empty() or plain.is_empty():
  quit(1)
  return
 _check(src==RAW and not is_same(exact.parts[0],src),"source immutable")
 _check(exact.parts[0]==src.merged({"resize_w_start":2,"resize_h_start":2}),"copy adds only the two dimensions")
 _check(plain.parts[0]==src and exact.next==plain.next and exact.parts[1]==plain.parts[1],"other reference and child untouched")
 for q:Dictionary in [{"w":255},{"h":255},{"func":"heal"},{"damage":0},{"time":16},
  {"resize_w":-31},{"resize_h":-31},{"resize_interval":2},{"vt_draw":false},
  {"resize_start":0},{"resize_w_start":0},{"resize_h_start":4},{"resize_x_start":0},
  {"resize_reverse":8},{"resize_s":1},{"resize_a":-1},{"speed":1},{"offset":"on"},{"follow":true},{"homing2":5},{"next_first":false}]:
  var alt := src.merged(q,true)
  var got := direct(alt,TARGET)
  _check(not got.is_empty() and got.parts[0]==alt,"different or explicit source fields bypass")
 var control:=make(CONTROL)
 var optin:=make(TARGET)
 var diff:=false
 for t in range(1,13):
  control.step()
  optin.step()
  var s:PackedFloat32Array=control.native.get_classic_shots()
  var k:PackedFloat32Array=optin.native.get_classic_shots()
  if _check(s.size()>=8 and s.size()==k.size(),"shot and follow-up row counts match"):
   var n:=floori(float(optin.tick)*25.0/float(optin.rate())+0.0001)
   var expect:=256.0-float(n/3)*32.0
   _check(k[5]==expect and k[6]==expect,"width and height use original first phase")
   _check(s.slice(0,5)==k.slice(0,5) and s.slice(7)==k.slice(7) and control.hp==optin.hp
    and control.native.get_classic_shot_looks()==optin.native.get_classic_shot_looks(),
    "only target dimensions differ, not child rows, health, or elevation")
   diff=diff or s[5]!=k[5]
 _check(diff,"unmarked and target naturally differ during first intervals")
 print("check_issue_2248_subier_phase %d passed, %d failed" % [passed,failed])
 quit(failed)
