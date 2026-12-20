
extends "res://tests/editor_story_dialogue_controls.gd"

func _run() -> void:
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	var doc := {"id":"dialogue_run","start":"one","nodes":[
		{"id":"one","kind":"dialogue","next":"two","lines":[{"speaker":"案内人","text":"了解。"}]},
		{"id":"two","kind":"dialogue","next":"three","lines":[{"speaker":"門番","text":"了解。"}]},
		{"id":"three","kind":"dialogue","next":"end","lines":[{"speaker":"隊長","text":"門へ進もう。"}]},
		{"id":"end","kind":"end","text":"終了"}]}
	var view := _open(doc,"1229",{},true)
	await process_frame
	_check(view.flow.current_id=="one", "第一場面")
	_accept()
	await process_frame
	_check(view.flow.current_id=="two","実決定で第二場面")
	_accept()
	await process_frame
	_check(view.flow.current_id=="three","実決定で第三場面")
	_button(view,HISTORY).pressed.emit()
	await process_frame
	var window := view.find_child("StoryDialogueHistoryWindow",true,false) as AcceptDialog
	var list := window.find_child("StoryDialogueHistoryList",true,false) as ItemList
	var contents: Array[String] = []
	for index in list.item_count:
		contents.append(list.get_item_text(index))
	_check(list.item_count==3 and "案内人" in contents[0] and "門番" in contents[1] and "隊長" in contents[2],"3場面の同文と話者を順に表示")
	_accept()
	_check(view.flow.current_id=="three","履歴を開いたまま別場面へ進めない")
	window.canceled.emit()
	await process_frame
	_check(view.flow.current_id=="three" and not is_instance_valid(view._history),"会話へ戻る")
	var other := {"id":"other","start":"one","nodes":[
		{"id":"one","kind":"dialogue","next":"end","lines":[{"speaker":"船員","text":"別のイベント。"}]},
		{"id":"end","kind":"end","text":"終了"}]}
	_check(view.begin(other,{}), "同じ画面を別イベントに再利用")
	_button(view,HISTORY).pressed.emit()
	await process_frame
	window = view.find_child("StoryDialogueHistoryWindow",true,false) as AcceptDialog
	list = window.find_child("StoryDialogueHistoryList",true,false) as ItemList
	_check(list.item_count==1 and "船員" in list.get_item_text(0),"別イベントを混ぜない")
	window.canceled.emit()
	await _close(view)
	await _branch_control()
	await _revisit_control()
	print("HIST1229 ",_passed,"/",_passed+_failed," actual=",JSON.stringify(contents))
	quit(int(_failed != 0))


func _branch_control() -> void:
	var doc := {"id":"branch","start":"choice","nodes":[
		{"id":"choice","kind":"choice","text":"どちらへ進みますか？","options":[
			{"label":"東へ","value":"east","next":"east"},
			{"label":"西へ","value":"west","next":"west"}]},
		{"id":"east","kind":"dialogue","next":"join","lines":[{"speaker":"東の門番","text":"入ってよい。"}]},
		{"id":"west","kind":"dialogue","next":"join","lines":[{"speaker":"西の使者","text":"未選択の台詞"}]},
		{"id":"join","kind":"dialogue","next":"end","lines":[{"speaker":"隊長","text":"合流した。"}]},
		{"id":"end","kind":"end","text":"終了"}]}
	var view := _open(doc,"1229_branch",{},true)
	await process_frame
	var east: Button = null
	for node in view.find_children("*","Button",true,false):
		if node.text=="東へ":
			east = node as Button
			break
	if not _check(east!=null and east.is_visible_in_tree(),"実画面に東西の選択"):
		await _close(view)
		return
	east.pressed.emit()
	await process_frame
	_check(view.flow.current_id=="east", "東の台詞にだけ進む")
	_button(view,HISTORY).pressed.emit()
	await process_frame
	var window := view.find_child("StoryDialogueHistoryWindow",true,false) as AcceptDialog
	var rows := window.find_child("StoryDialogueHistoryList",true,false) as ItemList
	_check(rows.item_count==1 and "東の門番" in rows.get_item_text(0),"進んだ東だけを採録")
	window.canceled.emit()
	await process_frame
	_accept()
	await process_frame
	_check(view.flow.current_id=="join","実決定で合流する")
	_button(view,HISTORY).pressed.emit()
	await process_frame
	window = view.find_child("StoryDialogueHistoryWindow",true,false) as AcceptDialog
	rows = window.find_child("StoryDialogueHistoryList",true,false) as ItemList
	var lines: Array[String] = []
	for i in rows.item_count:
		lines.append(rows.get_item_text(i))
	_check(not "\n".join(lines).contains("西の使者"),"合流後も未選択の西は出さない")
	_check(rows.item_count==2 and "東の門番" in lines[0] and "隊長" in lines[1],"合流後に通過した東を保持する")
	print("HIST1229_BRANCH ",JSON.stringify(lines))
	window.canceled.emit()
	await _close(view)


func _revisit_control() -> void:
	var doc := {"id":"revisit","start":"one","nodes":[
		{"id":"one","kind":"dialogue","next":"two","lines":[{"speaker":"門番","text":"一行目。"},{"speaker":"案内人","text":"まだ先の行。"}]},
		{"id":"two","kind":"dialogue","next":"one","lines":[{"speaker":"隊長","text":"右から戻る。"}]}]}
	var view := _open(doc,"1229_revisit",{},true)
	await process_frame
	var first := await _history_rows(view)
	_check(first.size()==1 and "一行目。" in first[0],"まだ表示していない次行は出さない")
	for i: int in 3:
		_accept()
		await process_frame
	_check(view.flow.current_id=="one" and _state.get("dialogue_index")==0,"同じ場面の同じ一行目へ戻る")
	var seen := await _history_rows(view)
	_check(seen.size()==3 and "一行目。" in seen[0] and "まだ先の行。" in seen[1] and "右から戻る。" in seen[2],
		"再訪した同じ一行目は増やさない")
	print("HIST1229_REVISIT ",JSON.stringify(seen))
	await _close(view)


func _history_rows(view: Control) -> Array[String]:
	var out: Array[String] = []
	_button(view,HISTORY).pressed.emit()
	await process_frame
	var window := view.find_child("StoryDialogueHistoryWindow",true,false) as AcceptDialog
	if window == null:
		return out
	var rows := window.find_child("StoryDialogueHistoryList",true,false) as ItemList
	for i in rows.item_count:
		out.append(rows.get_item_text(i))
	window.canceled.emit()
	await process_frame
	return out
