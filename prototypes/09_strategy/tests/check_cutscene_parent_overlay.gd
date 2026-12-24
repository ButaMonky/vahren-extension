# #1189：子の時刻から親の時刻を求める計算を確かめる。
extends SceneTree

const Overlay := preload("res://scripts/strategy/cutscene_parent_overlay.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	var track := {"id": "c", "kind": "composition", "start": 2.0, "end": 3.0, "source_in": 1.0, "shot": {"duration": 4.0, "tracks": []}}
	_near(track, 1.5, 2.5, "帯2秒開始・子の1秒から：子1.5秒は親2.5秒")
	_near(track, 1.0, 2.0, "帯の頭")
	_near(track, 0.5, -1.0, "帯より前は使われない")
	_near(track, 2.0, -1.0, "帯の終わりは含まない")
	_check(Overlay.parent_time_for(track, 0.5).ranges == "1.00〜2.00", "出る範囲の文")
	var looped := {"id": "c", "kind": "composition", "start": 1.0, "end": 9.0, "loop": true, "source_in": 0.5,
		"loop_end": 2.0, "shot": {"duration": 2.0, "tracks": []}}
	_near(looped, 1.0, 1.5, "くり返しは最初の1周")
	_near(looped, 0.0, -1.0, "くり返しの範囲外は使われない")
	print("親の時刻の計算　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _near(track: Dictionary, child: float, want: float, label: String) -> void:
	var got: float = Overlay.parent_time_for(track, child).time
	_check(is_equal_approx(got, want), "%s（%f）" % [label, got])


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)
