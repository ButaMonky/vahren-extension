# #1281：演出のクリック待ちで保存したセーブを、目印を動かした・消した・足した新しい版で読んでも、
# 今の版の待ちの位置で止まることを確かめる。目印が見つからなければ演出の最初から再開して知らせる。
# 目印のキーがない古いセーブは、台本が同じなら従来どおり読める（台本が変わったときは #1316）。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const SIGNAL_NAME := "合図"
var _passed := 0
var _failed := 0
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 旧版：9秒の演出の2秒にクリック待ち1つ。2秒で止まっている間に保存する。
	var old_doc := _doc([{"time": 2.0, "name": SIGNAL_NAME, "kind": "stop"}])
	var player := _open(old_doc)
	player._process(10.0)
	_check(player._clock == 2.0 and player._stop_state.waiting, "旧版は2秒で止まる")
	player._process(0.5)
	var waiting_save := _latest.duplicate(true)
	_check(waiting_save.get("shot_stop_id") == "stop:" + SIGNAL_NAME and waiting_save.get("shot_stop_time") == 2.0,
		"保存状態に待ちの目印の名前と時刻が入る")
	_check(waiting_save.shot_clock.waiting and waiting_save.shot_clock.next_stop == 0, "保存時は未クリック")
	# クリック済み：2秒の待ちを解除して3秒まで進んだところで保存する。
	player._continue_shot()
	player._process(1.0)
	var clicked_save := _latest.duplicate(true)
	_check(player._clock == 3.0 and not clicked_save.shot_clock.waiting and clicked_save.shot_clock.next_stop == 1,
		"クリック済みで3秒まで進む")
	_check(clicked_save.get("shot_stop_id") == "stop:" + SIGNAL_NAME and clicked_save.get("shot_stop_time") == 2.0,
		"クリック済みでも最後に越えた目印が残る")
	player.free()

	# 同じ版で読み直すと、保存したとおりの状態に戻る（従来の再開を変えない）。
	player = _open(old_doc, waiting_save)
	_check(player._stop_state.to_dict() == waiting_save.shot_clock and not _has_notice(player), "同じ版は保存どおりに戻る")
	player.free()
	player = _open(old_doc, clicked_save)
	_check(player._stop_state.to_dict() == clicked_save.shot_clock, "同じ版のクリック済みも保存どおり")
	player.free()

	# (a) 新版：同じ目印の時刻を6秒へ移した。6秒で待ち、2秒では止まらない。
	var moved := _doc([{"time": 6.0, "name": SIGNAL_NAME, "kind": "stop"}])
	var moved_before := moved.duplicate(true)
	var saved_before := waiting_save.duplicate(true)
	player = _open(moved, waiting_save)
	_check(player._clock == 6.0 and player._stop_state.waiting and player._stop_state.next_stop == 0,
		"(a) 移した6秒の位置で待つ")
	_check(player._canvas.seconds == 6.0, "(a) 絵も6秒の位置を出す")
	_check(is_equal_approx(player._stop_state.waits[0], float(waiting_save.shot_clock.waits[0])), "(a) 待っていた時間を引き継ぐ")
	_check(not _has_notice(player), "(a) 見つかったときは知らせを出さない")
	_check(waiting_save == saved_before and moved == moved_before, "(a) ロードだけでセーブと新版の台本を書き換えない")
	_check(_latest.get("shot_stop_time") == 6.0, "(a) 再開後の状態は新版の時刻を通知する")
	player._continue_shot()
	player._process(10.0)
	_check(player.flow.current_id == "end", "(a) クリック後はそのまま結末へ")
	player.free()
	# 対照：新版を最初から遊ぶと2秒では止まらず6秒で止まる。
	player = _open(moved)
	player._process(10.0)
	_check(player._clock == 6.0 and player._stop_state.waiting, "(a) 新版を最初から遊んでも6秒で止まる")
	player.free()

	# (b) 新版：目印を削除した／名前を変えた。黙って飛ばさず演出の最初から再開して知らせる。
	var removed := _doc([])
	player = _open(removed, waiting_save)
	_check(player._clock == 0.0 and player._shot_active and _has_notice(player), "(b) 目印を消した新版は最初から再開して知らせる")
	player._process(10.0)
	_check(player.flow.current_id == "end" and not _has_notice(player), "(b) 演出を終えると知らせは消える")
	player.free()
	var renamed := _doc([{"time": 2.0, "name": "別の合図", "kind": "stop"}])
	player = _open(renamed, waiting_save)
	_check(player._clock == 0.0 and not player._stop_state.waiting and _has_notice(player),
		"(b) 名前を変えた新版も最初から再開して知らせる")
	player._process(10.0)
	_check(player._clock == 2.0 and player._stop_state.waiting, "(b) 最初からの再生では2秒の待ちで普通に止まる")
	player.free()
	player = _open(removed, clicked_save)
	_check(player._clock == 0.0 and _has_notice(player), "(b) クリック済みのセーブでも目印が無ければ最初から")
	player.free()

	# (c) クリック済みの待ちは、新版で6秒へ移っていても再度は止まらない。
	player = _open(moved, clicked_save)
	_check(player._clock == 7.0 and not player._stop_state.waiting and player._stop_state.next_stop == 1,
		"(c) 移した待ちから同じだけ進んだ位置（7秒）で再開する")
	_check(not _has_notice(player), "(c) 知らせは出さない")
	player._process(1.0)
	_check(player._clock == 8.0 and not player._stop_state.waiting, "(c) 6秒の待ちでも再び止まらない")
	player._process(2.0)
	_check(player.flow.current_id == "end", "(c) そのまま結末へ")
	player.free()

	# (d) 再開した位置より後に新しい待ちを足した版では、そこで止まる。
	var added := _doc([{"time": 1.0, "name": "前に足した待ち", "kind": "stop"},
		{"time": 6.0, "name": SIGNAL_NAME, "kind": "stop"}, {"time": 8.0, "name": "後に足した待ち", "kind": "stop"}])
	player = _open(added, waiting_save)
	_check(player._clock == 6.0 and player._stop_state.waiting and player._stop_state.next_stop == 1,
		"(d) 前に待ちが増えても、保存した待ち（6秒）で待つ")
	player._continue_shot()
	player._process(10.0)
	_check(player._clock == 8.0 and player._stop_state.waiting and player._stop_state.next_stop == 2,
		"(d) 後に足した8秒の待ちで止まる")
	player._continue_shot()
	player._process(10.0)
	_check(player.flow.current_id == "end", "(d) 最後まで進む")
	player.free()
	player = _open(added, clicked_save)
	_check(player._clock == 7.0 and not player._stop_state.waiting, "(d) クリック済みのセーブは7秒から")
	player._process(10.0)
	_check(player._clock == 8.0 and player._stop_state.waiting, "(d) クリック済みでも後に足した待ちで止まる")
	player.free()
	# 次の待ちを越えない：クリック済みの位置より手前に新しい待ちを足すと、そこで止まる。
	var near := _doc([{"time": 6.0, "name": SIGNAL_NAME, "kind": "stop"}, {"time": 6.5, "name": "すぐ後の待ち", "kind": "stop"}])
	player = _open(near, clicked_save)
	_check(player._clock == 6.5 and player._stop_state.waiting and player._stop_state.next_stop == 1,
		"(d) 経過分が次の待ちを越えるときは、その待ちで止める")
	player.free()

	# (e) 目印のキーがない古いセーブ。台本が同じなら従来どおり保存した位置で戻る。
	# #1316：台本の待ちが動いた・消えた版では旧い位置で黙って続けず、最初から再開して知らせる
	# （くわしくは check_shot_wait_resume_legacy_save）。
	var legacy := waiting_save.duplicate(true)
	legacy.erase("shot_stop_id")
	legacy.erase("shot_stop_time")
	player = _open(old_doc, legacy)
	_check(player._stop_state.to_dict() == legacy.shot_clock and not _has_notice(player), "(e) 台本が同じ古いセーブは従来どおり")
	player.free()
	player = _open(moved, legacy)
	_check(player._clock == 0.0 and not player._stop_state.waiting and _has_notice(player),
		"(e) #1316：目印が動いた版の古いセーブは最初から再開して知らせる")
	player.free()
	var legacy_clicked := clicked_save.duplicate(true)
	legacy_clicked.erase("shot_stop_id")
	legacy_clicked.erase("shot_stop_time")
	player = _open(old_doc, legacy_clicked)
	_check(player._stop_state.to_dict() == legacy_clicked.shot_clock and not _has_notice(player), "(e) 古いクリック済みのセーブも従来どおり")
	player.free()
	player = _open(removed, legacy)
	_check(player._clock == 0.0 and _has_notice(player), "(e) #1316：目印を消した版の古いセーブも最初から再開して知らせる")
	player.free()

	# 台詞の帯の待ち：前に行を足して保存した行の待ちが後ろへずれても、同じ行（帯ID/行ID）の待ちで待つ。
	var talk_old := _talk_doc([{"id": "first", "at": 0.0, "text": "地図を見た。"}, {"id": "second", "at": 2.0, "text": "西門を開けよう。"}])
	player = _open(talk_old)
	player._process(10.0)
	player._continue_shot()
	player._process(10.0)
	var talk_save := _latest.duplicate(true)
	_check(player._stop_state.waiting and player._stop_state.next_stop == 1 and talk_save.get("shot_stop_id") == "text:second/0",
		"台詞の帯：2行目の待ちで保存し、行の名前が残る")
	player.free()
	var talk_new := _talk_doc([{"id": "first", "at": 0.0, "text": "地図を見た。"}, {"id": "added", "at": 2.0, "text": "足した行。"},
		{"id": "second", "at": 5.0, "text": "西門を開けよう。"}])
	player = _open(talk_new, talk_save)
	var second_stop := float(player._stop_details[2].time)
	_check(player._stop_state.waiting and player._stop_state.next_stop == 2 and player._clock == second_stop and second_stop > 5.0,
		"台詞の帯：新版でずれた同じ行の待ちで待つ")
	player.free()

	# 待ちの名前の見分け方：台詞の待ちは物ID/何個目の <p>、同じ時刻にまとめた待ちは両方の名前を持つ。
	_check(Player.stop_keys({"time": 1.0, "text": "m", "index": 0, "name": "x"}) == PackedStringArray(["text:m/0", "stop:x"]),
		"まとめた待ちは台詞と目印の両方の名前を持つ")
	var details := [{"time": 1.0, "name": "同名"}, {"time": 5.0, "name": "同名"}, {"time": 9.0, "name": "同名"}]
	_check(Player.saved_stop_index(details, "stop:同名", 6.0) == 1, "同じ名前が複数なら保存時の時刻に最も近い待ち")
	_check(Player.saved_stop_index(details, "stop:同名", 3.0) == 0, "同じ近さなら前の待ち")
	_check(Player.saved_stop_index(details, "stop:別名", 3.0) == -1, "名前が無ければ -1")

	print("演出の待ちの再開（目印の移動） 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _doc(markers: Array) -> Dictionary:
	return {"id": "wait_resume", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "合図の演出", "next": "end",
			"shot": {"duration": 9.0, "tracks": [], "markers": markers}},
		{"id": "end", "kind": "end", "text": "終わり"}]}


