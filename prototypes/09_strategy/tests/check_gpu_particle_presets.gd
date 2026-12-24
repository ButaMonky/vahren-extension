# GPU粒子の見本（カットエディターの「粒子の見本」）が、どれも検査を通り、粒を作れることを確かめる。
# 見本を足したときに、名前の付け忘れや使えない項目の書き間違いを見つけるための試験。
extends SceneTree

const Presets := preload("res://scripts/strategy/cutscene_gpu_presets.gd")
const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_check(Presets.PRESETS.size() >= 20, "見本が20種以上ある（%d種）" % Presets.PRESETS.size())
	for id: String in Presets.PRESETS:
		_check(Presets.LABELS.has(id), "%s に表示名がある" % id)
		var settings := Presets.make(id)
		var problem := Gpu.validate(settings)
		_check(problem.is_empty(), "%s が検査を通る %s" % [id, problem])
		# 文字の見本は書体の読み込みが要るので、作る試験は文字以外だけにする。
		if settings.get("emitter", {}).get("kind") != "text":
			var node := Gpu.new()
			# 舞台の物（帯）から出す見本は、立ち絵の絵を呼び出し側が渡す（パーティクル拡張②）。
			var figure: Texture2D = load("res://assets/chips/knight_0.png") if settings.get("emitter", {}).get("kind") == "object" else null
			var made := node.setup(settings, figure)
			_check(made.is_empty() and node.count > 0, "%s の粒を作れる（%d個）%s" % [id, node.count, made])
			node.free()
	for id: String in Presets.LABELS:
		_check(id.is_empty() or Presets.PRESETS.has(id), "表示名 %s に見本の中身がある" % id)
	# 取り出した見本を書き換えても、元の見本は変わらない。
	var copy := Presets.make("snow")
	copy.rate = 1
	_check(Presets.make("snow").rate == 60, "見本は複製して渡す")
	_finish()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok


func _finish() -> void:
	print("check_gpu_particle_presets: %d 件成功 / %d 件失敗" % [passed, failed])
	quit(1 if failed > 0 else 0)
