extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const FIRST := "StoryFrameKeepAlpha"
const SECOND := "StoryFrameClearBuffer"
var board: Board
var passed:=0
var failed:=0


func _initialize()->void:
	_go.call_deferred()


func _check(ok:bool,label:String)->void:
	if ok:
		passed+=1
	else:
		failed+=1
		print("BUFFER_LOCK_FAIL ",label)


func _wait()->void:
	for i in range(3):
		await process_frame


func _fixture(grouped:bool, locked:bool)->Dictionary:
	var portrait:={"id":"target-shape","kind":"frame_clip","layer":1,"start":0.0,"end":4.0,
		"figure":{"type":"四角形","rounded":false},"properties":{"figure_size":40.0,"x":850.0,"y":540.0,"opacity":.5}}
	var buffer:={"id":"copy","kind":"frame_clip","layer":2,"start":0.0,"end":4.0,
		"frame_source":{"type":"frame_buffer","keep_alpha":true,"clear_buffer":false},
		"properties":{"x":960.0,"y":540.0,"opacity":.5}}
	if grouped:
		portrait.band_group="protected-edit-group"
		buffer.band_group="protected-edit-group"
	if locked:
		portrait.locked=true
	return {"duration":5.0,"layer_order":"free","tracks":[portrait,buffer]}


func _controls()->Array[BaseButton]:
	var options:Array[BaseButton]=[]
	options.append(board._fields.find_child(FIRST,true,false) as BaseButton)
	options.append(board._fields.find_child(SECOND,true,false) as BaseButton)
	return options


func _readable_state(options: Array[BaseButton], editable: bool, label: String) -> void:
	var tint := Color.WHITE if editable else Color("777777")
	_check(options[0] != null and options[1] != null and options[0].disabled == not editable
		and options[1].disabled == not editable and options[0].self_modulate.is_equal_approx(tint)
		and options[1].self_modulate.is_equal_approx(tint), label)


func _editing_state(should_allow:bool,label:String)->void:
	var list:=_controls()
	if list[0]==null or list[1]==null:
		_check(false,label+" existing controls available")
		return
	var live:Dictionary=board._current()
	var h0:=int(board.get_edit_history().position)
	var shot:Dictionary=board.shot.duplicate(true)
	_check(live.id=="copy" and board._can_edit_target(live)==should_allow,label+" actual selected framebuffer and expected authorization")
	print("BUFFER_CONTROLS ",label," editable=",board._can_edit_target(live)," disabled=",list[0].disabled,",",list[1].disabled)
	_check(list[0].disabled==not should_allow and list[1].disabled==not should_allow,label+" button enabled state matches group rule")
	_readable_state(list, should_allow, label + " label and checkmark adopt the local UI tint")
	list[0].button_pressed=false
	await _wait()
	list=_controls()
	list[1].button_pressed=true
	await _wait()
	live=board._current()
	var h1:=int(board.get_edit_history().position)
	print("BUFFER_MODEL ",label," α=",live.frame_source.keep_alpha," clear=",live.frame_source.clear_buffer," history=",h0,"→",h1)
	if not should_allow:
		_check(board.shot==shot and h1==h0,label+" locked group cannot change flags or history")
		var visible:=_controls()
		_check(visible[0].button_pressed and not visible[1].button_pressed,label+" rejected stale toggles show original values")
	else:
		_check(not live.frame_source.keep_alpha and live.frame_source.clear_buffer and h1==h0+2,label+" two flags and two ordinary undo steps")
		_check(board.undo_edit(),label+" undo clear")
		await _wait()
		_check(not board._current().frame_source.clear_buffer and not board._current().frame_source.keep_alpha,label+" independent first undo")
		_check(board.undo_edit(),label+" undo keep alpha")
		await _wait()
		_check(board.shot==shot,label+" exact original object model")
		_check(board.redo_edit() and board.redo_edit(),label+" redo both")
		await _wait()
		_check(not board._current().frame_source.keep_alpha and board._current().frame_source.clear_buffer,label+" exact redo flags")
	_check(is_equal_approx(board.time,0.55),label+" same edit clock")


func _go()->void:
	root.size=Vector2i(1200,760)
	board=Board.new()
	root.add_child(board)
	for mode:String in ["ordinary-unrelated-lock","same-group-unlocked","same-group-locked"]:
		var doc:=_fixture(mode!="ordinary-unrelated-lock",mode!="same-group-unlocked")
		_check(Board.Cuts.validate(doc).is_empty(),mode+" valid document")
		board.edit_shot(doc)
		board.select_track(1)
		board.seek(.55)
		await _wait()
		await _editing_state(mode!="same-group-locked",mode)
	var late:=_fixture(true,false)
	board.edit_shot(late)
	board.select_track(1)
	board.seek(.55)
	await _wait()
	var old_options:=_controls()
	_check(old_options[0]!=null and not old_options[0].disabled,"late group lock initial visible control is interactable")
	board.shot.tracks[0].locked=true
	var now:=board.shot.duplicate(true)
	var old_h:=int(board.get_edit_history().position)
	old_options[0].button_pressed=false
	await _wait()
	print("BUFFER_LATE α=",board._current().frame_source.keep_alpha," displayed=",old_options[0].button_pressed," history=",board.get_edit_history().position)
	_check(board.shot==now and board.get_edit_history().position==old_h,"late locked peer does not write state")
	_check(old_options[0].button_pressed,"late denied live control restores truthful display")
	_readable_state(old_options, false, "rejected late lock dims and disables both visible options")
	_check(not old_options[1].button_pressed, "other checked value is not modified by late denial")
	# Exercise the existing layer action (not a direct write) to unlock and rebuild from selection.
	board._layer_action(0, 3, 1)
	await _wait()
	board.select_track(0)
	board.select_track(1)
	await _wait()
	var reopened := _controls()
	_readable_state(reopened, true, "reopening after unlocking restores the normal tint and input")
	_check(reopened[0].button_pressed and not reopened[1].button_pressed,
		"reopening preserves the original values")
	var unlock_history := int(board.get_edit_history().position)
	_check(unlock_history == old_h + 1, "only the explicit layer unlock wrote history")
	reopened[1].button_pressed = true
	await _wait()
	_check(board._current().frame_source.clear_buffer and int(board.get_edit_history().position) == unlock_history + 1,
		"the previously disabled option now writes exactly one step")
	_check(board.undo_edit(), "undo the reopened change")
	await _wait()
	_check(not board._current().frame_source.clear_buffer and board._current().frame_source.keep_alpha
		and is_equal_approx(board.time, .55), "undo restores both flags and the clock")
	board.queue_free()
	await _wait()
	print("フレームバッファの設定と組の施錠：成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(0 if failed==0 else 1)
