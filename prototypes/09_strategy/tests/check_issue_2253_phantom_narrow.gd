extends SceneTree
const C = preload("res://scripts/classic_skill.gd")
const V = preload("res://scripts/battle_cutin.gd")
func _initialize() -> void:
	var img := Image.create_empty(100,48,false,Image.FORMAT_RGBA8)
	img.fill(Color.CORNFLOWER_BLUE)
	var picture := OS.get_user_data_dir().path_join("fake2253phantom.png")
	img.save_png(picture)
	var run := {}
	for s in ["type*1,wake_time*30,slide*45,stop,phantom*3","type*1,wake_time*30,slide*45,stop","type*1,wake_time*30,slide*45,stop,phantom*0","type*1,wake_time*30,slide*45,stop,fantom*3","type*1,wake_time*30,slide*45,stop,nopic,phantom*3","type*3,wake_time*30,slide*45,stop,phantom*3","type*1,wake_time*30,slide*45,stop,phantom*1","type*1,wake_time*30,slide*45,stop,fantom*2","type*1,wake_time*30,slide*45,stop,phantom*4","type*1,wake_time*3,slide*45,stop,phantom*25"]:
		var ev: Dictionary = C.cutin_options(s)
		ev["picture"] = picture
		ev["cutin_type"] = ev.type
		var v = V.new()
		v.show_cutin(ev,true,Vector2(800,600))
		var stop_until := 0
		var visible: Array = []
		var snapshots := {}
		for frame in range(1,130):
			v.advance(V.FRAME_SEC)
			if v.holds_battle(): stop_until=frame
			if v.showing()>0:
				var g: Array = v._items[0].get("phantoms",[])
				var layer: Array = []
				var distinct := {}
				for ghost: TextureRect in g:
					if ghost.visible:
						layer.append(ghost.modulate.a8)
						distinct[ghost.position] = true
				visible.append(layer.size())
				if frame in [1,5,10,15,30,35,40,41]:
					snapshots[frame]=[layer,distinct.size(),v._items[0].rect.position]
		run[s]=[stop_until,visible.max(),snapshots]
		v.free()
	var a: Array = run.values()[0]
	var b: Array = run.values()[1]
	var c: Array = run.values()[2]
	var d: Array = run.values()[3]
	var e: Array = run.values()[4]
	var f: Array = run.values()[5]
	print("phantom matrix ",run.values())
	var ok: bool = a[0]==b[0] and b[0]==c[0] and a[0]==d[0] and a[1]==3 and b[1]==0 and c[1]==0 and a==d and e[1]==0 and f[1]==0 and run.values()[6][1]==1 and run.values()[7][1]==2 and run.values()[8][1]==0 and run.values()[8][0]==b[0] and run.values()[9][1]==0 and run.values()[9][0]==46 and a[2][1][0]==[70] and a[2][5][0].size()==2 and a[2][10][0].size()==3 and a[2][15][1]==3 and a[2][30][0][0]==255 and a[2][35][0][0]==255 and a[2][40][0]==[255] and a[2][41][0].is_empty() and a[2][10][2]==b[2][10][2]
	quit(0 if ok else 1)
