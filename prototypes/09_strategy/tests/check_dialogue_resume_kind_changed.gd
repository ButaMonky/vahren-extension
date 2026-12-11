# #1313：会話の2行目で保存したセーブを、同じ場面IDが会話以外（結末・選択肢・戦闘・演出）に変わった新しい版で読むと、
# 黙って切り替えず、その場面の頭を表示して上部に知らせることを確かめる。
# 種類が同じ会話の再開（#1283 #1312）、会話以外の場面の通常の再開、新規開始は従来どおり。ロードでファイルを書かない。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const LINE_1 := "地図を確認した。"
const LINE_2 := "西門を開けよう。"
const LINE_3 := "ここで待ってくれ。"
const NEW_ENDING := "新しい版の結末。"
const WORK_DIR := "user://check_dialogue_resume_kind_changed"
var _passed := 0
var _failed := 0
var _latest := {}
var _finished := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 旧版：3行の会話の2行目を表示したところで保存する。
	var player := _open(_old_doc())
	player._advance_dialogue("talk", 0)
	var saved := _latest.duplicate(true)
	_check(saved.get("node") == "talk" and saved.get("dialogue_index") == 1 and saved.get("dialogue_text") == LINE_2,
		"旧版の2行目で保存する")
	player.free()

	_check_end(saved)
	_check_choice(saved)
	_check_battle(saved)
	_check_shot(saved)
	_check_same_kind(saved)
	_check_other_kind_resume()
	_check_new_start_and_missing(saved)
	_check_files(saved)

	print("会話が別の種類になった版での再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# (a) 同じ場面IDが結末に変わった版：知らせを出して結末を表示する。勝手に閉じたり次章へ進んだりしない。
func _check_end(saved: Dictionary) -> void:
	var doc := _replaced({"id": "talk", "kind": "end", "text": NEW_ENDING})
	var doc_before := doc.duplicate(true)
	var saved_before := saved.duplicate(true)
	_finished = 0
	var player := _open(doc, saved)
	_check(player.flow.current_id == "talk" and _has_text(player, NEW_ENDING), "(a) 結末に変わった版は結末を表示する")
	_check(_has_kind_notice(player), "(a) 会話を再開できなかったことを上部で知らせる")
	_check(not _has_dialogue_notice(player), "(a) 台詞の知らせ（#1283）とは別の知らせ")
	_check(_finished == 0 and _button(player, "閉じる") != null, "(a) 勝手に閉じず「閉じる」を待つ")
	_check(not _latest.has("dialogue_index") and not _latest.has("dialogue_text") and _latest.get("node") == "talk",
		"(a) 再開後の状態は会話の行を持たない（結末の場面として通知）")
	_check(saved == saved_before and doc == doc_before, "(a) ロードだけでセーブと新版の台本を書き換えない")
	player.free()


# (b) 選択肢に変わった版：知らせを出して選択肢を表示する。選ぶと次の場面で知らせが消える。
func _check_choice(saved: Dictionary) -> void:
	var doc := _replaced({"id": "talk", "kind": "choice", "text": "どちらへ行く？",
		"options": [{"label": "西へ", "value": "west", "next": "end"}, {"label": "東へ", "value": "east", "next": "end"}]})
	var player := _open(doc, saved)
	_check(_has_text(player, "どちらへ行く？") and _button(player, "西へ") != null, "(b) 選択肢に変わった版は選択肢を表示する")
	_check(_has_kind_notice(player), "(b) 選択肢でも知らせる")
	_button(player, "西へ").pressed.emit()
	_check(player.flow.current_id == "end" and not _has_kind_notice(player), "(b) 選んで次の場面へ進むと知らせは消える")
	player.free()

	# 行番号だけの古いセーブ（#1283 より前）でも同じく知らせる。
	var legacy := saved.duplicate(true)
	legacy.erase("dialogue_text")
	legacy.erase("dialogue_speaker")
	player = _open(doc, legacy)
	_check(_button(player, "西へ") != null and _has_kind_notice(player), "(b) 行番号だけの古いセーブでも知らせる")
	player.free()


# (c) 戦闘に変わった版：知らせを出して戦闘の場面（出撃の案内）を表示する。
func _check_battle(saved: Dictionary) -> void:
	var doc := _replaced({"id": "talk", "kind": "battle", "base": "west", "text": "西の砦へ出撃せよ。",
		"win": "end", "lose": "end"})
	var player := _open(doc, saved)
	_check(_has_text(player, "西の砦へ出撃せよ。") and _button(player, "戦略地図へ") != null, "(c) 戦闘に変わった版は戦闘の場面を表示する")
	_check(_has_kind_notice(player), "(c) 戦闘でも知らせる")
	player.free()


# (d) 演出に変わった版：知らせを出して演出を最初から再生する。演出を終えると知らせは消える。
func _check_shot(saved: Dictionary) -> void:
	var doc := _replaced({"id": "talk", "kind": "shot", "title": "差し替えた演出", "next": "end",
		"shot": {"duration": 9.0, "tracks": [], "markers": [{"time": 2.0, "name": "合図", "kind": "stop"}]}})
	var player := _open(doc, saved)
	_check(player._shot_active and player._clock == 0.0 and not player._stop_state.waiting, "(d) 演出に変わった版は演出の最初から再生する")
	_check(_has_kind_notice(player), "(d) 演出でも知らせる")
	_check(player.get_node_or_null("ScenarioShotResumeNotice") == null, "(d) クリック待ちの知らせ（#1281）は出さない")
	player._process(10.0)
	_check(player._clock == 2.0 and player._stop_state.waiting, "(d) 最初からの再生では2秒の待ちで普通に止まる")
	player._continue_shot()
	player._process(10.0)
	_check(player.flow.current_id == "end" and not _has_kind_notice(player), "(d) 演出を終えると知らせは消える")
	player.free()


# (e) 種類が同じ会話：#1283 の文面での再開は変わらず、種類の知らせも出さない。
func _check_same_kind(saved: Dictionary) -> void:
	var player := _open(_old_doc(), saved)
	_check(_shown(player) == LINE_2 and player._dialogue_index == 1, "(e) 同じ版の会話は2行目へ戻る")
	_check(not _has_kind_notice(player) and not _has_dialogue_notice(player), "(e) 同じ版では知らせを出さない")
	player.free()
	var removed := _old_doc()
	removed.nodes[0].lines.remove_at(0)
	player = _open(removed, saved)
	_check(_shown(player) == LINE_2 and player._dialogue_index == 0 and not _has_kind_notice(player),
		"(e) 1行削除した版でも同じ台詞へ戻り、種類の知らせは出さない")
	player.free()
	var changed := _old_doc()
	changed.nodes[0].lines[1].text = "東門を開けよう。"
	player = _open(changed, saved)
	_check(player._dialogue_index == 0 and _has_dialogue_notice(player) and not _has_kind_notice(player),
		"(e) 台詞が見つからないときは従来の台詞の知らせだけを出す")
	player.free()


# (f) 会話以外の場面で保存した通常の再開（選択肢待ち・演出のクリック待ち・結末）は変わらない。
func _check_other_kind_resume() -> void:
	var doc := {"id": "resume_kind", "name": "再開", "start": "pick", "nodes": [
		{"id": "pick", "kind": "choice", "text": "どちらへ行く？",
			"options": [{"label": "西へ", "value": "west", "next": "shot"}, {"label": "東へ", "value": "east", "next": "end"}]},
		{"id": "shot", "kind": "shot", "title": "合図の演出", "next": "end",
			"shot": {"duration": 9.0, "tracks": [], "markers": [{"time": 2.0, "name": "合図", "kind": "stop"}]}},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	var player := _open(doc)
	var choice_save := _latest.duplicate(true)
	_check(choice_save.get("node") == "pick" and not choice_save.has("dialogue_index"), "(f) 選択肢待ちの状態に会話の行は入らない")
	_button(player, "西へ").pressed.emit()
	player._process(10.0)
	var shot_save := _latest.duplicate(true)
	_check(shot_save.get("node") == "shot" and shot_save.shot_clock.waiting, "(f) 演出のクリック待ちで保存する")
	player.free()

	player = _open(doc, choice_save)
	_check(_button(player, "西へ") != null and not _has_kind_notice(player), "(f) 選択肢待ちの再開は知らせなし")
	player.free()
	player = _open(doc, shot_save)
	_check(player._stop_state.to_dict() == shot_save.shot_clock and not _has_kind_notice(player)
		and player.get_node_or_null("ScenarioShotResumeNotice") == null, "(f) 演出のクリック待ちの再開は保存どおりで知らせなし")
	player.free()
	player = _open(doc, {"event": "resume_kind", "node": "end", "context": {}})
	_check(_has_text(player, "終わり") and not _has_kind_notice(player), "(f) 結末での再開も知らせなし")
	player.free()


# (g) 新規開始は知らせなし。場面IDそのものが無い版は従来どおり読めないと示す（知らせは出さない）。
func _check_new_start_and_missing(saved: Dictionary) -> void:
	var player := _open(_replaced({"id": "talk", "kind": "end", "text": NEW_ENDING}))
	_check(_has_text(player, NEW_ENDING) and not _has_kind_notice(player), "(g) 新版のはじめからは知らせなしで結末を表示する")
	player.free()
	var missing := {"id": "resume_text", "name": "再開", "start": "other", "nodes": [
		{"id": "other", "kind": "end", "text": "別の結末"}]}
	player = Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	_check(not player.begin(missing, {}, saved), "(g) 場面IDが無い版は従来どおり読み込めない")
	_check(player.flow.problem == "前に止めた場面を読み込めませんでした。" and not _has_kind_notice(player),
		"(g) 場面IDが無いときは従来の案内だけ")
	player.free()


# (h) ファイルから読む流れ：旧セーブと新版の作品をファイルに置き、読み込んで開いてもファイルを書き換えない。
func _check_files(saved: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(WORK_DIR)
	var save_path := WORK_DIR + "/save_f5.json"
	var work_path := WORK_DIR + "/work_v2.json"
	var receipt_path := WORK_DIR + "/read_lines.cfg"
	for path in [save_path, work_path, receipt_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_write(save_path, JSON.stringify(saved))
	_write(work_path, JSON.stringify(_replaced({"id": "talk", "kind": "end", "text": NEW_ENDING})))
	var save_sha := FileAccess.get_sha256(save_path)
	var work_sha := FileAccess.get_sha256(work_path)
	var loaded_save: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	var loaded_work: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work_path))
	var player := Player.new()
	player.dialogue_receipt_path = receipt_path  # 既読の記録も試験用の場所へ（会話を表示しなければ書かない）
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(loaded_work, {}, loaded_save), "(h) ファイルから読んだ旧セーブと新版で開ける")
	_check(_has_text(player, NEW_ENDING) and _has_kind_notice(player), "(h) ファイルからでも知らせて結末を表示する")
	player.free()
	_check(FileAccess.get_sha256(save_path) == save_sha and FileAccess.get_sha256(work_path) == work_sha,
		"(h) ロードで旧セーブと新版のファイルを書き換えない")
	_check(not FileAccess.file_exists(receipt_path), "(h) ロードで既読の記録ファイルも作らない")
	for path in [save_path, work_path]:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(WORK_DIR)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# 旧版：3行の会話のあと結末。
func _old_doc() -> Dictionary:
	var lines: Array = []
	for text: String in [LINE_1, LINE_2, LINE_3]:
		lines.append({"speaker": "番兵", "text": text})
	return {"id": "resume_text", "name": "再開", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "lines": lines, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}


# 新版：同じ作品・場面ID「talk」を別の種類の場面に置き換える。
func _replaced(node: Dictionary) -> Dictionary:
	return {"id": "resume_text", "name": "再開", "start": "talk", "nodes": [node,
		{"id": "end", "kind": "end", "text": "終わり"}]}


# 既読の記録ファイルを書かずに開く（戦闘の場面は試遊の分岐ボタンでなく本番の表示にする）。
func _open(doc: Dictionary, previous: Dictionary = {}) -> Control:
	var player := Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	player.finished.connect(func(): _finished += 1)
	_check(player.begin(doc, {}, previous), "場面を開く")
	player.set_process(false)
	return player


# 画面に出ている台詞の文面。
func _shown(player: Control) -> String:
	var label := player.find_child("ScenarioDialogueText", true, false) as Label
	return "" if label == null or label.is_queued_for_deletion() else label.text


# 画面のどこかにこの文字のラベルがあるか（消える途中のものは除く）。
func _has_text(player: Control, text: String) -> bool:
	for node: Node in player.find_children("*", "Label", true, false):
		if not node.is_queued_for_deletion() and (node as Label).text == text:
			return true
	return false


# この文字のボタン（消える途中のものは除く）。
func _button(player: Control, title: String) -> Button:
	for node: Node in player.find_children("*", "Button", true, false):
		if not node.is_queued_for_deletion() and (node as Button).text == title:
			return node as Button
	return null


# #1313 の知らせ（場面の種類が変わった）が上部に出ているか。
func _has_kind_notice(player: Control) -> bool:
	var notice := player.get_node_or_null("ScenarioKindResumeNotice")
	if notice == null or notice.is_queued_for_deletion() or not is_instance_valid(player._shot_notice):
		return false
	var label := notice.get_child(0) as Label
	return label != null and label.text == Player.TEXT_KIND_RESUME_FROM_TOP


# #1283 の台詞の知らせが出ているか。
func _has_dialogue_notice(player: Control) -> bool:
	for node: Node in player.find_children("ScenarioDialogueResumeNotice", "Label", true, false):
		if not node.is_queued_for_deletion() and (node as Label).text == Player.TEXT_RESUME_FROM_TOP:
			return true
	return false


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("失敗：" + label)
