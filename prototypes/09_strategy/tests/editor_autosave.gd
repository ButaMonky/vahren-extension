extends "res://tests/editor_paint_engine.gd"

func wait_write(service) -> void:
	while service.worker and service.worker.is_alive():await process_frame
	service._process(0)

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-auto-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var service=ed.autosave
	service.directory=temp_dir
	var original:=temp_dir.path_join("original.json")
	ed.files.write_text(original,"原本")
	ed.current_path=original
	ed._height_ui.settings.autosave_keep=2
	ed._height_ui.settings.autosave_minutes=1
	ed.layer_stack.add(ed)
	for j in 3:
		ed.layer_stack.set_property(ed,1,"name","自動保存%d"%j)
		service._process(61)
		await wait_write(service)
	var backups:=Array(DirAccess.get_files_at(temp_dir)).filter(func(s):return s.ends_with(".work.json"))
	backups.sort()
	check("間隔と保持数",backups.size()==2)
	check("本体は元のまま",FileAccess.get_file_as_string(original)=="原本")
	if not backups.is_empty():
		service.open_list(true)
		check("復元候補を表示",is_instance_valid(service.recovery) and service.recovery.title=="復元できる作業があります")
		service.recovery.hide()
		var opened:int=ed._read_tab(temp_dir.path_join(backups.back()),true)
		check("地図・レイヤーを復元",opened>=0 and ed.map.width==32 and ed.layer_stack.layers[1].name=="自動保存2")
	var hist=preload("res://scripts/editor/history.gd").new()
	hist.byte_limit=1500
	var data:=PackedByteArray();data.resize(512)
	var state:=[0]
	var assign:=func(n,_bytes):state[0]=n
	for i in 3:
		assign.call(i,data)
		hist.push("変更%d"%i,assign.bind(i-1,data),assign.bind(i,data))
	check("記録だけを予算まで減らす",hist.undo_count()==1 and state[0]==2 and hist.memory_bytes()<=1500)
	hist.undo()
	check("残る記録は使用可能",state[0]==1)
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("自動保存と復元の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
