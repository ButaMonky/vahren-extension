# テキストの <p>（クリック待ち）・<<・時計との合わせ方・検査を確かめる。
extends SceneTree

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_reveal()
	_stops()
	_clock()
	_validation()
	print("テキストのクリック待ち　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func check(condition: bool, label: String) -> void:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("失敗：", label)


func _text(body: String, speed := 10.0, start := 1.0, end := 9.0, id := "t") -> Dictionary:
	return {"id": id, "kind": "text", "start": start, "end": end, "properties": {"text": body, "reveal_speed": speed}}


func _reveal() -> void:
	var words := Message.reveal_text("あいう<p>えお<<<p>", 10.0)
	check(words.text == "あいうえお<" and words.stops.size() == 2, "<p> は表示から外れ、<< は < になる")
	check(is_equal_approx(float(words.stops[0].time), 0.3) and int(words.stops[0].chars) == 3, "途中の <p> は3文字目の後")
	check(is_equal_approx(float(words.stops[1].time), 0.6) and int(words.stops[1].chars) == 6, "最後の <p> は出し終わり")
	var waited := Message.reveal_text("あ<w0.5><p>い", 10.0)
	check(is_equal_approx(float(waited.stops[0].time), 0.6), "<w> は止まらない間で、<p> の時刻に足される")
	check(Message.reveal_text("<<w0.3>", 10.0).text == "<w0.3>", "<<w0.3> は文字のまま")
	check(Message.reveal_text("あ<w0.3", 10.0).text == "あ<w0.3", "閉じない <w は文字のまま")
	var half := Message.reveal_text("あいうえお", 10.0, 0.25)
	check(half.visible == 2, "文字送りの途中の表示文字数")


func _stops() -> void:
	var track := _text("あいう<p>えお<p>", 10.0)
	var stops := Message.text_stops(track)
	check(stops.size() == 2 and is_equal_approx(float(stops[0].time), 1.3) and is_equal_approx(float(stops[1].time), 1.5),
		"物の始まりから数えた <p> の時刻")
	check(Message.text_stops(_text("あ<<p>い", 10.0)).is_empty() and not Message.has_stop("あ<<p>い")
		and not Message.is_dialogue(_text("あ<<p>い")), "<<p> は文字で、待ちにならない")
	check(Message.text_stops(_text("<<p><p>", 10.0)).size() == 1 and Message.has_stop("<<p><p>"), "<<p><p> は1回だけ待つ")
	var late := Message.text_stops(_text("あいう<p>えお<p>", 10.0, 1.0, 1.5))
	check(float(late[1].time) < 1.5 and float(late[1].time) > 1.49, "最後の <p> は終わりの直前（stop_time の規則）")
	var slow := Message.text_stops(track, 0.5)
	check(is_equal_approx(float(slow[0].time), 1.6), "遅くすると <p> も遅くなる")
	var fast := Message.text_stops(track, 2.0)
	check(is_equal_approx(float(fast[0].time), 1.15) and is_equal_approx(float(fast[1].time), 1.25), "2.0 倍だと半分の時間")
	var tight := _text("あいうえおかきくけこ<p>", 10.0, 1.0, 2.2)
	var squeezed := Message.text_stops(tight, 0.5)
	check(float(squeezed[0].time) < 2.2, "遅くしても終わりまでに <p> へ着く")
	check(Message.text_stops(_text("<p>あ", 0.0))[0].time == 1.0, "文字送りなしなら始まりですぐ止まる")


func _clock() -> void:
	var shot := {"duration": 9.0, "tracks": [_text("あいう<p>えお<p>", 10.0)], "markers": []}
	var stops := Clock.effective_stops(shot)
	check(stops.size() == 2 and stops[0].text == "t" and stops[0].index == 0 and stops[1].index == 1, "印に text と index")
	check(Clock.stop_times(shot) == PackedFloat64Array([1.3, 1.5]), "時計の時刻")
	shot.markers = [{"time": 1.3, "name": "目印", "kind": "stop", "preview_wait": 2.0}]
	stops = Clock.effective_stops(shot)
	check(stops.size() == 2 and stops[0].name == "目印" and stops[0].preview_wait == 2.0 and stops[0].text == "t",
		"同時刻は1回だけ止め、名前と下見の待ちは目印を優先")
	shot.markers = [{"time": 1.3 + 1.0 / 120.0 - 0.0005, "name": "近い", "kind": "stop"}]
	check(Clock.effective_stops(shot).size() == 2, "差が 1/120 秒未満なら1回")
	shot.markers = [{"time": 1.3 + 1.0 / 120.0 + 0.0005, "name": "遠い", "kind": "stop"}]
	check(Clock.effective_stops(shot).size() == 3, "差が 1/120 秒以上なら別々に止まる")
	var state := Clock.State.new()
	Clock.advance(state, Clock.stop_times(shot), 9.0, 5.0)
	check(state.waiting and is_equal_approx(state.t, 1.3), "時計は最初の <p> で止まる")
	var marked := {"duration": 9.0, "tracks": [], "markers": [{"time": 3.0, "name": "a", "kind": "stop"}]}
	check(Clock.effective_stops(marked).size() == 1 and not Clock.effective_stops(marked)[0].has("text"), "text が無ければ目印だけ")
	var sampled := Cuts.sample(shot, 1.3, true, null, {"t": 1.3, "message_wait": {"text": "t", "index": 0}, "text_speed": 1.0})
	check(sampled.texts.size() == 1 and sampled.texts[0].get("visible_characters", -2) == 3, "待っている間は <p> までの文字だけ表示")


func _validation() -> void:
	var good := {"duration": 9.0, "tracks": [_text("あいう<p>", 10.0)]}
	check(Cuts.validate(good).is_empty(), "収まる <p> は正しい")
	var bad := {"duration": 9.0, "tracks": [_text("あいう<p>", 10.0, 1.0, 1.2)]}
	check(not Cuts.validate(bad).is_empty(), "文字の速さ 1.0 で物の終わり以降の <p> は誤り")
	var edge := {"duration": 9.0, "tracks": [_text("あいう<p>", 10.0, 1.0, 1.3)]}
	check(not Cuts.validate(edge).is_empty(), "ちょうど終わりの <p> も誤り")
	var instant := {"duration": 9.0, "tracks": [_text("あいう<p>", 0.0, 1.0, 1.2)]}
	check(Cuts.validate(instant).is_empty(), "文字送りなしの <p> は始まりに止まるので正しい")
