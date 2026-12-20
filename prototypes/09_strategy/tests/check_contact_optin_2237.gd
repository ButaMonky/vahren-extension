extends SceneTree
const C=preload("res://scripts/classic_skill.gd")
func _initialize():
 var failures:=0
 for mode in ["hit","miss","no_slow","no_vt","no_next_last","off","absent","int","string","native_int","native_string"]:
  for fps in [25,30]:
   if not run(mode,fps):failures+=1
 print("contact opt-in: %s/22 passed" % (22-failures))
 quit(0 if failures==0 else 1)
func run(mode,fps):
 var b=ClassDB.instantiate("BattleNative")
 var h=PackedInt32Array();h.resize(1200)
 var w=PackedByteArray();w.resize(1200);w.fill(1)
 var costs=h.duplicate();costs.fill(10)
 b.set_map(40,30,h,w,costs,h)
 b.set_vt_rules({"combat":"vt","vt":{"frames_per_sec":fps,"damage_min":1,"damage_max":1}})
 var t=b.add_unit_type({"hp":1000.0,"speed":0.0,"reach":0.05,"atk":0.0})
 var parent={"func":"missile","vt_chain":mode!="no_vt","speed":4,"range":150,"time":3,"w":32,"h":30,"a":177,"str":{"type":"fix","pct":31},"resize_s":-0.2 if mode!="no_slow" else 0,"resize_s_min":0.2,"resize_interval":5,"resize_start":70,"next_last":mode!="no_next_last"}
 if mode != "absent":
  parent["vt_contact_before_finish"] = false if mode == "off" else (1 if mode == "int" else ("true" if mode == "string" else true))
 var valid=C.part_problem(parent).is_empty()
 var np=C.native_part(parent,{})
 if mode == "native_int":np["vt_contact_before_finish"]=1
 if mode == "native_string":np["vt_contact_before_finish"]="true"
 var pp=b.add_classic_part(np)
 var ok=b.add_classic_part(C.native_part({"func":"missile","w":24,"h":24,"speed":0,"time":2,"a":166,"str":{"type":"fix","pct":59}},{}))
 var okfx=b.add_classic_part(C.native_part({"func":"missile","w":17,"h":18,"speed":0,"time":9,"damage":-3,"a":189},{}))
 var miss=b.add_classic_part(C.native_part({"func":"missile","w":14,"h":14,"speed":0,"time":8,"damage":-3,"a":125},{}))
 b.set_classic_part_next(pp,2,PackedInt32Array([ok,okfx]))
 b.set_classic_part_next(pp,3,PackedInt32Array([miss]))
 b.begin(9);b.add_squad(0,t,Vector2(5,5),Vector2.RIGHT);b.add_squad(1,t,Vector2(9,5) if mode=="miss" else Vector2(5.25,5),Vector2.LEFT)
 b.finish_setup();b.set_auto_team(0,false);b.set_auto_team(1,false)
 var f=b.fire_classic_part(pp,0,1,-1,false)
 var names={pp:"parent",ok:"hit",okfx:"hitfx",miss:"miss"}
 var rows={};var harm=[]
 for tick in range(190):
  b.step()
  var e=b.get_events()
  for i in range(0,e.size(),5):
   if int(e[i])==0:harm.append([tick,e[i+4]])
  var s=b.get_classic_shots();var ids=b.get_classic_shot_ids();var looks=b.get_classic_shot_looks()
  for i in range(ids.size()):
   var part=int(s[i*8]); var key=str(ids[i]); var item=[tick,names.get(part,"?"),s[i*8+1],s[i*8+2],looks[i*4+1]]
   if not rows.has(key):rows[key]=[item,item]
   rows[key][1]=item
 print(JSON.stringify({"mode":mode,"fps":fps,"fire":f,"valid":valid,"normalized":np.get("vt_contact_before_finish",false),"hp":Array(b.get_hp()),"harm":harm,"draw":rows}))

 var result=b.get_hp()[1]
 var names_seen=[]
 for row in rows.values():names_seen.append(row[0][1])
 var with_hit=mode in ["hit","no_slow","no_vt","no_next_last"]
 var with_fail=not with_hit or mode=="no_vt"
 var correct_hp=1000 if mode=="miss" else (909 if with_hit else 968)
 var result_ok=(result==correct_hp and names_seen.has("hitfx")==with_hit and names_seen.has("miss")==with_fail and valid==(mode not in ["int","string"]))
 if not result_ok:
  printerr("FAIL ",mode," fps ",fps," hp ",result," effects ",names_seen," valid ",valid)
 return result_ok
