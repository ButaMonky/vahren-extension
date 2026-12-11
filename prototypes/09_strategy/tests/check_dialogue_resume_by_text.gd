# #1283：会話の途中で保存したセーブを、行を足し引きした新しい版で読んでも、保存時の台詞へ戻ることを確かめる。
# 文面が見つからなければ会話の頭から再開して知らせる。文面キーのない古いセーブは行番号で従来どおり戻る。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const LINE_1 := "地図を確認した。"
const LINE_2 := "西門を開けよう。"
const LINE_3 := "ここで待ってくれ。"
var _passed := 0
var _failed := 0
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 旧版：3行の会話の2行目を表示したところで保存する。
	var old_doc := _doc([LINE_1, LINE_2, LINE_3])
	var player := _open(old_doc)
	player._advance_dialogue("talk", 0)
	_check(_shown(player) == LINE_2, "旧版で2行目を表示")
	var saved := _latest.duplicate(true)
	_check(saved.get("dialogue_index") == 1 and saved.get("dialogue_text") == LINE_2,
		"保存状態に行番号と台詞の文面が入る")
	player.free()

	# (a) 新版で1行目だけ削除：文面で同じ台詞へ戻り、続きも飛ばさない。
	var removed := _doc([LINE_2, LINE_3])
	var removed_before := removed.duplicate(true)
	var saved_before := saved.duplicate(true)
	player = _open(removed, saved)
	_check(_shown(player) == LINE_2 and player._dialogue_index == 0, "(a) 1行削除した新版でも「西門を開けよう。」に戻る")
	_check(not _has_notice(player), "(a) 見つかったときは知らせを出さない")
	_check(saved == saved_before and removed == removed_before, "(a) ロードだけでセーブと新版の台本を書き換えない")
	player._advance_dialogue("talk", 0)
	_check(_shown(player) == LINE_3, "(a) 次へで「ここで待ってくれ。」へ進む")
	player.free()

	# (b) 先頭に1行追加：追加行を挟んでも同じ文面へ戻る。
	player = _open(_doc(["新しく足した行。", LINE_1, LINE_2, LINE_3]), saved)
	_check(_shown(player) == LINE_2 and player._dialogue_index == 2, "(b) 先頭に1行足した新版でも同じ台詞へ戻る")
	_check(_latest.get("dialogue_index") == 2 and _latest.get("dialogue_text") == LINE_2,
		"(b) 再開後の状態は新版の行番号と文面を通知する")
	player.free()

	# (c) 同じ文面が複数：保存時の行番号（1）に最も近い行へ戻る。
	player = _open(_doc([LINE_2, LINE_1, LINE_3, LINE_2]), saved)
	_check(_shown(player) == LINE_2 and player._dialogue_index == 0, "(c) 同じ文面が重複するときは保存時の行番号に最も近い行")
	player.free()
	player = _open(_doc([LINE_1, LINE_3, LINE_2, "間の行。", "間の行。", LINE_2]), saved)
	_check(player._dialogue_index == 2, "(c) 後ろにも同じ文面があるとき、近い方を選ぶ")
	player.free()
	var tie := saved.duplicate(true)
	tie.dialogue_index = 2
	player = _open(_doc([LINE_1, LINE_2, LINE_3, LINE_2]), tie)
	_check(player._dialogue_index == 1, "(c) 同じ近さなら前の行（未読を飛ばさない側）")
	player.free()

	# (d) 文面が見つからない：場面の頭から再開して知らせる。
	player = _open(_doc([LINE_1, "東門を開けよう。", LINE_3]), saved)
	_check(_shown(player) == LINE_1 and player._dialogue_index == 0, "(d) 文面が見つからなければ会話の頭から再開")
	_check(_has_notice(player), "(d) 頭から再開したことを画面で知らせる")
	player._advance_dialogue("talk", 0)
	_check(_shown(player) == "東門を開けよう。" and not _has_notice(player), "(d) 次の行では知らせを消す")
	player.free()

	# (e) 文面キーのない古いセーブ：行番号で従来どおり戻る（新版で1行削除なら行番号1＝3行目）。
	var legacy := saved.duplicate(true)
	legacy.erase("dialogue_text")
	player = _open(old_doc, legacy)
	_check(_shown(player) == LINE_2 and not _has_notice(player), "(e) 古いセーブを同じ版で読むと2行目へ戻る")
	player.free()
	player = _open(removed, legacy)
	_check(_shown(player) == LINE_3 and player._dialogue_index == 1 and not _has_notice(player),
		"(e) 古いセーブは新版でも従来どおり行番号で戻る（知らせなし）")
	player.free()
	player = _open(_doc([LINE_1]), legacy)
	_check(_shown(player) == LINE_1, "(e) 行が減った版では残る最後の行まで戻す（従来の動き）")
	player.free()

	# 一行だけの旧形式の会話（lines なし）でも文面を残し、同じ文面へ戻る。
	var single := {"id": "resume_text", "name": "再開", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "speaker": "番兵", "text": LINE_2, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	player = _open(single)
	_check(_latest.get("dialogue_text") == LINE_2, "一行の旧形式の会話も文面を残す")
	player.free()
	player = _open(_doc([LINE_1, LINE_2]), {"event": "resume_text", "node": "talk", "context": {},
		"dialogue_index": 0, "dialogue_text": LINE_2})
	_check(player._dialogue_index == 1, "一行の旧形式から複数行の版に変わっても同じ文面へ戻る")
	player.free()

	print("台詞の文面で再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 同じ作品・場面IDの会話を、行の文面だけ変えて作る。
func _doc(texts: Array) -> Dictionary:
	var lines: Array = []
	for text: String in texts:
		lines.append({"speaker": "番兵", "text": text})
	return {"id": "resume_text", "name": "再開", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "lines": lines, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}


# 既読の記録ファイルを書かない試遊として開く。
func _open(doc: Dictionary, previous: Dictionary = {}) -> Control:
	var player := Player.new()
	player.preview = true
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(doc, {}, previous), "会話を開く")
	player.set_process(false)
	return player


# 画面に出ている台詞の文面。
func _shown(player: Control) -> String:
	var label := player.find_child("ScenarioDialogueText", true, false) as Label
	return "" if label == null or label.is_queued_for_deletion() else label.text


# 頭から再開した知らせが画面に出ているか。
func _has_notice(player: Control) -> bool:
	for node: Node in player.find_children("ScenarioDialogueResumeNotice", "Label", true, false):
		if not node.is_queued_for_deletion() and (node as Label).visible \
				and (node as Label).text == Player.TEXT_RESUME_FROM_TOP:
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("失敗：" + label)
	return ok
