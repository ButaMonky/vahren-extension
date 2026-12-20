# #1137: 作品検査の同名・同時刻の子シーン音源を選び分ける。
extends SceneTree
const Editor:=preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader:=preload("res://scripts/data_loader.gd")
const Menu:=preload("res://tests/strategy_menu_test_input.gd")
const Fixture:=preload("res://tests/editor_cutscene_waveform.gd")
var edit:Control
var ok:=0
var bad:=0
var made:=PackedStringArray()
func _initialize()->void: run.call_deferred()
func check(label:String, value:bool)->bool:
	ok+=int(value)
	bad+=int(not value)
	print("NEST_RELINK ",label," ",value)
	return value
func audio(id:String,path:String)->Dictionary:
	return {"id":id,"kind":"audio","source":path,"start":0.0,"end":1.1,"layer":1,"properties":{},"keys":{}}
func comp(id:String,at:float,offset:int,source:String)->Dictionary:
	return {"id":id,"title":"同名の子","kind":"composition","start":at,"end":at+1.1,"layer":offset,"shot":{"duration":1.1,"tracks":[audio("same_sound",source)],"layer_order":"free"}}
func finish()->void:
	edit.queue_free()
	await process_frame
	for path:String in made:
		DirAccess.remove_absolute(path)
	print("NEST_RELINK_RESULT ",ok,"/",ok+bad)
	quit(int(bad>0))
func run()->void:
	root.size=Vector2i(1600,900)
	var prefix:=ProjectSettings.globalize_path("user://1137-nested-%s-%s-" % [OS.get_process_id(),Time.get_ticks_usec()])
	var absent:=prefix+"元の音.mp3"
	var moved:=prefix+"移動した音.mp3"
	var out:=FileAccess.open(moved,FileAccess.WRITE)
	if out==null:
		quit(1)
		return
	out.store_buffer(Marshalls.base64_to_raw(Fixture.TONE_MP3))
	out.close()
	made.append(moved)
	edit=Editor.new()
	edit.initial_data=Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(edit)
	await process_frame
	var event:Dictionary=edit.doc.data.events[0]
	var node:Dictionary=event.nodes[0]
	node.shot={"duration":3.1,"layer_order":"free","tracks":[comp("chosen_child",0.0,1,absent),comp("other_child",0.0,2,absent)]}
	check("作品の検査メニュー",Menu.press_item(edit,"作品の検査…"))
	await process_frame
	var list:=edit.find_child("StrategyProjectIssues",true,false) as ItemList
	if not check("検査の問題一覧が開く",list!=null and list.is_visible_in_tree()):
		await finish()
		return
	var row:=-1
	var count:=0
	var views:=PackedStringArray()
	for i in list.item_count:
		var issue:Dictionary=list.get_item_metadata(i)
		if issue.get("kind")=="audio" and String(issue.get("path","")).ends_with(absent.get_file()):
			count+=1
			views.append(list.get_item_text(i))
			if issue.get("track_path",[])==["chosen_child","same_sound"]:
				row=i
	if not check("同じ子帯IDの2件を親経路で区別",count==2 and row>=0):
		await finish()
		return
	check("一覧表示のまま同名・同時刻の2件を見分ける",views.size()==2 and views[0]!=views[1] and "親の帯1" in views[0] and "親の帯2" in views[1])
	list.select(row)
	for button:Button in list.get_window().find_children("*","Button",true,false):
		if button.text=="問題の場所へ":
			button.pressed.emit()
			break
	for frame in 4:
		await process_frame
	var replace:=edit.find_child("RepairAssetReplace",true,false) as Button
	if not check("問題の場所へから音源の修復窓",replace!=null and replace.is_visible_in_tree()):
		await finish()
		return
	var repair:=replace.get_window()
	var check_all:=repair.find_child("RepairAssetAll",true,false) as CheckButton
	check("既定で他の使用箇所を編集しない",check_all!=null and not check_all.button_pressed)
	replace.pressed.emit()
	await process_frame
	var dialog:FileDialog=null
	for chooser:FileDialog in repair.find_children("*","FileDialog",true,false):
		dialog=chooser
	if not check("通常ファイルダイアログ",dialog!=null and dialog.visible):
		await finish()
		return
	var got:=PackedStringArray()
	dialog.file_selected.connect(func(name:String): got.append(name))
	dialog.current_path=moved
	await process_frame
	dialog.get_ok_button().pressed.emit()
	for frame in 5:
		await process_frame
	check("ファイルダイアログのOK確定",not got.is_empty() and got[0].get_file()==moved.get_file())
	var live:Dictionary=edit.doc.data.events[0].nodes[0].shot
	var paths:Dictionary={"chosen":live.tracks[0].shot.tracks[0].source,"other":live.tracks[1].shot.tracks[0].source}
	check("対象の埋込子だけ更新",String(paths.chosen).get_file()==moved.get_file() and String(paths.other).get_file()==absent.get_file())
	var after:=0
	for issue:Dictionary in edit.doc.asset_issues():
		if issue.get("kind")=="audio" and String(issue.get("path","")).ends_with(absent.get_file()):
			after+=1
	check("残る問題は触っていない子だけ",after==1)
	var single:=false
	for ri in list.item_count:
		var only:Dictionary=list.get_item_metadata(ri)
		if only.get("track_path",[])==["other_child","same_sound"]:
			single=not list.get_item_text(ri).begins_with("［親の帯")
	check("一件だけになれば元の表示",single)
	var open_child:=edit.find_child("StoryCompositionOpen",true,false) as Button
	if not check("親の通常編集から子シーンを開ける",open_child!=null and open_child.is_visible_in_tree()):
		await finish()
		return
	var board:Control=open_child
	while board!=null and not board.has_method("edit_shot"):
		board=board.get_parent() as Control
	if not check("通常シーン編集パネル",board!=null):
		await finish()
		return
	open_child.pressed.emit()
	for _f in 4:
		await process_frame
	var child:Control=board.find_child("StoryCompositionWorkbench",true,false) as Control
	if not check("子シーン専用の通常ダイアログ",child!=null and child.is_visible_in_tree()):
		await finish()
		return
	board=child
	check("選んだ子シーンで直した音源",String(board.shot.tracks[0].get("source","")).get_file()==moved.get_file())
	board.seek(0.10)
	board._play.pressed.emit()
	for i in 4:
		await process_frame
	var player:Variant=board._canvas._playing.get("same_sound")
	var peak:=0.0
	if player is AudioStreamPlayer:
		var samples:AudioStreamPlayback=player.stream.instantiate_playback()
		samples.start(0.95)
		for sample:Vector2 in samples.mix_audio(1.0,256):
			peak=maxf(peak,absf(sample.x))
		samples.stop()
	board.pause()
	check("直した子シーンの正規プレーヤーから有音PCM",peak>0.0001)
	await finish()
