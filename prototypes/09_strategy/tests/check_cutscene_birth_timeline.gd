# 台本の時刻と待ち時間を含む経過を、粒の出生前後で変換できることを確かめる。
extends SceneTree

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")

var _passed := 0
var _failed := 0


# 停止点とその前後、過去の複数の待ち、入れ子の時刻を照合する。
func _initialize() -> void:
	var clock := {
		"stops": PackedFloat64Array([2.0, 5.0, 8.0]),
		"waits": PackedFloat64Array([3.0, 0.0, 1.5]),
	}
	var timeline := Clock.BirthTimeline.new(clock)
	_check(timeline.elapsed_on_arrival(2.0) == 2.0 and timeline.elapsed_after_wait(2.0) == 5.0,
		"最初の停止点で到着と解除を区別する")
	_check(timeline.elapsed_on_arrival(5.0) == 8.0 and timeline.elapsed_after_wait(5.0) == 8.0,
		"待ち時間ゼロならその瞬間に解除する")
	_check(timeline.elapsed_on_arrival(8.0) == 11.0 and timeline.elapsed_after_wait(8.0) == 12.5,
		"二つ目の待ちは以前の待ちを含む")
	_check(timeline.local_at_elapsed(2.0) == 2.0 and timeline.local_at_elapsed(3.25) == 2.0
		and timeline.local_at_elapsed(5.0) == 2.0 and timeline.local_at_elapsed(5.125) == 2.125,
		"待ち区間は停止点、解除後は再び台本時刻が進む")
	_check(timeline.local_at_elapsed(8.0) == 5.0 and timeline.local_at_elapsed(10.99) < 8.0
		and timeline.local_at_elapsed(11.0) == 8.0 and timeline.local_at_elapsed(12.5) == 8.0
		and timeline.local_at_elapsed(12.51) > 8.0, "複数の境界で台本時刻が逆戻りしない")
	var nested := Clock.BirthTimeline.new(clock.merged({"origin": 1.25}))
	_check(nested.elapsed_on_arrival(0.75) == 2.0 and nested.elapsed_after_wait(0.75) == 5.0
		and nested.local_at_elapsed(4.0) == 0.75 and nested.local_at_elapsed(13.0) == 7.25,
		"入れ子の原点を越えて、経過を場面内の台本時刻に戻す")
	var partial := Clock.BirthTimeline.new({"stops": clock.stops, "waits": PackedFloat64Array([0.75])})
	_check(partial.elapsed_after_wait(8.0) == 8.75 and partial.local_at_elapsed(8.75) == 8.0,
		"まだ記録されていない待ち時間は足さない")
	var independent := Clock.BirthTimeline.new({})
	_check(independent.elapsed_on_arrival(2.25) == 2.25 and independent.elapsed_after_wait(2.25) == 2.25
		and independent.local_at_elapsed(2.25) == 2.25, "待ちがない場面の時刻は変えない")
	var roundtrip := true
	for i in 751:
		var at := float(i) * 0.017
		roundtrip = roundtrip and is_equal_approx(nested.local_at_elapsed(nested.elapsed_on_arrival(at)), at)
		roundtrip = roundtrip and is_equal_approx(nested.local_at_elapsed(nested.elapsed_after_wait(at)), at)
	_check(roundtrip, "入れ子で細かく時刻を往復しても元の台本時刻に戻る")
	var wait_now := Clock.BirthTimeline.new(clock.merged({"waits": PackedFloat64Array([3.0, 0.0, 2.5])}, true))
	_check(timeline.completed_wait_signature(8.0) == wait_now.completed_wait_signature(8.0)
		and timeline.completed_wait_signature(8.125) != wait_now.completed_wait_signature(8.125),
		"今の停止点では待ちが延びても、それより前に出た粒の時刻が変わらない")
	var redistributed := Clock.BirthTimeline.new(clock.merged({"waits": PackedFloat64Array([2.75, 0.25, 1.5])}, true))
	_check(timeline.completed_wait_signature(8.0) != redistributed.completed_wait_signature(8.0),
		"累計が同じでも、前の停止点ごとの待ちが違う履歴は区別する")
	_check(timeline.completed_wait_signature(1.0) != nested.completed_wait_signature(1.0),
		"過去の待ちがなくても入れ子の時刻の原点を区別する")
	_finish()


# 失敗した期待だけを表示する。
func _check(ok: bool, caption: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(caption)


# 試験の件数と終了コードを返す。
func _finish() -> void:
	print("出生時刻の変換　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
