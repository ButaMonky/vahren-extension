# 項目のキー間で曲線・瞬時切り替えを、同じ時刻から繰り返し評価する。
extends SceneTree

const Keys := preload("res://scripts/keyframes.gd")
var success := 0
var failures := 0


func check(label: String, passed: bool) -> void:
	if passed:
		success += 1
	else:
		failures += 1
		print("NG ", label)


func _initialize() -> void:
	var slow := [[0, 0, "curve", [0.5, 0.0, 1.0, 0.0]], [2, 100]]
	var fast := [[0, 0, "curve", [0.0, 1.0, 0.5, 1.0]], [2, 100]]
	check("同じ時間でも曲線により進み方を変える", float(Keys.sample(slow, 1.0)) < 25.0 and float(Keys.sample(fast, 1.0)) > 75.0)
	check("同じ時刻へ戻しても曲線の値は同じ", Keys.sample(slow, 1.0) == Keys.sample(slow, 1.0))
	check("最初と最後はキーの値", Keys.sample(slow, 0.0) == 0.0 and Keys.sample(slow, 2.0) == 100.0)
	var line := [[0, 0, "curve", [0.2, 0.2, 0.8, 0.8]], [1, 1]]
	check("対角の曲線は等速", is_equal_approx(Keys.sample(line, 0.5), 0.5))
	check("従来の加速は変わらない", Keys.sample([[0, 0, "in"], [1, 8]], 0.5) == 1.0)
	check("切り替え方式は次のキーまで値を保つ", Keys.sample([[0, 2, "step"], [1, 4]], 0.99) == 2.0)
	check("制御点がない場合は等速", Keys.sample([[0, 0, "curve"], [1, 10]], 0.5) == 5.0)
	print("イージング：成功 %d、失敗 %d" % [success, failures])
	quit(int(failures > 0))
