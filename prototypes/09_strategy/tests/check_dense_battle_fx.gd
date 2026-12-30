extends SceneTree
const Dense = preload("res://scripts/dense_battle_fx.gd")
const AI = preload("res://tests/check_battle_ai_script.gd")
const Looks = preload("res://scripts/classic_shot_looks.gd")
class Ground:
	func ground_at(_x: float,_y: float) -> float:
		return 0.0

var renderer := Ground.new()
var failures := 0

func world(x: float,y: float,_height: float) -> Vector2:
	return Vector2(x*32.0,y*16.0)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)

func _initialize() -> void:
	var d := Dense.new()
	var fields := {"image":"fx.png","func":"effect"}
	var look := Looks.style(fields)
	look.image = "fx.png"
	d.register(5,fields,look)
	d.register(6,{"func":"missile"},look)
	d.register(7,{"str":10},look)
	check(d.families.has(5) and not d.families.has(6) and not d.families.has(7),"装飾のみ")
	var shots := PackedFloat32Array()
	var rows := [[],[],[],[],[]]
	for i in 320:
		shots.append_array(PackedFloat32Array([5 if i<300 else 6,0,0,0,0,32,32,0]))
		rows[0].append(i)
		rows[2].append(i)
	shots[2*8+1]=1.5
	shots[3*8+5]=48
	d.compact(rows, shots, PackedFloat32Array(),self,PackedInt32Array())
	check(rows[0].size()==24 and rows[0][0]==0 and rows[0][1]==1 and rows[0][2]==2 and rows[0][3]==3 and rows[0][4]==300 and rows[0][-1]==319,"順序・実弾")
	check(rows[0]==rows[2] and shots.size()==2560,"影・入力")
	d.clear()
	var wave := {"func":"missile","center":true,"far":true,"force_fire":true,"resize_x":96,"resize_y":48,"resize_a":-3}
	d.register(10,wave,look)
	var other := look.duplicate()
	other.color = Color.RED
	d.register(12,wave,other)
	other = look.duplicate()
	other.ground = not look.ground
	d.register(13,wave,other)
	wave.center="off"
	d.register(14,wave,look)
	wave.center=true
	wave.speed = 10
	d.register(11,wave,look)
	var alpha := PackedFloat32Array()
	rows = [[0,1,2,3,4,5,6,7,8],[],[0,1,2,3,4,5,6,7,8],[],[]]
	for i in 9:
		shots[i*8]=i+6 if i>=5 else 10
		shots[i*8+1]=1 if i==4 else 0
		shots[i*8+5]=800 if i==2 else 1200
		shots[i*8+6]=400 if i==2 else 600
		shots[i*8+7]=4 if i==3 else 2
		alpha.append_array(PackedFloat32Array([0,20+i,0,0]))
	d.compact(rows,shots,alpha,self,PackedInt32Array())
	check(rows[0]==[1,2,3,4,5,6,7,8] and rows[2]==rows[0] and d.removed==1,"同心波の外縁・強度・別の発生元と中心・飛翔弾")
	var probe := AI.new()
	probe.data = AI.Loader.load_all()
	var squads := []
	for i in 250:
		squads.append({"team":i%2,"leader":"ai_captain","x":2+i%34,"y":2+i/34,"troops":[],"facing":[1,0]})
	var source := """
function on_start(ai)
 local sum=0
 for i=1,115000 do sum=sum+i end
 ai.log("started",sum)
 ai.every(0.01,function(ai) while true do end end)
end
"""
	var sim = probe._fixture({"squads":squads,"scripts":{"0":{"source":source}}})
	sim.step()
	check(not probe._logged(sim,"started").is_empty(),"大軍の開始")
	sim.step()
	check(str(sim.ai_scripts.problems).contains("200000"),"定期処理の上限")
	var loop = probe._fixture({"squads":squads,"scripts":{"0":{"source":"function on_start(ai) while true do end end"}}})
	loop.step()
	check(str(loop.ai_scripts.problems).contains("324928"),"大軍の開始にも上限")
	probe.free()
	print("DENSE FAILED ",failures)
	quit(int(failures!=0))
