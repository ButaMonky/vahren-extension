extends "res://tests/editor_paint_engine.gd"

func launch() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("batch-ui-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()

func pixel(c:Vector2i,kind:String) -> Vector2:
	if kind=="single":return pos_at(c)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(Vector2(c)+Vector2.ONE*0.5)

func finish(title:String) -> void:
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("%s：成功 %d、失敗 %d"%[title,ok,ng])
	quit(int(ng!=0))
const NoiseDialog:=preload("res://scripts/editor/height_noise.gd")
func _initialize() -> void:
	await launch()
	var core=ed.layer_stack.compositor()
	var size:=Vector2i(32,32)
	for mode_id in 9:
		var stages:Array=core.noise_stages(size,size,[{"op":13},{"op":14,"blend":mode_id,"alpha":.5,"mask":0}],99)
		var alone:PackedFloat32Array=core.noise_stages(size,size,[{"op":14}],99)[0]
		var correct:=true
		for i in alone.size():
			var a:float=stages[0][i];var b:=alone[i]
			var target:float=[b,maxf(a,b),minf(a,b),a+b,a-b,a*b,maxf(a,b),minf(a,b),(a+b)/2][mode_id]
			correct=correct and absf(stages[1][i]-clampf(lerpf(a,target,.5*a),0,1))<.00001
		check("段を手計算 "+str(mode_id),correct)
	var island:PackedFloat32Array=core.noise_stages(size,size,[{"op":1},{"op":25}],32).back()
	check("島の縁",island[0]==0 and island[16*32+16]>0)
	var mesa:PackedFloat32Array=core.noise_stages(size,size,[{"op":13},{"op":26,"amount":.4}],32).back()
	check("台地の上",is_equal_approx(mesa[25],.4) and mesa[25]==mesa[29])
	var crater:PackedFloat32Array=core.noise_stages(size,size,[{"op":13},{"op":27,"count":0}],32).back()
	check("クレーターの数",crater==core.noise_stages(size,size,[{"op":13}],32)[0] and crater!=core.noise_stages(size,size,[{"op":13},{"op":27,"count":1}],32).back())
	var tile:PackedFloat32Array=core.noise_stages(size,size,[{"op":7},{"op":31}],32).back()
	var seamless:=true
	for i in 32:seamless=seamless and tile[i]==tile[31*32+i] and tile[i*32]==tile[i*32+31]
	check("四辺のつながり",seamless)
	for kind in ["single","top","iso"]:
		await fresh_map()
		if kind!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
		NoiseDialog.show_noise(ed)
		var d=ed.get_child(-1)
		await settle()
		var toggle:CheckButton
		for control in d.panel.find_children("*","CheckButton",true,false):
			if control.text=="部品を積む":toggle=control
		toggle.grab_focus()
		var hover:=InputEventMouseMotion.new();hover.position=toggle.get_global_rect().get_center();d.push_input(hover,true)
		for pressed in [true,false]:
			var key:=InputEventKey.new();key.keycode=KEY_SPACE;key.pressed=pressed;d.push_input(key,true)
		await process_frame
		check(kind+"・部品一覧を開く",toggle.button_pressed)
		var ui=d.parts_ui
		ui.apply_preset("島")
		ui.store_path=temp_dir.path_join("preset.json")
		ui.command("保存");ui.apply_preset("岩場");ui.command("読込")
		check("保存した部品を戻す",int(ui.parts.back().op)==25)
		d.finish(true);await settle()
		var original:PackedFloat32Array=ed.layer_stack.layers.back().heights.duplicate()
		ed.layer_ops.command(ed,"ノイズを直す")
		var reopen=ed.get_child(-1)
		reopen.finish(true);await settle()
		check(kind+"・同じレイヤーを再生成",ed.layer_stack.layers.size()==2 and original==ed.layer_stack.layers.back().heights)
		ed.split_view.set_enabled(false)
	NoiseDialog.show_noise(ed)
	var d=ed.get_child(-1)
	var ui=d.parts_ui
	d.opts.layer_size=Vector2i(512,512)
	ui.parts=[{"op":7},{"op":9,"blend":8},{"op":25},{"op":26},{"op":31}]
	ui.refresh()
	print("512×512・5段の下見（64×64） %.3f ms"%ui.preview_ms)
	check("5段の下見500ms以内",ui.preview_ms<500)
	d.finish(false)
	await fresh_map()
	ed.layer_ops.creation_dialog(ed)
	var creator=ed.get_child(-1)
	creator.content.select(4);creator.content.item_selected.emit(4)
	creator.width.value=19;creator.height_box.value=17
	creator.parts_ui.apply_preset("群島");creator.finish(true);await settle()
	var built:PackedFloat32Array=ed.layer_stack.layers.back().heights.duplicate()
	var file:=temp_dir.path_join("noise.work.json")
	ed.files.write_text(file,ed.files.work_text());ed.open_tab(file);await settle()
	ed.layer_ops.command(ed,"ノイズを直す")
	var saved=ed.get_child(-1)
	check("作業ファイルの部品と寸法",saved.opts.layer_size==Vector2i(19,17) and saved.parts_ui.parts.size()==3)
	saved.finish(true);await settle()
	check("作業ファイルを開き直して再生成",built==ed.layer_stack.layers.back().heights)
	await finish("ノイズの部品")
