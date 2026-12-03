# シートのコマ数・時間・全コマ共通の足元を確認する。
extends SceneTree

const EXPORTER := "res://scripts/editor/motion_sprite_atlas.gd"
const Rig := preload("res://scripts/motion_rig.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
var ok := 0
var ng := 0


func _initialize() -> void:
	if _check(ResourceLoader.exists(EXPORTER), "モーションのシート書き出しを読める"):
		_run(load(EXPORTER))
	print("シートの枠と時刻　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 尺で割り切れない FPS と、同じ足元の余白を検査する。
func _run(exporter: Script) -> void:
	var data := Rig.load_file(SAMPLE)
	var plan: Dictionary = exporter.prepare(data, SAMPLE, "spear", "near", 12, 3)
	if not _check(plan.get("error", "").is_empty() and plan.has("times"), "手前の槍突きの枠を計算する"):
		return
	_check(plan.times.size() == 10 and plan.times[0] == 83 and plan.times[-1] == 30
		and plan.times.reduce(func(a: int, b: int) -> int: return a + b, 0) == 780,
		"終端を二重に描かず、最後の短いコマを含めて尺が一致する")
	var wide: Dictionary = exporter.prepare(data, SAMPLE, "spear", "near", 12, 9)
	_check(wide.size == plan.size + Vector2i(12, 12) and wide.foot == plan.foot + Vector2i(6, 6),
		"余白を増やしても足元と絵の相対位置が動かない")
	var far: Dictionary = exporter.prepare(data, SAMPLE, "spear", "far", 12, 3)
	_check(far.get("error", "").is_empty() and far.poses[0] != plan.poses[0],
		"奥向きの画像と重なりを評価する")
	var part_only_far := data.duplicate(true)
	part_only_far.parts[0].image = ""
	var with_empty: Dictionary = exporter.prepare(part_only_far, SAMPLE, "spear", "near", 12, 3)
	_check(not with_empty.has("error") and with_empty.poses[0].parts.size() + 1 == plan.poses[0].parts.size(),
		"選んだ向きに絵がないパーツを飛ばして残りを描く")
	var empty: Dictionary = exporter.prepare(data, SAMPLE, "missing", "near", 12, 3)
	_check(not empty.get("error", "").is_empty(), "存在しない動きを書き出さない")
	var huge := data.duplicate(true)
	huge.clips.spear.duration = 20.0
	_check(not exporter.prepare(huge, SAMPLE, "spear", "near", 60, 3).get("error", "").is_empty(),
		"コマ数の上限をファイル作成前に検査する")


# 失敗した条件だけを表示する。
func _check(value: bool, caption: String) -> bool:
	if value:
		ok += 1
	else:
		ng += 1
		print("NG " + caption)
	return value