# 台詞のテキスト（行ごとの text に <p>）だけの演出。各行はクリックで次へ進む。
func _talk_doc(lines: Array) -> Dictionary:
	var tracks: Array = []
	for index in lines.size():
		var row: Dictionary = lines[index]
		var finish: float = float(lines[index + 1].at) if index + 1 < lines.size() else 9.0
		tracks.append({"id": row.id, "layer": 1, "kind": "text", "start": row.at, "end": finish,
			"properties": {"text": String(row.text) + "<p>", "align": "left", "reveal_speed": 12.0}})
	return {"id": "talk_resume", "name": "台詞の試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "会話の演出", "next": "end", "shot": {"duration": 9.0, "tracks": tracks}},
		{"id": "end", "kind": "end", "text": "終わり"}]}


func _open(doc: Dictionary, previous: Dictionary = {}) -> Control:
	var player := Player.new()
	player.dialogue_receipt_path = ""  # 既読の記録をプレイヤーの設定へ書かない
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(doc, {}, previous), "試遊を開く")
	player.set_process(false)
	return player


func _has_notice(player: Control) -> bool:
	var notice := player.get_node_or_null("ScenarioShotResumeNotice")
	return notice != null and is_instance_valid(player._shot_notice) and not notice.is_queued_for_deletion()


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
