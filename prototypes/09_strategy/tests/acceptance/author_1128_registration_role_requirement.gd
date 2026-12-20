
extends SceneTree

const Registration := preload("res://scripts/strategy/game_registration_editor.gd")
var good := 0
var bad := 0

func _initialize() -> void:
	run.call_deferred()

func chk(value: bool, title: String) -> void:
	good += int(value)
	bad += int(not value)
	print("ROLE1128 ", "ok " if value else "bad ",title)

func run() -> void:
	root.gui_embed_subwindows = true
	root.size=Vector2i(1366,768)
	root.content_scale_size=root.size
	var fit := root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var form := Registration.new()
	root.add_child(form)
	form.popup_centered()
	await process_frame
	form._title_field.text="役割選択"
	var tmp := "user://role1128-%s-%s" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(tmp)
	form._destination.text=ProjectSettings.globalize_path(tmp)
	var add := form.find_child("GameRegistrationAddScenario",true,false) as Button
	var notice:=form.find_child("GameRegistrationRoleRequirement",true,false) as Label
	chk(notice!=null and notice.is_visible_in_tree() and not "未入力" in notice.text, "未追加0件では誤って不足を示さない")
	form.get_ok_button().pressed.emit()
	await process_frame
	chk("1つ以上追加" in form._problem.text and DirAccess.get_directories_at(tmp).is_empty(),"未追加の書き出しは既存拒否")
	form._scenario_path.text="res://data/strategy/wanderer_snow_trial.json"
	add.pressed.emit()
	await process_frame
	var first := form._role_inputs[0].id_field as LineEdit
	edit(first,"first_role")
	var person := form._role_inputs.filter(func(entry: Dictionary): return entry.row.kind=="person")[0].id_field as LineEdit
	edit(person,"person_first")
	form._scenario_path.text="res://data/strategy/rebuilt_pass.json"
	add.pressed.emit()
	await process_frame
	var first_caption:=form._scenarios[0].name as String
	var other_caption:=form._scenarios[1].name as String
	var message := notice.text if notice else ""
	chk(form._problem.text.is_empty() and notice!=null and notice.is_visible_in_tree() and "シナリオごと" in message and other_caption in message and not first_caption in message,"書出し前に二つ目だけの役割未入力を表示: "+message)
	form._scenario_picker.select(0)
	form._scenario_picker.item_selected.emit(0)
	await process_frame
	chk(form._role_inputs[0].id_field.text=="first_role","通常の切替後も一つ目の入力を維持")
	chk(notice!=null and other_caption in notice.text and not first_caption in notice.text and "役割未入力" in form._scenario_picker.get_item_text(1),"未入力の別シナリオを開かなくても案内できる")
	form.get_ok_button().pressed.emit()
	await process_frame
	chk(other_caption in form._problem.text and DirAccess.get_directories_at(tmp).is_empty(),"既存検査が二つ目を示し出力しない: "+form._problem.text)
	form._scenario_picker.select(1)
	form._scenario_picker.item_selected.emit(1)
	await process_frame
	chk("役割未入力" in form._scenario_picker.get_item_text(1),"選択した未入力項目に一覧の目印がある")
	var incomplete := form.build_draft()
	chk(other_caption in incomplete.problem and "役割未入力" in form._scenario_picker.get_item_text(1),"下書き検査の後にも選択中の目印を保持")
	form.get_ok_button().pressed.emit()
	await process_frame
	chk(other_caption in form._problem.text and "役割未入力" in form._scenario_picker.get_item_text(1)
		and DirAccess.get_directories_at(tmp).is_empty(),"選択中の未入力で出力拒否後も目印を保持")
	edit(form._role_inputs[0].id_field,"second_role")
	var ready := form.build_draft()
	chk(ready.problem.is_empty() and ready.draft.scenarios.size()==2 and ready.draft.scenarios[0].factions.has("first_role") and ready.draft.scenarios[1].factions.has("second_role"),"有効な2本は各役割へ対応")
	chk(not is_instance_valid(notice) or not "未入力" in notice.text,"入力すると未入力の案内を解除")
	if form._role_inputs.size()>1:
		edit(form._role_inputs[1].id_field,"second_role")
		var duplicate := form.build_draft()
		chk("重複" in duplicate.problem,"既存の同一シナリオ内の重複拒否を維持")
		edit(form._role_inputs[1].id_field,"")
	form._scenario_path.text="res://data/strategy/bridge_repair.json"
	add.pressed.emit()
	await process_frame
	edit(form._scenario_name,"長い題名の登録対象".repeat(10))
	var after_long := notice.text if notice else ""
	chk(form._scenarios.size()==3 and "長い題名" in after_long and "…" in after_long
		and after_long.length()<140 and not first_caption in after_long and not other_caption in after_long,
		"3本のうち未入力の長名だけを短く表示")
	if is_instance_valid(notice):
		await RenderingServer.frame_post_draw
		var visible_pos := notice.get_screen_position() - Vector2(form.position)
		chk(Rect2(Vector2.ZERO,Vector2(form.size)).has_point(visible_pos)
			and Rect2(Vector2.ZERO,Vector2(form.size)).has_point(visible_pos+notice.size-Vector2.ONE),
			"長名の案内が登録窓内に収まる")
	else:
		chk(false,"長名の案内が登録窓内に収まる")
	form.get_ok_button().pressed.emit()
	await process_frame
	chk("長い題名" in form._problem.text and DirAccess.get_directories_at(tmp).is_empty(),"3本目の不足でも生成しない")
	edit(form._role_inputs[0].id_field,"third_role")
	var final_draft := form.build_draft()
	chk(final_draft.problem.is_empty() and final_draft.draft.scenarios.size()==3
		and final_draft.draft.scenarios[0].factions.has("first_role") and final_draft.draft.scenarios[0].persons.has("person_first")
		and final_draft.draft.scenarios[2].factions.has("third_role"),"勢力と人材を維持した3シナリオ")
	form.get_ok_button().pressed.emit()
	await process_frame
	await process_frame
	var files := DirAccess.get_directories_at(tmp)
	var done := root.find_child("GameRegistrationDone",true,false) as AcceptDialog
	chk(not form.visible and done!=null and files.size()==1 and FileAccess.file_exists(tmp.path_join(files[0]).path_join("game.json")),"3本分を隔離先へ実際に書き出せる: "+form._problem.text+" "+JSON.stringify(files))
	print("ROLE1128_RESULT ",good,"/",good+bad)
	quit(int(bad>0))

func edit(field: LineEdit, value: String) -> void:
	field.text=value
	field.text_changed.emit(value)
