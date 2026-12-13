# #1849 まとめ絵の横幅：絵が多いときに高さが上限を超えないよう、面積から横幅を選ぶ。自作の大きさだけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1849_atlas_width.gd
extends SceneTree

const View := preload("res://scripts/battle_view.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_check(View.atlas_width([]) == 1024, "絵が無ければ 1024")
	var few := []
	for i in 40:
		few.append(Vector2i(64, 64))
	_check(View.atlas_width(few) == 1024, "絵が少なければ今までどおり 1024")
	_check(View.atlas_width([Vector2i(1500, 40)]) == 2048, "1024 より広い絵が入る幅にする")
	var many := []
	for i in 700:
		many.append(Vector2i(256, 128))
	var aw := View.atlas_width(many)
	_check(aw <= 16384 and _height(many, aw) <= 16384, "絵が 700 枚でも高さが上限以内（幅 %d、高さ %d）" % [aw, _height(many, aw)])
	_check(_height(many, 1024) > 16384, "幅 1024 のままなら上限を超える（直す前の不具合）")
	print("check_issue_1849_atlas_width: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# battle_view.gd の _build_atlas と同じ詰め方で高さを数える。
static func _height(sizes: Array, aw: int) -> int:
	var x0 := 1
	var y0 := 1
	var row_h := 0
	for size: Vector2i in sizes:
		if x0 + size.x + 1 > aw:
			x0 = 1
			y0 += row_h + 1
			row_h = 0
		x0 += size.x + 1
		row_h = maxi(row_h, size.y)
	return y0 + row_h + 1


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
