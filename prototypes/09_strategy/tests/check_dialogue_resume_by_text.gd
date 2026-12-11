# #1283：会話の途中で保存したセーブを、行を足し引きした新しい版で読んでも、保存時の台詞へ戻ることを確かめる。
# 文面が見つからなければ会話の頭から再開して知らせる。文面キーのない古いセーブは行番号で従来どおり戻る。
# #1312：話者も残し、別の人が言う同じ文の行へは戻らない。話者キーのない古いセーブは文面だけで探す。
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
	_check(saved.get("dialogue_speaker") == "speaker:番兵", "保存状態に台詞の話者も入る")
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
	legacy.erase("dialogue_speaker")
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
	_check(_latest.get("dialogue_speaker") == "speaker:番兵", "一行の旧形式の会話も話者を残す")
	player.free()
	player = _open(_doc([LINE_1, LINE_2]), {"event": "resume_text", "node": "talk", "context": {},
		"dialogue_index": 0, "dialogue_text": LINE_2})
	_check(player._dialogue_index == 1, "一行の旧形式から複数行の版に変わっても同じ文面へ戻る")
	player.free()

	_check_same_text_other_speaker()
	_check_speaker_by_person()
	_check_legacy_without_speaker()
	_check_empty_speaker()

	print("台詞の文面で再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# #1312 の再現：隊長Aと隊長Bが同じ「了解。」を言う会話で、隊長Bの行で保存する。
func _check_same_text_other_speaker() -> void:
	var player := _open(_talk([_l("隊長A", "了解。"), _l("語り手", "地図を広げた。"), _l("隊長B", "了解。"),
		_l("語り手", "東門へ向かった。")]))
	player._advance_dialogue("talk", 0)
	player._advance_dialogue("talk", 1)
	_check(player._dialogue_index == 2 and _latest.get("dialogue_speaker") == "speaker:隊長B",
		"(f) 保存状態に話者（隊長B）が入る")
	var saved := _latest.duplicate(true)
	player.free()

	# 隊長Bの行だけ削除：隊長Aの「了解。」へ黙って戻らず、会話の頭から再開して知らせる。
	var removed := _talk([_l("隊長A", "了解。"), _l("語り手", "地図を広げた。"), _l("語り手", "東門へ向かった。")])
	var removed_before := removed.duplicate(true)
	var saved_before := saved.duplicate(true)
	player = _open(removed, saved)
	_check(player._dialogue_index == 0 and _has_notice(player), "(f) 隊長Bを消した版では頭から再開して知らせる")
	_check(saved == saved_before and removed == removed_before, "(f) ロードだけでセーブと新版の台本を書き換えない")
	player.free()
	# 頭が隊長Aでない版でも、隊長Aの行を選ばず頭から再開する。
	player = _open(_talk([_l("語り手", "夜が明けた。"), _l("隊長A", "了解。"), _l("語り手", "地図を広げた。"),
		_l("語り手", "東門へ向かった。")]), saved)
	_check(_shown(player) == "夜が明けた。" and player._dialogue_index == 0 and _has_notice(player),
		"(f) 隊長Aの同じ文があっても、そこへは戻らず頭から再開する")
	player.free()

	# 隊長Aが残る版で行を挿入：保存時の行番号に隊長Aの方が近くても、隊長Bの行へ戻る。
	var inserted := _talk([_l("語り手", "夜が明けた。"), _l("隊長A", "了解。"), _l("語り手", "地図を広げた。"),
		_l("語り手", "風が吹いた。"), _l("語り手", "鐘が鳴った。"), _l("隊長B", "了解。"), _l("語り手", "東門へ向かった。")])
	player = _open(inserted, saved)
	_check(player._dialogue_index == 5 and _shown(player) == "了解。" and not _has_notice(player),
		"(f) 行を挿入した版でも隊長Bの「了解。」へ戻る（知らせなし）")
	_check(_latest.get("dialogue_index") == 5 and _latest.get("dialogue_speaker") == "speaker:隊長B",
		"(f) 再開後の状態も隊長Bの行を通知する")
	player._advance_dialogue("talk", 5)
	_check(_shown(player) == "東門へ向かった。", "(f) 次へで隊長Bの後の行へ進む")
	player.free()


# #1312：人材ID（person）のある行は人材IDで話者を見分ける。表示名が変わっても同じ人と分かる。
func _check_speaker_by_person() -> void:
	var player := _open(_talk([_p("captain_a", "了解。"), _l("語り手", "地図を広げた。"), _p("captain_b", "了解。")]))
	player._advance_dialogue("talk", 0)
	player._advance_dialogue("talk", 1)
	_check(_latest.get("dialogue_speaker") == "person:captain_b", "(g) 人材IDのある行は人材IDを話者として残す")
	var saved := _latest.duplicate(true)
	player.free()
	player = _open(_talk([_p("captain_a", "了解。"), _l("語り手", "地図を広げた。")]), saved)
	_check(player._dialogue_index == 0 and _has_notice(player), "(g) 同じ話し手名でも人材IDが違う行には戻らない")
	player.free()
	var renamed := _talk([_l("語り手", "夜が明けた。"), _p("captain_a", "了解。"), _l("語り手", "地図を広げた。"),
		_p("captain_b", "了解。")])
	renamed.nodes[0].lines[3].speaker = "副長"
	player = _open(renamed, saved)
	_check(player._dialogue_index == 3 and not _has_notice(player), "(g) 話し手の名前を変えても人材IDが同じ行へ戻る")
	player.free()


# #1312：話者を残していない古いセーブは、従来どおり文面だけで探す（読めることの互換）。
func _check_legacy_without_speaker() -> void:
	var legacy := {"event": "resume_text", "node": "talk", "context": {}, "dialogue_index": 2, "dialogue_text": "了解。"}
	var legacy_before := legacy.duplicate(true)
	var same := _talk([_l("隊長A", "了解。"), _l("語り手", "地図を広げた。"), _l("隊長B", "了解。")])
	var player := _open(same, legacy)
	_check(player._dialogue_index == 2 and not _has_notice(player), "(h) 話者のない古いセーブも同じ版なら同じ行へ戻る")
	_check(legacy == legacy_before, "(h) 古いセーブを読んでも書き換えない")
	_check(_latest.get("dialogue_speaker") == "speaker:隊長B", "(h) 再開後の状態からは話者も残る")
	player.free()
	player = _open(_talk([_l("隊長A", "了解。"), _l("語り手", "地図を広げた。")]), legacy)
	_check(player._dialogue_index == 0 and not _has_notice(player),
		"(h) 古いセーブは文面だけで探す従来の動き（同じ文面の行へ戻る）")
	player.free()
	var odd := legacy.duplicate(true)
	odd.dialogue_speaker = 3
	player = _open(same, odd)
	_check(player._dialogue_index == 2 and not _has_notice(player), "(h) 話者が文字列でないセーブは話者なしとして読む")
	player.free()


# #1312：話し手の名前が空の行（語りなど）も「話者なし」として見分け、名前のある同じ文の行と区別する。
func _check_empty_speaker() -> void:
	var player := _open(_talk([_l("", "静かになった。"), _l("番兵", "静かになった。")]))
	_check(_latest.get("dialogue_speaker") == "speaker:", "(i) 話し手が空の行は空の話者として残す")
	var saved_empty := _latest.duplicate(true)
	player._advance_dialogue("talk", 0)
	var saved_guard := _latest.duplicate(true)
	player.free()
	player = _open(_talk([_l("番兵", "静かになった。"), _l("語り手", "足した行。"), _l("", "静かになった。")]), saved_empty)
	_check(player._dialogue_index == 2 and not _has_notice(player), "(i) 話し手が空の行へ戻り、番兵の同じ文は選ばない")
	player.free()
	player = _open(_talk([_l("語り手", "足した行。"), _l("", "静かになった。")]), saved_guard)
	_check(player._dialogue_index == 0 and _has_notice(player), "(i) 番兵の行が消えたら、話し手が空の同じ文へは戻らない")
	player.free()


# 話し手の名前と文面だけの台詞の行。
func _l(speaker: String, text: String) -> Dictionary:
	return {"speaker": speaker, "text": text}


# 人材IDつきの台詞の行（話し手の名前は全員「隊長」で、人材IDだけが違う）。
func _p(person: String, text: String) -> Dictionary:
	return {"speaker": "隊長", "person": person, "text": text}


# 行の辞書を並べた会話を作る（作品・場面IDは _doc と同じ）。
func _talk(lines: Array) -> Dictionary:
	return {"id": "resume_text", "name": "再開", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "lines": lines, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}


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
