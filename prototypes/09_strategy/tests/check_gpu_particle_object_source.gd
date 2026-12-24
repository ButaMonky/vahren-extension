# パーティクル拡張②④（docs/codex/tasks/PARTICLE-OBJECT-SOURCE.md）の計算だけの試験。
# GPU粒子の帯の発生源に「舞台の物（帯）」を選ぶ・物に付いていく、の検査・位置のキー・ワイプ中の立ち絵の扱いを確かめる。
# 画面なしで動かす：godot --headless --path . --script res://tests/check_gpu_particle_object_source.gd
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const Presets := preload("res://scripts/strategy/cutscene_gpu_presets.gd")
const FIGURE := "res://assets/chips/knight_0.png"

var passed := 0
var failed := 0


func _initialize() -> void:
	_check_validate()
	_check_position_keys()
	_check_wipe_hides_portrait()
	_check_old_scripts()
	_check_preset()
	print("GPU粒子の舞台の物と付いていく先　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 立ち絵1本とGPU粒子の帯1本の台本。gpu は帯の設定。
func _scene(gpu: Dictionary, portrait_source := FIGURE) -> Dictionary:
	return {"duration": 4.0, "layer_order": "free", "tracks": [
		{"kind": "portrait", "id": "hero", "start": 0.0, "end": 4.0, "source": portrait_source,
			"properties": {"x": 600.0, "y": 500.0}},
		{"kind": Cuts.GPU_PARTICLE, "id": "dust", "start": 1.0, "end": 3.0, "gpu": gpu}]}


# 合格試験1：object＋target・attach の正常／自分自身・存在しない帯・骨の人物で問題文。
func _check_validate() -> void:
	var object := {"behavior": "explode", "emitter": {"kind": "object", "target": "hero", "step": 2,
		"wipe": {"angle": 0, "start": 0.2, "duration": 1.2, "feather": 0.1}}}
	_check(Cuts.validate(_scene(object)).is_empty(), "object の発生源と target を保存できる：" + Cuts.validate(_scene(object)))
	var follow := {"behavior": "continuous", "attach": {"target": "hero", "x": 0, "y": -40}}
	_check(Cuts.validate(_scene(follow)).is_empty(), "attach を保存できる：" + Cuts.validate(_scene(follow)))
	var both := object.duplicate(true)
	both["attach"] = {"target": "hero", "x": 10.0, "y": 0.0}
	_check(Cuts.validate(_scene(both)).is_empty(), "object と attach を一緒に保存できる：" + Cuts.validate(_scene(both)))
	var own := {"attach": {"target": "dust"}}
	var problem := Cuts.validate(_scene(own))
	_check(problem.contains("自分自身"), "attach に自分自身を選ぶと問題文：" + problem)
	var own_object := {"emitter": {"kind": "object", "target": "dust"}}
	problem = Cuts.validate(_scene(own_object))
	_check(problem.contains("自分自身"), "発生源に自分自身を選ぶと問題文：" + problem)
	var missing := {"attach": {"target": "nobody"}}
	problem = Cuts.validate(_scene(missing))
	_check(problem.contains("nobody") and problem.contains("ありません"), "存在しない帯に付けると問題文：" + problem)
	problem = Cuts.validate(_scene({"emitter": {"kind": "object", "target": "nobody"}}))
	_check(problem.contains("ありません"), "存在しない発生源の帯で問題文：" + problem)
	problem = Gpu.validate({"attach": {"target": "hero", "z": 1.0}})
	_check(not problem.is_empty(), "attach に使えない項目があれば問題文：" + problem)
	problem = Gpu.validate({"children": {"attach": {"target": "hero"}}})
	_check(not problem.is_empty(), "子の粒には付いていく先を書けない：" + problem)
	# 骨の付いた人物は台本としては保存でき、帯の問題として出す（他の帯は描き続ける）。
	var bone := _scene(object, "actor.json")
	_check(Cuts.validate(bone).is_empty(), "骨の人物を選んでも台本全体は壊さない")
	problem = Cuts.gpu_object_problem(bone.tracks[1], bone.tracks[0])
	_check(problem.begins_with("骨の付いた人物などは、まだ発生源に選べません"), "骨の人物で帯の問題文：" + problem)
	var troop := _scene(object)
	troop.tracks[0].troop = {}
	_check(Cuts.gpu_object_problem(troop.tracks[1], troop.tracks[0]) == Cuts.GPU_OBJECT_PROBLEM, "部隊も帯の問題文")
	var empty := _scene({"emitter": {"kind": "object", "target": ""}})
	_check(Cuts.validate(empty).is_empty(), "target が空でも台本は保存できる（見本を使った直後）")
	problem = Cuts.gpu_object_problem(empty.tracks[1], {})
	_check(problem.contains("帯を選んでください"), "target が空なら「帯を選んでください」：" + problem)
	_check(Cuts.gpu_object_problem(_scene(object).tracks[1], _scene(object).tracks[0]).is_empty(), "一枚絵の立ち絵は問題なし")
	var background := _scene({"attach": {"target": "sky"}})
	background.tracks.append({"kind": "background", "id": "sky", "start": 0.0, "end": 4.0})
	problem = Cuts.validate(background)
	_check(problem.contains("位置を持つ物"), "背景には付けられない：" + problem)
	_check(Cuts.gpu_link_uses(_scene(follow), "hero") and not Cuts.gpu_link_uses(_scene({}), "hero"),
		"参照されている帯を見分けられる（消す前の確認）")


# 合格試験2：付ける先が x を 0→300 に動くとき、position_keys が始まり 0・終わり 300（帯の単位）になる。
func _check_position_keys() -> void:
	var scene := _scene({"behavior": "continuous", "attach": {"target": "hero", "x": 5.0, "y": -40.0}})
	var hero: Dictionary = scene.tracks[0]
	# GPU帯の時間（1〜3秒）で x が 0→300 に動く。
	hero.keys = {"x": [[1.0, 0.0, "linear"], [3.0, 300.0, "linear"]]}
	var band: Dictionary = scene.tracks[1]
	var linked := Cuts.gpu_linked(band, hero)
	var keys: Array = linked.gpu.position_keys
	_check(linked.problem.is_empty() and keys.size() == 61, "1/30 秒ごとにキーを作る（%d個）" % keys.size())
	if keys.size() >= 2:
		_check(is_zero_approx(float(keys[0][0])) and is_zero_approx(float(keys[0][1])), "始まりは時刻0・位置0：%s" % str(keys[0]))
		_check(is_equal_approx(float(keys.back()[0]), 2.0) and is_equal_approx(float(keys.back()[1]), 300.0)
			and is_zero_approx(float(keys.back()[2])), "終わりは時刻2・位置300：%s" % str(keys.back()))
	var anchor: Transform2D = linked.anchor
	_check(anchor.origin.is_equal_approx(Vector2(5.0, 460.0)) and anchor.x == Vector2.RIGHT,
		"帯の原点は開始時の付ける先の位置＋ずれ（位置だけ）：%s" % str(anchor))
	_check(Gpu.validate(linked.gpu).is_empty(), "変換した設定も検査を通る：" + Gpu.validate(linked.gpu))
	# 長い帯ではキーを 256 個に抑える。
	band.end = 4.0
	band.start = 0.0
	var long_keys: Array = Cuts.gpu_linked(band, hero).gpu.position_keys
	scene.duration = 4.0
	_check(long_keys.size() <= Gpu.MAX_KEYS, "キーは %d 個まで（%d個）" % [Gpu.MAX_KEYS, long_keys.size()])
	var long_band := band.duplicate(true)
	long_band.end = 60.0
	_check(Cuts.gpu_linked(long_band, hero).gpu.position_keys.size() == Gpu.MAX_KEYS, "60秒の帯でも 256 個")
	# 帯の拡大は帯の単位に戻す（拡大 2 倍なら 150）。
	var scaled := scene.duplicate(true)
	scaled.tracks[1].properties = {"scale": 2.0}
	var half: Array = Cuts.gpu_linked(scaled.tracks[1], scaled.tracks[0]).gpu.position_keys
	_check(is_equal_approx(float(half.back()[1]), 150.0), "帯の拡大の分だけ帯の単位に直す：%s" % str(half.back()))
	# object の発生源は付ける先の回転・拡大も掛ける。立ち絵の既定の拡大は 6 倍なので、300 は帯の単位で 50。
	var object := _scene({"emitter": {"kind": "object", "target": "hero"}})
	object.tracks[0].keys = hero.keys.duplicate(true)
	var object_linked := Cuts.gpu_linked(object.tracks[1], object.tracks[0])
	_check(object_linked.object and object_linked.source == FIGURE and is_equal_approx(object_linked.anchor.x.x, 6.0)
		and is_equal_approx(float(object_linked.gpu.position_keys.back()[1]), 50.0),
		"object は付ける先の拡大も帯に掛ける：%s" % str(object_linked.gpu.position_keys.back()))
	# sample の1コマに参照先が付く。
	var frame: Dictionary = Cuts.sample(scene, 2.0).gpu_particles[0]
	_check(frame.has("gpu_link") and frame.gpu_link.target.id == "hero", "再生の1コマに付ける先が付く")


# 合格試験3：ワイプ中は付ける先の立ち絵が描かれない。ワイプ前は描かれる。
func _check_wipe_hides_portrait() -> void:
	var gpu := {"behavior": "explode", "emitter": {"kind": "object", "target": "hero", "step": 2,
		"wipe": {"angle": 0, "start": 0.2, "duration": 1.2, "feather": 0.1}}}
	var scene := _scene(gpu)
	scene.tracks[0].properties.opacity = 0.8
	var before := Cuts.sample(scene, 1.1)
	_check(_hero(before).pose.opacity == 0.8 and not before.gpu_particles[0].gpu_link.hiding, "ワイプ前は立ち絵を描く")
	var early := Cuts.sample(scene, 0.5)
	_check(_hero(early).pose.opacity == 0.8, "GPU帯の前も立ち絵を描く")
	var during := Cuts.sample(scene, 1.5)
	var band: Dictionary = during.gpu_particles[0]
	_check(_hero(during).pose.opacity == 0.0 and band.gpu_link.hiding and is_equal_approx(band.gpu_link.target_opacity, 0.8),
		"ワイプ中は立ち絵を描かず、写しに今の不透明度（0.8）を渡す")
	_check(_hero(Cuts.sample(scene, 3.5)).pose.opacity == 0.0, "GPU帯の後も人物は消えたまま")
	# ワイプが無いときは立ち絵はそのまま（不透明度のキーでフェードする）。
	var plain := _scene({"behavior": "continuous", "emitter": {"kind": "object", "target": "hero", "step": 2}})
	_check(_hero(Cuts.sample(plain, 2.0)).pose.opacity == 1.0, "ワイプが無ければ立ち絵は描かれる")
	# 骨の人物を選んだ帯は写しを描けないので、人物も消さない。
	var bone := _scene(gpu, "actor.json")
	_check(_hero(Cuts.sample(bone, 2.0)).pose.opacity == 1.0, "発生源に使えない人物は消さない")


# 立ち絵の1コマ。
func _hero(pose: Dictionary) -> Dictionary:
	for frame: Dictionary in pose.portraits:
		if frame.id == "hero":
			return frame
	return {"pose": {}}


# 合格試験5（計算側）：object・attach の無い台本は、検査結果も再生の1コマも今までと同じ。
func _check_old_scripts() -> void:
	var gpu := {"behavior": "explode", "count": 20, "emitter": {"kind": "box", "width": 40, "height": 40},
		"position_keys": [[0.0, 0.0, 0.0], [1.0, 50.0, 0.0]]}
	var scene := _scene(gpu)
	_check(Cuts.validate(scene).is_empty(), "古い台本は今までどおり検査を通る")
	var frame: Dictionary = Cuts.sample(scene, 2.0).gpu_particles[0]
	_check(not frame.has("gpu_link") and frame.keys().size() == 5, "古い台本の1コマに新しい項目が付かない：%s" % str(frame.keys()))
	var merged := Gpu.merged(gpu)
	_check(merged.emitter.kind == "box" and merged.attach.is_empty() and merged.position_keys == gpu.position_keys,
		"古い設定の既定値の補いは付いていく先を空にする")
	_check(Gpu.validate({"emitter": {"kind": "box", "wipe": {"duration": 1.0}}}).contains("元絵を消すには"),
		"点や四角にワイプを付けると今までどおり問題文")


# 新しい見本「消える：人物が粒になる（ワイプ）」：target は空で、選んだ後に帯を選ぶ。
func _check_preset() -> void:
	var settings := Presets.make("object_vanish")
	_check(Presets.LABELS.get("object_vanish") == "消える：人物が粒になる（ワイプ）", "見本の名前")
	_check(settings.emitter.kind == "object" and settings.emitter.target == "" and not settings.emitter.wipe.is_empty()
		and Gpu.validate(settings).is_empty(), "見本は object・target 空・ワイプ付きで検査を通る")
	var node := Gpu.new()
	var made := node.setup(settings, load(FIGURE))
	_check(made.is_empty() and node.count > 0, "見本は立ち絵の絵から粒を作れる（%d個）%s" % [node.count, made])
	node.free()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
