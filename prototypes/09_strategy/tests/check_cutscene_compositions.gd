# 子の演出の時刻・不透明度を計算し、参照と埋め込んだ台本の保存範囲を調べる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passes := 0
var _fails := 0


# 古い帯と子の台本を一緒に読めることを最初に確かめる。
func _initialize() -> void:
	var child := _leaf(1)
	var lead := _composition("first", 0.5, 3.75, child)
	lead.source_in = 0.25
	lead.keys = {"opacity":[[0.0, 0.2], [2.0, 0.8]]}
	var short := _composition("second", 1.0, 1.5, child)
	var reference := {"id":"ref", "kind":"composition", "start":0.0, "end":4.0,
		"shot_ref":{"event":"chapter", "node":"opening"}}
	var outer := {"duration":4.0, "tracks":[lead, reference, short]}
	if _check(Cuts.validate(outer).is_empty(), "埋め込んだ台本と未解決の参照を同じ演出に保存できる"):
		_check_timing(outer, child)
		_check_invalid(outer, child)
		_check_limits()
	print("入れ子の演出の計算　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 曲線を評価する時刻は親の帯、子を再生する時刻は素材内の指定から進む。
func _check_timing(outer: Dictionary, child: Dictionary) -> void:
	_check(Cuts.sample(outer, 0.49).compositions.is_empty(), "開始前と未解決の参照から子を描かない")
	var first: Array = Cuts.sample(outer, 0.5).compositions
	_check(first.size() == 1 and first[0].id == "first" and first[0].shot == child
		and is_equal_approx(float(first[0].time), 0.25) and is_equal_approx(float(first[0].opacity), 0.2),
		"開始した瞬間に素材の開始位置と不透明度を使う")
	var together: Array = Cuts.sample(outer, 1.25).compositions
	_check(together.size() == 2 and together[0].id == "first" and together[1].id == "second"
		and is_equal_approx(float(together[0].time), 1.0) and is_equal_approx(float(together[1].time), 0.25)
		and is_equal_approx(float(together[0].opacity), 0.425) and together[1].opacity == 1.0,
		"同じ素材の二つの帯は帯順と別々の時刻・不透明度を保つ")
	var after_short: Array = Cuts.sample(outer, 1.5).compositions
	_check(after_short.size() == 1 and after_short[0].id == "first", "親の帯が終了した瞬間にその子を外す")
	_check(Cuts.sample(outer, 2.249).compositions.size() == 1 and Cuts.sample(outer, 2.25).compositions.is_empty(),
		"親の帯が続いても子の素材が終わった瞬間に外す")
	_check(Cuts.sample(outer, 1.25).compositions == together, "後へ進めてから戻しても同じ表示を返す")
	var tail := {"duration":1.0, "tracks":[_composition("last", 0.0, 1.0, child)]}
	_check(Cuts.sample(tail, 1.0).compositions.is_empty(), "親の作品自体が終わる時刻にも子を外す")
	var old := _leaf(1)
	old.tracks[0].source_in = -1
	old.tracks[0].kind = "background"
	old.tracks[0].properties = {"opacity":1.2}
	_check(Cuts.validate(old).is_empty() and Cuts.sample(old, 2.0).backgrounds.size() == 1,
		"古い帯では入れ子の項目を読まず、末尾の挙動と既存の数値を保つ")


# 保存中の参照の形と、通常のキーの入力を確認する。
func _check_invalid(outer: Dictionary, child: Dictionary) -> void:
	var reopened: Dictionary = JSON.parse_string(JSON.stringify(outer))
	_check(Cuts.validate(reopened).is_empty() and reopened.tracks[1].shot_ref == {"event":"chapter", "node":"opening"},
		"JSONを読み直しても参照の指定と子の台本が残る")
	var broken := outer.duplicate(true)
	broken.tracks[1].shot = child
	_check(not Cuts.validate(broken).is_empty(), "参照と埋め込みの両方を持つ帯を拒む")
	broken.tracks[1].erase("shot")
	broken.tracks[1].erase("shot_ref")
	_check(not Cuts.validate(broken).is_empty(), "子の指定がない帯を拒む")
	broken.tracks[1].shot_ref = {"event":"", "node":"opening"}
	_check(not Cuts.validate(broken).is_empty(), "空欄の参照IDを拒む")
	broken = outer.duplicate(true)
	broken.tracks[0].source_in = -0.01
	_check(not Cuts.validate(broken).is_empty(), "負の素材開始位置を拒む")
	broken.tracks[0].source_in = INF
	_check(not Cuts.validate(broken).is_empty(), "有限でない素材開始位置を拒む")
	broken.tracks[0].source_in = 8.0
	_check(Cuts.validate(broken).is_empty() and Cuts.sample(broken, 2.0).compositions.is_empty(),
		"後で短くなった素材を参照しても安全に空になる")
	broken = outer.duplicate(true)
	broken.tracks[0].properties = {"opacity":1.01}
	_check(not Cuts.validate(broken).is_empty(), "不透明度の範囲を越えた設定を拒む")
	broken.tracks[0].properties.erase("opacity")
	broken.tracks[0].keys.opacity[0][1] = -0.01
	_check(not Cuts.validate(broken).is_empty(), "不透明度の範囲を越えたキーも拒む")


# 全体の帯の数と、子を下げる深さを別々に制限する。
func _check_limits() -> void:
	var branch := _leaf(1)
	for _level in 4:
		branch = {"duration":1.0, "tracks":[_composition("nest", 0.0, 1.0, branch)]}
	_check(Cuts.validate(branch).is_empty(), "親から子を4段までたどれる")
	var too_deep := {"duration":1.0, "tracks":[_composition("nest", 0.0, 1.0, branch)]}
	_check(not Cuts.validate(too_deep).is_empty(), "5段目の子がある場合は拒む")
	var wide := {"duration":1.0, "tracks":[_composition("left", 0.0, 1.0, _leaf(255)),
		_composition("right", 0.0, 1.0, _leaf(255))]}
	_check(Cuts.validate(wide).is_empty(), "別の枝の帯も合わせて512本まで使える")
	_check(Cuts.validate(_leaf(513)).is_empty(), "入れ子を使わない以前の演出の帯には上限を足さない")
	wide.tracks[1].shot = _leaf(256)
	_check(not Cuts.validate(wide).is_empty(), "別の枝に分けても全体の上限を越えない")


# 絵も音も要らない、異なるIDを持つ字幕だけの子を用意する。
func _leaf(count: int) -> Dictionary:
	var tracks := []
	for i in count:
		tracks.append({"id":"caption-%d" % i, "kind": "text", "start":0.0, "end":2.0})
	return {"duration":2.0, "tracks":tracks}


# 直接演出を保存する側の子トラックを作る。
func _composition(id: String, start: float, end: float, child: Dictionary) -> Dictionary:
	return {"id":id, "kind":"composition", "start":start, "end":end, "shot":child}


# 不一致だけをログへ出す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passes += 1
	else:
		_fails += 1
		print("NG: " + label)
	return ok
