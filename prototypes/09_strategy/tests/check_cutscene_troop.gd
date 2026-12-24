# #629：部隊の帯の並び・描く順・動き・向きの計算。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Troop := preload("res://scripts/strategy/cutscene_troop.gd")
const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
var passed := 0
var failed := 0


# 右→停止→左→停止→下→停止→上→停止 の順に歩く帯。
func walking(troop := {}) -> Dictionary:
	var x: Array = [[0.0, 500.0], [1.0, 600.0], [2.0, 600.0], [3.0, 500.0]]
	var y: Array = [[0.0, 500.0], [4.0, 500.0], [5.0, 600.0], [6.0, 600.0], [7.0, 500.0]]
	var track := {"id": "p1", "kind": "portrait", "start": 1.0, "end": 10.0, "source": SAMPLE,
		"properties": {"clip": "idle", "x": 500.0, "y": 500.0}, "keys": {"x": x, "y": y}}
	track.troop = Troop.DEFAULTS.merged(troop, true)
	return track


func shot(track: Dictionary) -> Dictionary:
	return {"duration": 10.0, "tracks": [track], "markers": []}


func _initialize() -> void:
	var found := Troop.members(Troop.DEFAULTS)
	var unique := {}
	var ordered := true
	for i in found.size():
		unique[found[i]] = true
		ordered = ordered and (i == 0 or found[i].y >= found[i - 1].y)
	check(found.size() == 12 and unique.size() == 12 and ordered, "12人4列は12の位置で奥から順")
	check(found[0] == Vector2(-72, -24) and found[11] == Vector2(72, 24), "中央が帯の位置")
	var odd := Troop.members({"count": 10, "columns": 4})
	check(odd.size() == 10 and odd[8].y == odd[9].y and odd[8].y > odd[7].y, "端数の列も数が合う")
	check(Troop.members({"count": 1, "columns": 4}) == PackedVector2Array([Vector2.ZERO]), "1人は帯の位置")
	check(Troop.members({"count": 64, "columns": 16}).size() == 64, "64人")

	var track := walking()
	for row: Array in [[0.5, true, "near", 1.0, "右"], [1.5, false, "near", 1.0, "右の後"],
			[2.5, true, "near", -1.0, "左"], [3.5, false, "near", -1.0, "左の後"],
			[4.5, true, "near", 1.0, "下"], [5.5, false, "near", 1.0, "下の後"],
			[6.5, true, "far", 1.0, "上"], [8.0, false, "far", 1.0, "上の後"]]:
		var got := Troop.state(track, 1.0 + row[0])
		check(got.moving == row[1] and got.facing == row[2] and got.mirror == row[3], "%s：%s" % [row[4], got])
	var keyed := walking()
	keyed.keys.facing = [[0.0, "far"]]
	check(Troop.state(keyed, 1.5).facing == "far", "向きのキーがあればそちら")
	var fixed := walking({"auto_face": false})
	check(Troop.state(fixed, 3.5).mirror == 1.0 and Troop.state(fixed, 7.5).facing == "near", "合わせない設定")

	var document := shot(track)
	var forward := {}
	for step in 91:
		var at := step * 0.1
		var frames: Array = Cuts.sample(document, at).portraits
		if not frames.is_empty():
			forward[step] = [frames[0].troop, frames[0].troop_seconds]
	var same := true
	var reversed: Array = forward.keys()
	reversed.reverse()
	for step: int in reversed:
		var frame: Dictionary = Cuts.sample(document, step * 0.1).portraits[0]
		same = same and [frame.troop, frame.troop_seconds] == forward[step]
	check(same and not forward.is_empty(), "前から再生してもシークしても同じ")
	var frame: Dictionary = Cuts.sample(document, 1.5).portraits[0]
	check(frame.troop.clip == "walk" and Troop.member_seconds(frame, 1) > Troop.member_seconds(frame, 0), "歩きは番号でずれる")
	frame = Cuts.sample(document, 2.5).portraits[0]
	check(frame.troop.clip == "idle" and Troop.member_seconds(frame, 1) == Troop.member_seconds(frame, 0), "止まると待機")

	# 歩いている途中でクリック待ち：場所は止まり、待機の動きが経過時間で続く。
	var clock := {"stops": PackedFloat64Array([1.5]), "waits": PackedFloat64Array([2.0]), "e": 3.0}
	var waiting: Dictionary = Cuts.sample(document, 1.5, true, null, clock).portraits[0]
	check(not waiting.troop.moving and waiting.troop.clip == "idle" and waiting.troop.mirror == 1.0
		and is_equal_approx(waiting.troop_seconds, 2.0) and waiting.pose.x == 550.0, "クリック待ち：%s %s" % [waiting.troop.moving, waiting.troop_seconds])
	clock.e = 3.5
	var after: Dictionary = Cuts.sample(document, 1.5, true, null, clock).portraits[0]
	check(after.troop == waiting.troop and is_equal_approx(after.troop_seconds, 2.5), "待ちの間に秒が進む")

	check(Cuts.validate(shot(walking())).is_empty(), "正しい指定：" + Cuts.validate(shot(walking())))
	for bad: Dictionary in [{"count": 0}, {"count": 65}, {"columns": 17}, {"gap_x": -1}, {"gap_y": 501},
			{"stand": 1}, {"auto_face": "yes"}, {"count": 1.5}]:
		check(not Cuts.validate(shot(walking(bad))).is_empty(), "範囲外を断る：%s" % bad)
	var other := {"id": "b", "kind": "background", "start": 0.0, "end": 1.0, "source": "", "troop": {}}
	check(Troop.problem(other).is_empty() and not Cuts.validate(shot(other)).is_empty(), "立ち絵以外は断る")
	var plain := walking()
	plain.erase("troop")
	check(not Cuts.sample(shot(plain), 1.5).portraits[0].has("troop"), "troop 無しは今まで通り")
	# 時間制御（半速）が掛かっていても、待ちが無ければ歩く。
	var slow := {"id": "p1", "kind": "portrait", "layer": 2, "start": 0.0, "end": 10.0, "source": SAMPLE,
		"properties": {"clip": "idle", "x": 100.0, "y": 500.0}, "keys": {"x": [[0.0, 100.0], [10.0, 1100.0]]},
		"troop": Troop.DEFAULTS.duplicate()}
	var control := {"id": "tc", "kind": Cuts.TIME_CONTROL_OBJECT, "layer": 1, "start": 0.0, "end": 10.0,
		"properties": {"position": 0.0}, "keys": {"position": [[0.0, 0.0], [10.0, 300.0]]}}
	var timed_shot := {"duration": 10.0, "layer_order": "free", "tracks": [control, slow], "markers": []}
	var free: Dictionary = Cuts.sample(timed_shot, 2.0, false)
	var clocked: Dictionary = Cuts.sample(timed_shot, 2.0, false, null, {"e": 2.0,
		"stops": PackedFloat64Array(), "waits": PackedFloat64Array()})
	var a: Dictionary = free.portraits[0]
	var b: Dictionary = clocked.portraits[0]
	check(a.troop.moving and b.troop.moving and is_equal_approx(a.troop_seconds, b.troop_seconds),
		"時間制御の下でも、時計の有り無しで同じ歩き %s %s" % [a.troop_seconds, b.troop_seconds])
	print("部隊の帯の計算　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
