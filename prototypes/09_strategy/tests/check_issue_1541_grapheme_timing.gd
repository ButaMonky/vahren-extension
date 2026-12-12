# 結合文字と絵文字の文字送り、待ちの時刻、描画へ渡す文字数を確かめる。
extends SceneTree

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")

const Player := preload("res://scripts/strategy/scenario_event_view.gd")

const PREFIX := "か\u3099👩‍🚀"
const BODY := PREFIX + "<p>あ<w0.2>い<p>"
const DISPLAY := PREFIX + "あい"

var _checks := 0
var _failures := 0


# 試験結果を集計して終了する。
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_reveal()
	_sample()
	_pause_inside_grapheme()
	_strategy_resume()
	print("書記素の文字送り　成功 %d、失敗 %d" % [_checks - _failures, _failures])
	quit(int(_failures > 0))


# 失敗した条件を出力する。
func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		print("失敗：", label)
	return condition


# 時刻 1.0 から始まるテキストの物を作る。
func _track(body: String, end := 3.0) -> Dictionary:
	return {"id": "t", "kind": "text", "start": 1.0, "end": end,
		"properties": {"text": body, "reveal_speed": 10.0}}


# 表示本文と書記素単位の時刻・個数を確かめる。
func _reveal() -> void:
	var words := Message.reveal_text(BODY, 10.0)
	_check(String(words.text).to_utf8_buffer() == DISPLAY.to_utf8_buffer(), "本文の UTF-8 バイト列を保つ")
	_check(words.visible == 4 and is_equal_approx(float(words.duration), 0.6), "4書記素と0.2秒の間")
	_check(words.stops.size() == 2, "クリック待ちは2回")
	if words.stops.size() == 2:
		_check(words.stops[0].chars == 2 and is_equal_approx(float(words.stops[0].time), 0.2),
			"結合文字と ZWJ 絵文字が出たあと0.2秒で待つ")
		_check(words.stops[1].chars == 4 and is_equal_approx(float(words.stops[1].time), 0.6),
			"間を含めて0.6秒で最後の待ち")
	_check(Message.reveal_text(BODY, 10.0, 0.09).visible == 0
		and Message.reveal_text(BODY, 10.0, 0.15).visible == 1
		and Message.reveal_text(BODY, 10.0, 0.20).visible == 2, "結合文字と ZWJ 絵文字を一つずつ送る")
	_check(Message.reveal_text(BODY, 10.0, 0.49).visible == 3
		and Message.reveal_text(BODY, 10.0, 0.59).visible == 3
		and Message.reveal_text(BODY, 10.0, 0.60).visible == 4, "間のあいだは3書記素を表示する")
	_check(is_equal_approx(Message.text_rate(_track(BODY, 1.7), BODY, 10.0, 0.5), 4.0 / 0.45),
		"物の長さへ収める補正速度を書記素数で求める")


# 時計を実際に止め、描画用の本文と途中・完了の文字数を確かめる。
func _sample() -> void:
	var shot := {"duration": 3.0, "tracks": [_track(BODY)], "markers": []}
	var stops := Clock.stop_times(shot)
	_check(stops.size() == 2 and is_equal_approx(stops[0], 1.2) and is_equal_approx(stops[1], 1.6),
		"時計の待ちは物の開始から0.2秒と0.6秒")
	var state := Clock.State.new()
	Clock.advance(state, stops, 3.0, 2.0)
	_check(state.waiting and state.next_stop == 0 and is_equal_approx(state.t, 1.2), "最初の待ちで時計を止める")
	var first: Dictionary = Cuts.sample(shot, state.t, true, null,
		{"t": state.t, "message_wait": {"text": "t", "index": 0}}).texts[0]
	_check(first.visible_characters == 2 and first.pose.text == DISPLAY, "最初の待ちでは2書記素を描画する")
	Clock.release(state)
	var free: Dictionary = Cuts.sample(shot, 1.45).texts[0]
	_check(free.visible_characters == 3 and free.pose.text == DISPLAY, "待ちの指定がない途中の描画は3書記素")
	Clock.advance(state, stops, 3.0, 1.0)
	_check(state.waiting and state.next_stop == 1 and is_equal_approx(state.t, 1.6), "最後の待ちで時計を止める")
	var last: Dictionary = Cuts.sample(shot, state.t, true, null,
		{"t": state.t, "message_wait": {"text": "t", "index": 1}}).texts[0]
	_check(last.visible_characters == -1 and last.pose.text == DISPLAY, "最後の待ちでは全文を描画する")
	_check(Cuts.sample(shot, 1.61).texts[0].visible_characters == -1, "待ちの指定がない完了後も全文を描画する")


# 書記素の途中の待ちは直前へ寄せ、結合文字の一部だけが出るのを防ぐ。
func _pause_inside_grapheme() -> void:
	var body := "あか<p>\u3099い"
	var words := Message.reveal_text(body, 10.0, 0.19)
	_check(words.text == "あか\u3099い" and words.visible == 1, "途中のタグを除いて結合文字をまとめる")
	_check(words.stops.size() == 1 and words.stops[0].chars == 1 and is_equal_approx(float(words.stops[0].time), 0.1),
		"書記素の途中の待ちは、その書記素を出す前")
	var shot := {"duration": 3.0, "tracks": [_track(body)], "markers": []}
	var paused: Dictionary = Cuts.sample(shot, 1.1, true, null,
		{"t": 1.1, "message_wait": {"text": "t", "index": 0}}).texts[0]
	_check(paused.visible_characters == 1 and paused.pose.text == "あか\u3099い", "待っているあいだ結合文字は描画しない")

# 今回の実装で保存した戦略演出を読み込み、同じ文字の待ちから続きを再生する。
func _strategy_resume() -> void:
	var shot := {"duration": 3.0, "tracks": [_track(BODY)]}
	var document := {"id": "text_resume", "name": "文字送りの再開", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "done"},
		{"id": "done", "kind": "end"}]}
	var saved := {}
	var player := Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	player.changed.connect(func(state: Dictionary) -> void: saved.merge(state, true))
	if not _check(player.begin(document, {}), "戦略の演出を開く"):
		player.free()
		return
	player.set_process(false)
	player._process(1.3)
	player._process(0.3)
	_check(saved.get("shot_stop_id") == "text:t/0" and is_equal_approx(float(saved.get("shot_stop_time", 0.0)), 1.2),
		"最初の文字の待機位置を記録する")
	player.free()
	player = Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	if _check(player.begin(document, {}, saved), "現在の保存から演出を開く"):
		player.set_process(false)
		_check(player._stop_state.waiting and player._stop_state.next_stop == 0
			and is_equal_approx(player._clock, 1.2), "同じ文字の位置でクリックを待つ")
		player._continue_shot()
		player._process(1.0)
		_check(player._stop_state.waiting and player._stop_state.next_stop == 1
			and is_equal_approx(player._clock, 1.6), "クリック後は二つ目の待ちに止まる")
	player.free()
