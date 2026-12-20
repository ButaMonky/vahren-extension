# 原作の百分率、8ビット色、吹き飛ばし抽選上限を隣接する欄と取り違えない。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Editor := preload("res://scripts/strategy/classic_skill_editor.gd")
var failed := 0
var total := 0


func _check(ok: bool, label: String) -> void:
	total += 1
	if not ok:
		failed += 1
		print("失敗 ", label)


func _initialize() -> void:
	for a: int in [-1, 0, 1, 100, 255, 256]:
		var out := Classic.native_part({"a": a, "vt_chain": true, "resize_a": -2}, {})
		_check(out.a == (a if a > 0 and a <= 255 else 255) and out.resize_a == -2, "初期値 %d" % a)
	_check(Classic.native_part({"a": 0}, {}).a == 0, "独自データでは透明も許す")
	var bad := 0
	for pct in 101:
		var look := Looks.style({"d360": true, "alpha_tip": pct, "alpha_butt": 100 - pct})
		for a in 256:
			var colors := Looks.gradient_colors(Color8(255, 255, 255, a), look)
			if colors[0].a8 != int((a * pct + 50) / 100) or colors[2].a8 != int((a * (100 - pct) + 50) / 100):
				bad += 1
	_check(bad == 0, "百分率全組合せ 差 %d" % bad)
	var high := Looks.style({"vt_chain": true, "d360": true, "alpha_butt": 200})
	_check(Looks.gradient_colors(Color8(255,255,255,225), high)[2].a8 == 194, "上位バイト")
	_check(Looks.color_of("100,200,255") == Color8(100,200,255), "色成分")
	_check(Classic.ray_color("100,200,255,0") == 0x64c8ff00, "射線の色")
	var ground := {"vt_draw":true, "ground":"on*0", "time":90, "resize_a":-3}
	_check(Classic.native_part(ground, {}).time == 91, "地面の最後の減光コマ")
	_check(Classic.native_part(ground.merged({"next":["end"]}), {}).time == 90, "後続ありの時計は保持")
	var fixed := Looks.style({"vt_draw":true, "d360":true, "start_degree_type":4, "start_degree":0, "d360_adj":180})
	_check(is_equal_approx(absf(Looks.angle(fixed,Vector2(1,1),0)),PI), "静止画像の絶対角")
	for power: int in [1000000, 2000000, 100000000, 100000001]:
		var ok := power <= 100000000
		_check(Classic.part_problem({"knock_power": power}).is_empty() == ok, "部品 %d" % power)
		_check(Editor._parse(str(power), "num", 1, "knock_power").ok == ok, "入力 %d" % power)
	_check(not Classic.part_problem({"w": 2000000}).is_empty(), "無関係な上限を保つ")
	print("check_classic_numeric_units ", total, "件 失敗 ", failed)
	quit(1 if failed else 0)
