# #1316：待ちの目印の名前（shot_stop_id・shot_stop_time）を持たない古いセーブを、台本が変わった新しい版で読むと、
# 旧い位置で黙って続けず演出の最初から再開して知らせることを確かめる。台本が同じなら従来どおり戻る。
# 目印の名前つきのセーブ（#1315 以降）の再開は変わらない。ロードでセーブと台本を書き換えない。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const SIGNAL_NAME := "合図"
var _passed := 0
var _failed := 0
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 旧版：9秒の演出の2秒にクリック待ち1つ。待っている間と、クリックして3秒まで進んだところで保存する。
	var old_doc := _doc([{"time": 2.0, "name": SIGNAL_NAME, "kind": "stop"}])
	var player := _open(old_doc)
	player._process(10.0)
	player._process(0.5)
	var named_waiting := _latest.duplicate(true)
	player._continue_shot()
	player._process(1.0)
	var named_clicked := _latest.duplicate(true)
	player.free()
	# 古いセーブ：目印の名前の2キーがない（#1315 より前の保存と同じ形）。
	var waiting_save := _legacy(named_waiting)
	var clicked_save := _legacy(named_clicked)
	_check(not waiting_save.has("shot_stop_id") and waiting_save.shot_clock.waiting and waiting_save.shot_clock.t == 2.0,
		"古いセーブは2秒の待ちで、目印の名前を持たない")
	_check(not clicked_save.has("shot_stop_time") and not clicked_save.shot_clock.waiting and clicked_save.shot_clock.next_stop == 1
		and clicked_save.shot_clock.t == 3.0, "古いクリック済みのセーブは3秒・越えた待ち1つ")

	# (a) 新版で目印を6秒へ移した：最初から再開して知らせる。Enter では飛ばさず、6秒で止まる。
	var moved := _doc([{"time": 6.0, "name": SIGNAL_NAME, "kind": "stop"}])
	var moved_before := moved.duplicate(true)
	var saved_before := waiting_save.duplicate(true)
	player = _open(moved, waiting_save)
	_check(player._clock == 0.0 and player._shot_active and not player._stop_state.waiting and player._stop_state.next_stop == 0,
		"(a) 台本が変わった古いセーブは演出の最初から再開する")
	_check(_has_notice(player), "(a) 最初から再開することを知らせる")
	_check(_notice_text(player) == Player.TEXT_SHOT_RESUME_FROM_TOP, "(a) 知らせの文面は #1281 と同じ")
	_check(waiting_save == saved_before and moved == moved_before, "(a) ロードだけでセーブと新版の台本を書き換えない")
	_send_accept()
	_check(player._clock == 0.0 and player._shot_active, "(a) 待っていないときの Enter では先へ飛ばない")
	player._process(10.0)
	_check(player._clock == 6.0 and player._stop_state.waiting and player.flow.current_id == "shot",
		"(a) 新版の6秒の待ちで止まる（飛ばさない）")
	_send_accept()
	player._process(10.0)
	_check(player.flow.current_id == "end", "(a) 6秒の待ちで Enter を押すと結末へ")
	player.free()

	# (b) 台本が同じ古いセーブは、従来どおり2秒の待ちで戻る（知らせなし）。
	player = _open(old_doc, waiting_save)
	_check(player._stop_state.to_dict() == waiting_save.shot_clock and player._clock == 2.0 and not _has_notice(player),
		"(b) 台本が同じなら保存どおり2秒の待ちに戻る")
	_send_accept()
	player._process(10.0)
	_check(player.flow.current_id == "end", "(b) 続けてそのまま結末へ")
	player.free()
	# 後ろに待ちを足しただけの版は、保存した2秒の待ちが今もあるので従来どおり戻り、足した待ちで止まる。
	var appended := _doc([{"time": 2.0, "name": SIGNAL_NAME, "kind": "stop"}, {"time": 6.0, "name": "後の待ち", "kind": "stop"}])
	player = _open(appended, waiting_save)
	_check(player._clock == 2.0 and player._stop_state.waiting and player._stop_state.next_stop == 0 and not _has_notice(player),
		"(b) 後ろに待ちを足した版でも2秒の待ちに戻る")
	_send_accept()
	player._process(10.0)
	_check(player._clock == 6.0 and player._stop_state.waiting, "(b) 足した6秒の待ちで止まる")
	player.free()
	# 前に待ちを足した版：2秒の待ちは2番目になる。同じ2秒の待ちで待ち、続けて結末へ（2秒で二度は止まらない）。
	var prepended := _doc([{"time": 1.0, "name": "前の待ち", "kind": "stop"}, {"time": 2.0, "name": SIGNAL_NAME, "kind": "stop"}])
	player = _open(prepended, waiting_save)
	_check(player._clock == 2.0 and player._stop_state.waiting and player._stop_state.next_stop == 1 and not _has_notice(player),
		"(b) 前に待ちが増えても、同じ2秒の待ち（2番目）で待つ")
	_send_accept()
	player._process(0.5)
	_check(player._clock == 2.5 and not player._stop_state.waiting, "(b) 2秒の待ちで二度止まらない")
	player.free()

	# (c) 旧セーブの待ちが新版で削除された：最初から再開して知らせ、そのまま最後まで流れる。
	var removed := _doc([])
	player = _open(removed, waiting_save)
	_check(player._clock == 0.0 and player._shot_active and _has_notice(player), "(c) 待ちを消した版は最初から再開して知らせる")
	player._process(10.0)
	_check(player.flow.current_id == "end" and not _has_notice(player), "(c) 演出を終えると知らせは消える")
	player.free()
	# 別の時刻の待ちに置き換えた（2秒が無く4秒だけ）版も、最初から再開して4秒で止まる。
	var replaced := _doc([{"time": 4.0, "name": "別の合図", "kind": "stop"}])
	player = _open(replaced, waiting_save)
	_check(player._clock == 0.0 and _has_notice(player), "(c) 2秒の待ちが無い版は最初から再開して知らせる")
	player._process(10.0)
	_check(player._clock == 4.0 and player._stop_state.waiting, "(c) 最初からの再生では4秒の待ちで止まる")
	player.free()

	# (d) クリック済み（waiting=false）の古いセーブ。
	# 台本が同じ：従来どおり3秒・越えた待ち1つで戻る。
	player = _open(old_doc, clicked_save)
	_check(player._stop_state.to_dict() == clicked_save.shot_clock and not _has_notice(player),
		"(d) 台本が同じクリック済みのセーブは保存どおり戻る")
	player._process(10.0)
	_check(player.flow.current_id == "end", "(d) 台本が同じなら最後まで進む")
	player.free()
	# 目印が6秒へ移った：3秒の位置で続けると6秒の待ちを越えた扱いで飛ばすので、最初から再開して知らせる。
	player = _open(moved, clicked_save)
	_check(player._clock == 0.0 and not player._stop_state.waiting and player._stop_state.next_stop == 0 and _has_notice(player),
		"(d) 目印が動いた版のクリック済みのセーブは最初から再開して知らせる")
	player._process(10.0)
	_check(player._clock == 6.0 and player._stop_state.waiting, "(d) 最初からの再生では6秒の待ちで止まる")
	player.free()
	# 目印を消した版も最初から再開して知らせる。
	player = _open(removed, clicked_save)
	_check(player._clock == 0.0 and _has_notice(player), "(d) 待ちを消した版のクリック済みのセーブも最初から")
	player.free()
	# 3秒より前に待ちを足した版：見ていない待ちを越えるので最初から再開して知らせる。
	player = _open(prepended, clicked_save)
	_check(player._clock == 0.0 and _has_notice(player), "(d) 保存位置より前に待ちが増えた版は最初から")
	player.free()
	# 3秒より後ろに待ちを足しただけの版は従来どおり3秒から続け、足した待ちで止まる。
	player = _open(appended, clicked_save)
	_check(player._clock == 3.0 and not player._stop_state.waiting and player._stop_state.next_stop == 1 and not _has_notice(player),
		"(d) 後ろに待ちを足しただけなら3秒から続ける")
	player._process(10.0)
	_check(player._clock == 6.0 and player._stop_state.waiting, "(d) 足した6秒の待ちで止まる")
	player.free()

	# まだ最初の待ちに着いていない古いセーブ（1秒で保存）は、台本が変わっても従来どおり（知らせなし）。
	player = _open(old_doc)
	player._process(1.0)
	var early_save := _legacy(_latest)
	player.free()
	player = _open(moved, early_save)
	_check(player._clock == 1.0 and not player._stop_state.waiting and not _has_notice(player),
		"最初の待ちより前の古いセーブは従来どおり1秒から")
	player._process(10.0)
	_check(player._clock == 6.0 and player._stop_state.waiting, "最初の待ちより前の古いセーブも6秒で止まる")
	player.free()

	# (e) 目印の名前つきのセーブ（#1315 以降）は #1281 のとおり、移した6秒の待ちへ戻る（知らせなし）。
	player = _open(moved, named_waiting)
	_check(player._clock == 6.0 and player._stop_state.waiting and player._stop_state.next_stop == 0 and not _has_notice(player),
		"(e) 名前つきのセーブは移した6秒の待ちで待つ")
	player.free()
	player = _open(moved, named_clicked)
	_check(player._clock == 7.0 and not player._stop_state.waiting and not _has_notice(player),
		"(e) 名前つきのクリック済みのセーブは7秒から続ける")
	player.free()
	player = _open(old_doc, named_waiting)
	_check(player._stop_state.to_dict() == named_waiting.shot_clock and not _has_notice(player), "(e) 名前つきで台本が同じなら保存どおり")
	player.free()
	player = _open(removed, named_waiting)
	_check(player._clock == 0.0 and _has_notice(player), "(e) 名前つきで目印を消した版は #1281 のとおり最初から")
	player.free()

	# 判定の関数：同じ時刻の差は Clock.SAME_STOP（1/120秒）未満まで同じとみなす。
	var stops := PackedFloat64Array([2.0, 6.0])
	_check(Player.legacy_stop_index(_state(true, 2.004, 0), stops) == 0, "待ち中：1/120秒未満の差は同じ待ち")
	_check(Player.legacy_stop_index(_state(true, 2.01, 0), stops) == -1, "待ち中：1/120秒以上の差は別の待ち")
	_check(Player.legacy_stop_index(_state(true, 6.0, 0), stops) == 1, "待ち中：番号がずれていても同じ時刻の待ちを返す")
	_check(Player.legacy_stop_index(_state(false, 3.0, 1), stops) == 0, "クリック済み：越えた数が同じなら最後に越えた待ち")
	_check(Player.legacy_stop_index(_state(false, 3.0, 2), stops) == -1, "クリック済み：越えた数が違えば -1")

	print("演出の待ちの再開（古いセーブ） 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _doc(markers: Array) -> Dictionary:
	return {"id": "wait_resume", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "合図の演出", "next": "end",
			"shot": {"duration": 9.0, "tracks": [], "markers": markers}},
		{"id": "end", "kind": "end", "text": "終わり"}]}


