# 帯の終了コマからの追加だけを検査する。元のメニュー構成・画像試験は別スクリプト。
extends "res://tests/editor_issue_1645_add_current.gd"

const CURRENT_MEDIA := "現在のフレームにメディアオブジェクトを追加"
var fixture: Control
var case_count := 0


func _frames() -> void:
	await process_frame
	await process_frame


func _key(host: Viewport, code: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.pressed = down
		host.push_input(e, true)


func _act_popup(menu: PopupMenu, index: int, observed: Array[int]) -> void:
	menu.index_pressed.connect(func(candidate: int) -> void:
		if candidate == index:
			observed[1] += 1)
	menu.window_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ENTER:
			observed[0] += 1)
	menu.set_focused_item(index)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	menu.get_parent().get_window().push_input(enter, true)


func _new_text(id: String, row: int, a: float, b: float) -> Dictionary:
	return {"id":id,"kind":"text","layer":row,"start":a,"end":b,"properties":{"text":id}}


func _case(width: int, mode: String, row: int, frame: int, expected: bool, reserve_before_confirm := false) -> void:
	var line: Control = fixture._timeline
	line._focus_layer(row)
	fixture.seek(frame/60.0)
	var state: Dictionary = fixture.shot.duplicate(true)
	var history: int = fixture.get_edit_history().position
	var label := "%d/%s " % [width,mode]
	var bar := fixture.find_child("StoryMainMenu",true,false)
	var button := bar.get_child(1) as MenuButton
	_check(button != null and button.is_visible_in_tree(), label+"編集ボタンの実入口")
	var opens := [0]
	var probe := func() -> void: opens[0] += 1
	var edit := button.get_popup()
	edit.about_to_popup.connect(probe)
	# 編集トップを開く部分はセットアップ。項目決定は実Window入力で検査。
	button.show_popup()
	await create_timer(0.065).timeout
	await _frames()
	edit.about_to_popup.disconnect(probe)
	if not edit.visible or opens[0] != 1:
		_check(false,label+"実編集Popupが開く")
		if edit.visible:
			edit.hide()
		return
	var command := _index(edit,CURRENT_MEDIA)
	if command < 0 or edit.is_item_disabled(command):
		_check(false,label+"現在フレーム項目")
		edit.hide()
		return
	var edit_event: Array[int] = [0,0]
	_act_popup(edit,command,edit_event)
	await _frames()
	var popup := fixture.find_child("StoryCurrentAddMenu",true,false) as PopupMenu
	_check(edit_event == [1,1] and popup != null and popup.visible and not edit.visible,
		label+"実Enterから専用Popupがひとつ開く")
	if popup == null or not popup.visible:
		print("FIXTURE_MENU_SETUP_MISS ", label, " ingress=",edit_event, " edit_visible=",edit.visible)
		if edit.visible:
			edit.hide()
		await _frames()
		return
	var index := _index(popup,"テキスト")
	_check(index >= 0,label+"テキスト項目")
	if index < 0:
		popup.hide()
		return
	var enabled := not popup.is_item_disabled(index)
	_check(enabled == expected,label+"期待する現在コマの有効状態")
	var place_event: Array[int] = [0,0]
	var added: Dictionary = {}
	var roundtrip := false
	if enabled and reserve_before_confirm:
		# 表示後から確定までの間に、同段の配置条件だけを変える。
		fixture.shot.layer_locks[str(row)] = true
		var reserved_state: Dictionary = fixture.shot.duplicate(true)
		_act_popup(popup, index, place_event)
		await _frames()
		_check(place_event == [1, 1] and (not is_instance_valid(popup) or not popup.visible),
			label + "有効だった項目から実Enterが1回届く")
		_check(fixture.shot == reserved_state and fixture.get_edit_history().position == history,
			label + "確定時の段予約を再確認し、帯も履歴も変更しない")
		fixture.shot.layer_locks.erase(str(row))
	elif enabled:
		_act_popup(popup,index,place_event)
		await _frames()
		var _current := fixture._current() as Dictionary
		added = {"id":_current.get("id",""),"kind":_current.get("kind",""),
			"start":_current.get("start",-1.0),"end":_current.get("end",-1.0),"layer":_current.get("layer",0)}
		var after: Dictionary = fixture.shot.duplicate(true)
		_check(place_event == [1,1] and (not is_instance_valid(popup) or not popup.visible),
			label+"実Enterで追加callback1・自閉")
		_check(added.kind=="text" and added.layer==row and is_equal_approx(added.start,frame/60.0)
			and is_equal_approx(added.end,3.0) and fixture.Cuts.validate(fixture.shot).is_empty()
			and fixture.shot.tracks.size() == state.tracks.size() + 1
			and fixture.shot.tracks.filter(func(track: Dictionary) -> bool: return track.id != added.id) == state.tracks
			and fixture.get_edit_history().position == history + 1,
			label+"同段・次帯に接して重ならない追加と履歴1")
		line.grab_focus()
		_key(root, KEY_Z, true)
		await _frames()
		var undone: bool = fixture.shot==state and fixture.get_edit_history().position==history
		_key(root, KEY_Y, true)
		await _frames()
		roundtrip = undone and fixture.shot==after and fixture.get_edit_history().position==history+1
		_check(roundtrip,label+"実Ctrl+Z/Yで一回ずつ往復")
		_key(root, KEY_Z,true)
		await _frames()
	else:
		_key(popup.get_parent().get_window(),KEY_ESCAPE)
		await _frames()
		_check(not is_instance_valid(popup) or not popup.visible,label+"無効時は追加せずに閉じる")
	_check(fixture.shot == state and fixture.get_edit_history().position==history,
		label+"無効時または取消後に全作品・履歴が同じ")
	var timing := float(frame)/60.0
	var record := {"width":width,"mode":mode,"row":row,"frame":frame,"time":timing,
		"enabled":enabled,"want":expected,"edit_ingress":edit_event,"add_ingress":place_event,
		"played":fixture._playing,"added":added,"undo_redo":roundtrip,"restored":fixture.shot==state}
	print("ENDPOINT_CASE ",JSON.stringify(record))
	case_count += 1


