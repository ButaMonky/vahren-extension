extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const View := preload("res://scripts/battle_cutin.gd")
const REF := "hk_sakenomiga_heaven#sakenomiga_heaven"
const MARK := "vt_type1_phantom_parent_wake"

func _initialize() -> void:
	var sim := Sim.new()
	var part := {"vt_chain": true, "cutin": "type*1,y*50,zoom*100,stop,phantom*3,slide*45,wake_time*30", "cutin_picture": "res://dummy/cut_sakenomiga.png"}
	var expected := [true, false, false, false, false, false, false, false, false, false, true]
	var cases: Array = [
		[REF, {}], ["other#sakenomiga_heaven", {}], ["", {}],
		[REF, {"vt_chain": false}], [REF, {"vt_chain": "true"}],
		[REF, {"cutin_picture": "res://dummy/other.png"}],
		[REF, {"cutin": "type*1,y*50,zoom*100,stop,phantom*2,slide*45,wake_time*30"}],
		[REF, {"cutin": "type*1,y*50,zoom*100,stop,slide*45,wake_time*30"}],
		[REF, {"cutin": "type*2,y*50,zoom*100,stop,phantom*3,slide*45,wake_time*30"}],
		[REF, {"cutin": "type*1,y*50,zoom*100,stop,phantom*3,slide*45,wake_time*31"}],
		[REF, {}],
	]
	var pass_n := 0
	var marked_id := -1
	for i in cases.size():
		var data := part.duplicate()
		data.merge(cases[i][1], true)
		var id := sim._classic_cutin_number(data, cases[i][0])
		var got := id >= 0 and is_same(sim._classic_cutins[id].get(MARK), true)
		if i == 0:
			marked_id = id
		if got == expected[i] and ((id == marked_id) == got):
			pass_n += 1
		else:
			print("SCOPE_FAIL ", i, " id=", id, " got=", got)
	print("PARENT_SCOPE ",pass_n,"/",cases.size())
	var display_pass := 0
	for left in [false,true]:
		var normal := View.new()
		var marked := View.new()
		var invalid := View.new()
		var picture := String(part.cutin_picture)
		var img := Image.create_empty(350,240,false,Image.FORMAT_RGBA8)
		img.fill(Color.CORNFLOWER_BLUE)
		var tex := ImageTexture.create_from_image(img)
		for view in [normal,marked,invalid]:
			view._textures[picture]=tex
		var ev := Dictionary(sim._classic_cutins[marked_id]).duplicate()
		ev["cutin_type"] = ev.type
		marked.show_cutin(ev,left,Vector2(800,600))
		ev.erase(MARK)
		normal.show_cutin(ev,left,Vector2(800,600))
		ev[MARK]="true"
		invalid.show_cutin(ev,left,Vector2(800,600))
		for frame in [0,1,5,10,20,29,30,35,40,41,48,55,73,74,100]:
			var want: Dictionary = {0:0, 1:9, 5:43, 10:85, 20:170, 29:247}
			for view in [normal,marked,invalid]:
				if view.showing()>0:
					view._items[0].age=0.0
					view.advance(float(frame)*View.FRAME_SEC)
			var ok := marked.showing()==normal.showing() and invalid.showing()==normal.showing() and marked.holds_battle()==normal.holds_battle() and invalid.holds_battle()==normal.holds_battle()
			if normal.showing()>0 and marked.showing()>0 and invalid.showing()>0:
				var before: Dictionary=normal._items[0]
				var after: Dictionary=marked._items[0]
				var wrong: Dictionary=invalid._items[0]
				ok=ok and after.rect.get_rect()==after.to and wrong.rect.get_rect()==before.rect.get_rect()
				if frame < before.move:
					ok=ok and before.rect.position != after.rect.position
				else:
					ok=ok and before.rect.get_rect()==after.rect.get_rect()
				ok=ok and after.rect.modulate.a8==want.get(frame,before.rect.modulate.a8) and wrong.rect.modulate==before.rect.modulate
				for i in before.phantoms.size():
					var a: TextureRect=before.phantoms[i]
					var b: TextureRect=after.phantoms[i]
					ok=ok and a.visible==b.visible and a.get_rect()==b.get_rect() and a.modulate==b.modulate
			if ok:display_pass+=1
			else:print("DISPLAY_FAIL ",left," ",frame)
		for view in [normal,marked,invalid]: view.free()
	print("PARENT_DISPLAY ",display_pass,"/30")
	quit(0 if pass_n==cases.size() and display_pass==30 else 2)
