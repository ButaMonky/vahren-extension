# テキスト・窓の物の検査（キーを打てない項目・話し手・表情）と、文字送り・窓の描画データを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_validation()
	_no_key_items()
	_reveal()
	_window_and_defaults()
	print("テキスト・窓の検査　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _shot(tracks: Array) -> Dictionary:
	return {"duration": 4.0, "tracks": tracks}


func _text(extra := {}, properties := {}) -> Dictionary:
	var track := {"id": "t", "kind": "text", "start": 0.0, "end": 4.0, "properties": {"text": "おはよう"}}
	track.properties.merge(properties, true)
	track.merge(extra, true)
	return track


func _validation() -> void:
	_check(Cuts.validate(_shot([_text()])).is_empty(), "text 帯を開ける")
	_check(Cuts.validate(_shot([_text({"speaker": "ミオ", "voice": "res://x.ogg", "expressions": {"hero": "笑顔"}})])).is_empty(),
		"話し手・声・表情の設定を開ける")
	_check(not Cuts.validate(_shot([_text({"speaker": 3})])).is_empty(), "話し手が文字列でないと拒む")
	_check(not Cuts.validate(_shot([_text({"voice": []})])).is_empty(), "声が文字列でないと拒む")
	_check(not Cuts.validate(_shot([_text({"expressions": "笑顔"})])).is_empty(), "表情が辞書でないと拒む")
	_check(not Cuts.validate(_shot([_text({"expressions": {"hero": 1}})])).is_empty(), "表情の値が文字列でないと拒む")
	_check(not Cuts.validate(_shot([_text({}, {"text": 5})])).is_empty(), "本文が文字列でないと拒む")
	_check(not Cuts.validate(_shot([_text({}, {"align": "right"})])).is_empty(), "未知の揃えを拒む")
	_check(Cuts.validate(_shot([_text({}, {"align": "left"})])).is_empty(), "左揃えを開ける")
	_check(not Cuts.validate(_shot([_text({}, {"opacity": 1.5})])).is_empty(), "不透明度の範囲外を拒む")
	_check(not Cuts.validate(_shot([_text({}, {"reveal_speed": -1.0})])).is_empty(), "負の文字送り速度を拒む")
	_check(not Cuts.validate(_shot([_text({}, {"line_width": -1.0})])).is_empty(), "負の行幅を拒む")
	var old := _text()
	old.kind = "caption"
	_check(not Cuts.validate(_shot([old])).is_empty(), "caption 種別はもう開けない")


func _no_key_items() -> void:
	for prop: String in ["text", "reveal_speed", "align", "name_dy", "name_plate_color"]:
		var track := _text()
		track.keys = {prop: [[0.5, 10.0, "step"]]}
		_check(not Cuts.validate(_shot([track])).is_empty(), "テキストの「%s」にはキーを打てない" % prop)
	for prop: String in ["x", "y", "opacity", "line_width", "outline_size"]:
		var track := _text()
		track.keys = {prop: [[0.5, 0.5, "step"]]}
		_check(Cuts.validate(_shot([track])).is_empty(), "テキストの「%s」にはキーを打てる" % prop)
	var colored := _text()
	colored.keys = {"color": [[0.0, "#000000ff"], [1.0, "#ffffffff"]]}
	_check(Cuts.validate(_shot([colored])).is_empty(), "文字色にはキーを打てる")
	_check("text" in Cuts.no_key_channels("text") and "reveal_speed" in Cuts.no_key_channels("text"),
		"キー不可の一覧に本文と文字送りがある")
	_check("x" not in Cuts.no_key_channels("text"), "位置はキー不可の一覧に無い")
	_check(Cuts._track_channels(_text()).has("x") and "text" in Cuts.no_key_channels("text"),
		"位置は項目の一覧にあり、本文はキー不可の一覧にある")
	for prop: String in ["radius", "color", "border_color", "image", "slice"]:
		var window := {"id": "w", "kind": "message_window", "start": 0.0, "end": 4.0, "keys": {prop: [[0.5, 1.0, "step"]]}}
		_check(not Cuts.validate(_shot([window])).is_empty(), "窓の「%s」にはキーを打てない" % prop)
	var moving := {"id": "w", "kind": "message_window", "start": 0.0, "end": 4.0, "keys": {"x": [[0.0, 100.0], [2.0, 300.0]]}}
	_check(Cuts.validate(_shot([moving])).is_empty(), "窓の位置にはキーを打てる")
	var speaking := {"id": "w", "kind": "message_window", "start": 0.0, "end": 4.0, "speaker": "ミオ"}
	_check(not Cuts.validate(_shot([speaking])).is_empty(), "窓には話し手を付けられない")


func _reveal() -> void:
	var slow := _shot([_text({}, {"reveal_speed": 4.0, "text": "あいうえおかきくけこ"})])
	_check(Cuts.sample(slow, 0.0).texts[0].visible_characters == 0, "始まりの瞬間は0文字")
	_check(Cuts.sample(slow, 1.0).texts[0].visible_characters == 4, "物の始まりから速さ分だけ増える")
	_check(Cuts.sample(slow, 3.0).texts[0].visible_characters == 10 or Cuts.sample(slow, 3.0).texts[0].visible_characters == -1,
		"間に合えば全文が出る")
	var again: Dictionary = Cuts.sample(slow, 1.0).texts[0]
	Cuts.sample(slow, 3.5)
	_check(Cuts.sample(slow, 1.0).texts[0].visible_characters == again.visible_characters, "逆シークでも同じ文字数")
	var instant := _shot([_text({}, {"reveal_speed": 0.0, "text": "全部"})])
	_check(Cuts.sample(instant, 0.0).texts[0].visible_characters == -1, "速さ0は全文表示")
	var late := _shot([_text({"start": 1.0}, {"reveal_speed": 4.0, "text": "あいうえおかきくけこ"})])
	_check(Cuts.sample(late, 2.0).texts[0].visible_characters == 4, "帯の開始時刻から数え始める")
	var tight := _shot([_text({"end": 1.0}, {"reveal_speed": 1.0, "text": "あいうえおかきくけこ"})])
	_check(Cuts.sample(tight, 1.0 - 0.001, true, null, {"text_speed": 0.5}).texts[0].visible_characters == -1,
		"遊ぶ人が文字を遅くしても、終わりまでに全文が出るよう速める")
	_check(Cuts.sample(tight, 1.0 - 0.001).texts[0].visible_characters >= 0, "遅くしないときは本来の速さのまま（終わりまでに全部は出ない）")
	var fast: Dictionary = Cuts.sample(slow, 1.0, true, null, {"text_speed": 2.0}).texts[0]
	_check(fast.visible_characters == 8, "遊ぶ人の文字の速さがかかる")
	var spoken: Dictionary = Cuts.sample(_shot([_text({"speaker": "ミオ"})]), 0.5).texts[0]
	_check(spoken.speaker == "ミオ", "話し手が描画データに入る")


func _window_and_defaults() -> void:
	var window := {"id": "w", "kind": "message_window", "start": 1.0, "end": 3.0}
	var shot := _shot([window, _text()])
	_check(Cuts.validate(shot).is_empty(), "窓とテキストを並べて開ける")
	_check(Cuts.sample(shot, 0.5).message_windows.is_empty() and Cuts.sample(shot, 1.5).message_windows.size() == 1,
		"窓は帯の間だけ出る")
	var pose: Dictionary = Cuts.sample(shot, 1.5).message_windows[0].pose
	_check(pose.width == 1600.0 and pose.height == 240.0 and pose.opacity == 1.0, "窓の既定の大きさと不透明度")
	var plain: Dictionary = Cuts.sample(_shot([_text()]), 0.5).texts[0].pose
	_check(plain.align == "center" and plain.outline_size == 7.0 and plain.line_width == 0.0 and plain.reveal_speed == 0.0,
		"テキストの既定値")


func _check(condition: bool, label: String) -> bool:
	if condition:
		_ok += 1
		print("OK ", label)
	else:
		_ng += 1
		print("NG ", label)
	return condition