func _run() -> void:
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	var fit := root.get_node_or_null("ScreenFit")
	if fit and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size=extent
		root.content_scale_size=extent
		fixture=Board.new()
		root.add_child(fixture)
		fixture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fixture.edit_shot({"duration":5.0,"layer_order":"free","layer_names":{"3":"間","4":"接","5":"予約"},
			"layer_locks":{"5":true},"tracks":[_new_text("A",3,0.0,2.0),_new_text("B",3,3.0,4.0),
			_new_text("C",4,0.0,2.0),_new_text("D",4,2.0,4.0)]})
		await _frames()
		_check(fixture.Cuts.validate(fixture.shot).is_empty(),"開始場面の有効性")
		var hit: int = fixture.Layers.track_at(fixture.shot, 3, 2.0)
		_check(hit >= 0 and fixture.shot.tracks[hit].id == "A", "汎用track_atは終了コマの帯Aを引き続き指す")
		_check(fixture.Layers.free_span(fixture.shot, 3, 5.0, 3.0).is_empty(), "場面末尾には追加できない")
		var gap: PackedFloat64Array = fixture.Layers.free_span(fixture.shot, 3, 2.995, 8.0)
		_check(gap == PackedFloat64Array([2.995, 3.0]) and gap[1] - gap[0] < fixture.TRACK_MIN_LENGTH,
			"希望の長い区間でも次の帯で切り、置けない極短の隙間は広げない")
		for item: Array in [["exact",3,120,true],["after",3,121,true],["inside",3,119,false],
			["next_start",3,180,false],["continuous",4,120,false],["reserved",5,120,false]]:
			await _case(extent.x,item[0],item[1],item[2],item[3])
		await _case(extent.x, "reserved_after_open", 3, 121, true, true)
		fixture.free()
		await _frames()
	_check(case_count == 14, "全14の実入出力を採取")
	print("現在位置の終了境界 成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(int(failed>0))