# 目印の名前の2キーを除いた、#1315 より前の形のセーブを作る。
func _legacy(state: Dictionary) -> Dictionary:
	var legacy := state.duplicate(true)
	legacy.erase("shot_stop_id")
	legacy.erase("shot_stop_time")
	return legacy


# 判定の関数に渡す保存状態を作る。
func _state(waiting: bool, t: float, next_stop: int) -> RefCounted:
	return Player.Clock.State.from_dict({"t": t, "next_stop": next_stop, "waiting": waiting})


func _open(doc: Dictionary, previous: Dictionary = {}) -> Control:
	var player := Player.new()
	player.dialogue_receipt_path = ""  # 既読の記録をプレイヤーの設定へ書かない
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(doc, {}, previous), "試遊を開く")
	player.set_process(false)
	return player


# 決定キー（Enter）を押したことにする。
func _send_accept() -> void:
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	root.push_input(accept)


func _has_notice(player: Control) -> bool:
	var notice := player.get_node_or_null("ScenarioShotResumeNotice")
	return notice != null and is_instance_valid(player._shot_notice) and not notice.is_queued_for_deletion()


func _notice_text(player: Control) -> String:
	var notice := player.get_node_or_null("ScenarioShotResumeNotice")
	return "" if notice == null else String((notice.get_child(0) as Label).text)


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
