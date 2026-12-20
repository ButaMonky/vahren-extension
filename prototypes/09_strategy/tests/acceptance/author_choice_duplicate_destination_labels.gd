# #856：作者の同名表示だけを区別し、選択肢の実ID・遷移を変えない。
extends "res://tests/editor_cutscene_compositions.gd"

func _run() -> void:
	root.size=Vector2i(1280,720)
	root.content_scale_size=Vector2i(1920,1080)
	root.gui_embed_subwindows=true
	var folder=OS.get_environment("TEMP").path_join("dot-856-choice-"+str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(folder)
	var tile=Image.create_empty(24,24,false,Image.FORMAT_RGBA8);tile.fill(BACK)
	tile.save_png(folder.path_join("map.png"))
	var fixture:Dictionary=Loader.load_json("res://data/strategy/city_workshop.json")
	fixture.intro_events={}
	fixture.map_image=folder.path_join("map.png")
	fixture.events=[{"id":"gate","name":"Gate","start":"ask","nodes":[
		{"id":"ask","title":"Where","kind":"choice","text":"Where","options":[
			{"label":"First route","value":"keep-value","next":"east"},{"label":"Other choice","value":"other","next":"unique"}]},
		{"id":"east","title":"Arrival — " + "Long shared scene title ".repeat(5),"kind":"dialogue","text":"Arrived east","next":"done"},
		{"id":"west","title":"Arrival — " + "Long shared scene title ".repeat(5),"kind":"dialogue","text":"Arrived west","next":"done"},
		{"id":"unique","title":"Different","kind":"dialogue","text":"Arrived north","next":"done"},
		{"id":"done","kind":"end","title":"Arrival — " + "Long shared scene title ".repeat(5),"text":"End"}]}]
	var medium_a := "e_field_ownership_mismatch"
	var medium_b := "w_field_ownership_mismatch"
	var long_a := "generated_same_prefix_".repeat(7) + "east" + "_same_suffix".repeat(10)
	var long_b := "generated_same_prefix_".repeat(7) + "west" + "_same_suffix".repeat(10)
	for names: Array in [[medium_a, medium_b], [long_a, long_b]]:
		var extra: Dictionary = fixture.events[0].duplicate(true)
		extra.id = "gate_" + str(fixture.events.size())
		extra.nodes[0].options[0].next = names[0]
		extra.nodes[1].id = names[0]
		extra.nodes[2].id = names[1]
		fixture.events.append(extra)
	var editor=Editor.new()
	editor.initial_data=fixture
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor,"イベントを作る"),"normal event editor"):
		quit(1);return
	var events=editor.get_child(editor.get_child_count()-1)
	var picker:=events.find_child("EventChoiceDestination1",true,false) as OptionButton
	_check(picker!=null and picker.is_visible_in_tree(),"normal picker present")
	var popup:=picker.get_popup()
	picker.show_popup()
	await process_frame
	await RenderingServer.frame_post_draw
	_check(popup.visible and popup.item_count==5,"real popup opened")
	var g:=picker.get_global_rect()
	print("CHOICE856 narrow viewport=",root.get_visible_rect().size," pixels=",root.get_texture().get_image().get_size()," picker=",g," clip=",picker.clip_text)
	var t:Transform2D=root.get_stretch_transform()
	var r:=Rect2(t*g.position,t.basis_xform(g.size))
	var rect:=Rect2(Vector2.ZERO,Vector2(root.get_texture().get_image().get_size()))
	print("CHOICE856 narrow physical=",r," on-screen=",rect.intersection(r))
	_check(rect.intersection(r).has_area() and rect.intersection(r).size.x>100,"real picker renders on narrow desktop")
	var a:=popup.get_item_text(1);var b:=popup.get_item_text(2);var unique:=popup.get_item_text(3)
	print("CHOICE856 menu ",a," | ",b," | ",unique)
	_check(a.begins_with("[east] ") and b.begins_with("[west] ") and a.substr(7)==b.substr(7),
		"only same-kind/same-title entries need a distinct ID before the title")
	_check(unique.ends_with("Different") and not unique.begins_with("["),
		"unique title keeps the existing label")
	_check(popup.get_item_text(4).ends_with(events._event().nodes[4].title) and not popup.get_item_text(4).begins_with("["),
		"same title of a different type keeps the existing label")
	var crop_rect:=Rect2i(Vector2i(r.position+Vector2(8,2)),Vector2i(100,maxi(8,int(r.size.y)-4)))
	var closed:Array[Image]=[]
	popup.hide()
	var original_event:Dictionary=editor.doc.data.events[0].duplicate(true)
	for i in [1,2,3]:
		picker.select(i)
		picker.item_selected.emit(i)
		await process_frame
		var live:Dictionary=editor.doc.data.events[0]
		var selected:Dictionary=live.nodes[0].options[0]
		var target:String=["east","west","unique"][i-1]
		var expected:=original_event.duplicate(true)
		expected.nodes[0].options[0].next=target
		_check(selected.next==target and live==expected,"selected dropdown ID is correct and no other authored field changed")
		_check(picker.get_item_text(picker.selected)==([a,b,unique][i-1]),"closed selected label follows the chosen ID")
		await RenderingServer.frame_post_draw
		if i < 3:
			closed.append(root.get_texture().get_image().get_region(crop_rect))
		var player:=Player.new()
		player.project=editor.doc.data
		root.add_child(player)
		_check(player.begin(live,{}),"same runtime player entry")
		await process_frame
		_check(_press(player,"First route") and player.flow.current_id==target,"ordinary visible choice reaches exact selected ID")
		print("CHOICE856 route ",i," closed=",picker.get_item_text(picker.selected)," runtime=",player.flow.current_id)
		player.queue_free()
		await process_frame
	_check(closed.size()==2 and closed[0].get_data()!=closed[1].get_data(),"short crop of the closed picker visibly distinguishes east from west")
	events.select_event(1)
	await process_frame
	var medium := events.find_child("EventChoiceDestination1", true, false) as OptionButton
	_check(medium.get_item_text(1).begins_with("[%s] " % medium_a) and
		medium.get_item_text(2).begins_with("[%s] " % medium_b), "public-length IDs are shown whole")
	_check(medium.get_popup().get_item_tooltip(1).is_empty() and medium.get_popup().get_item_tooltip(2).is_empty(),
		"ordinary IDs keep the simple label without a tooltip override")
	events.select_event(2)
	await process_frame
	var long_picker := events.find_child("EventChoiceDestination1", true, false) as OptionButton
	long_picker.show_popup()
	await RenderingServer.frame_post_draw
	var long_popup := long_picker.get_popup()
	var labels := [long_popup.get_item_text(1), long_popup.get_item_text(2)]
	_check(labels[0] != labels[1] and labels[0].length() < 175 and labels[1].length() < 175,
		"same prefix and suffix use a limited-width different visible identifier")
	_check(long_popup.get_item_tooltip(1).contains(long_a) and long_popup.get_item_tooltip(2).contains(long_b),
		"popup retains the exact full IDs")
	_check(long_popup.size.x <= int(root.get_visible_rect().size.x),
		"generated long IDs do not push the popup outside the visible width")
	long_popup.hide()
	long_picker.select(2)
	long_picker.item_selected.emit(2)
	_check(editor.doc.data.events[2].nodes[0].options[0].next == long_b and long_picker.tooltip_text.contains(long_b),
		"choosing second long ID retains the exact destination and full closed tooltip")
	events.select_event(0)
	events.select_event(2)
	await process_frame
	long_picker = events.find_child("EventChoiceDestination1", true, false) as OptionButton
	_check(long_picker.selected == 2 and long_picker.get_item_text(1) == labels[0] and long_picker.get_item_text(2) == labels[1]
		and long_picker.tooltip_text.contains(long_b), "long-ID label order and destination survive rebuilding the editor")
	print("CHOICE856 long ids=", [long_a.length(), long_b.length()], " labels=", labels,
		" selected=", long_picker.selected, " physical_max=", root.get_texture().get_image().get_size())
	print("CHECK856 ",_passes,"/",_fails)
	editor.queue_free()
	await process_frame
	_remove(folder)
	quit(int(_fails>0))
