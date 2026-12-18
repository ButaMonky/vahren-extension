# 素材の描画面を置き換えたり閉じたりしても、使い終えた描画部品を保持しない。
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")

var _pass := 0
var _fail := 0
var _source: ImageTexture

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.7, 0.2, 0.1, 0.5))
	_source = ImageTexture.create_from_image(image)
	var blur := {"type": "blur", "enabled": true, "properties": {"range": 2.0, "aspect": 0.0},
		"keys": {"range": [[0.0, 2.0, "linear"], [1.0, 6.0, "linear"]]}}
	var invert := {"type": "invert", "enabled": true, "properties": {"strength": 50.0}}
	_check(Filters.validate([blur, invert]).is_empty(), "既存のぼかし・反転の設定をそのまま使う")
	_check(Filters.padding_for([blur]) == 11, "従来のキー最大値から余白を得る")

	var stack := _make([blur])
	var blur_old := _refs(stack)
	_check(blur_old.viewports.size() == 3 and blur_old.materials.size() == 2,
		"ぼかしは原画面と横縦の描画段を持つ")
	_check(stack.output != null and stack.output_size == Vector2i(38, 38),
		"ぼかしに余白を含んだ従来の出力がある")
	_check(_blur_values(stack, 2.0), "横、縦の順と開始時の半径を保つ")
	var output_id := _output_id(stack)
	stack.update(0.5)
	_check(_blur_values(stack, 4.0), "キーの中間値が両方のmaterialに届く")
	_check(output_id != 0 and _output_id(stack) == output_id and _still_same_materials(stack, blur_old.materials),
		"同じ出力とmaterialに値だけを更新する")

	stack.setup(_source, [invert])
	var invert_old := _refs(stack)
	_check(_inverted(stack) and invert_old.viewports.size() == 2 and invert_old.materials.size() == 1,
		"反転への置換で正しい出力・uniformを持つ")
	await _settle()
	_check(_remaining(blur_old.viewports) == 0, "置換したぼかしの描画面が残らない")
	_check(_remaining(blur_old.materials) == 0,
		"置換したぼかしのmaterialが残らない（残り %d）" % _remaining(blur_old.materials))
	_check(_inverted(stack) and _still_same_materials(stack, invert_old.materials),
		"旧部品の清掃後も現行反転のmaterialは利用可能")

	stack.setup(_source, [])
	_check(stack.padding == 0 and stack.output_size == Vector2i(16, 16) and stack.output != null
		and _refs(stack).materials.is_empty(), "素材だけへ戻ると元サイズで効果段は不要")
	await _settle()
	_check(_remaining(invert_old.viewports) == 0, "素材だけへ戻した反転の描画面が残らない")
	_check(_remaining(invert_old.materials) == 0,
		"素材だけへ戻した反転のmaterialが残らない（残り %d）" % _remaining(invert_old.materials))

	stack.setup(_source, [blur])
	var again := _refs(stack)
	_check(again.materials.size() == 2 and _blur_values(stack, 2.0), "置き直したぼかしが正常に戻る")
	stack.update(1.0)
	_check(_blur_values(stack, 6.0) and _still_same_materials(stack, again.materials),
		"置き直した既存methodが終点の値を更新する")
	var direct: WeakRef = weakref(stack)
	stack.free()
	await _settle()
	_check(direct.get_ref() == null and _remaining(again.viewports) == 0,
		"freeで所有ノードと旧描画面を破棄")
	_check(_remaining(again.materials) == 0,
		"freeでぼかしmaterialを解放（残り %d）" % _remaining(again.materials))

	var queued := _make([invert])
	var queued_weak: WeakRef = weakref(queued)
	var queued_old := _refs(queued)
	_check(_inverted(queued) and queued_old.materials.size() == 1, "別の所有ノードでも反転が独立して動く")
	queued.queue_free()
	await _settle()
	_check(queued_weak.get_ref() == null and _remaining(queued_old.viewports) == 0,
		"queue_freeで所有ノードと旧描画面を破棄")
	_check(_remaining(queued_old.materials) == 0,
		"queue_freeで反転materialを解放（残り %d）" % _remaining(queued_old.materials))

	print("フィルタ描画部品の再入場・解放：成功 %d 件、失敗 %d 件" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _make(filters: Array) -> Node:
	var stack := Filters.new()
	root.add_child(stack)
	stack.setup(_source, filters)
	return stack


func _refs(stack: Node) -> Dictionary:
	var viewports: Array[WeakRef] = []
	for v: Node in stack.find_children("*", "SubViewport", true, false):
		viewports.append(weakref(v))
	var materials: Array[WeakRef] = []
	var stages: Array = stack._passes
	for stage: Dictionary in stages:
		if stage.get("material") is ShaderMaterial:
			materials.append(weakref(stage.material))
	return {"viewports": viewports, "materials": materials}


func _remaining(refs: Array) -> int:
	return refs.filter(func(reference: WeakRef) -> bool: return reference.get_ref() != null).size()


func _still_same_materials(stack: Node, prior: Array[WeakRef]) -> bool:
	var current: Array[WeakRef] = _refs(stack).materials
	if current.size() != prior.size():
		return false
	for i in prior.size():
		if prior[i].get_ref() == null or not is_same(prior[i].get_ref(), current[i].get_ref()):
			return false
	return true


func _output_id(stack: Node) -> int:
	var result: Texture2D = stack.output
	return result.get_instance_id() if result != null else 0


func _blur_values(stack: Node, radius: float) -> bool:
	var passes: Array = stack._passes
	if passes.size() != 2:
		return false
	var h: ShaderMaterial = passes[0].material
	var v: ShaderMaterial = passes[1].material
	return h != null and v != null and h.get_shader_parameter("direction") == Vector2(1, 0) \
		and v.get_shader_parameter("direction") == Vector2(0, 1) \
		and is_equal_approx(float(h.get_shader_parameter("radius")), radius) \
		and is_equal_approx(float(v.get_shader_parameter("radius")), radius)


func _inverted(stack: Node) -> bool:
	var passes: Array = stack._passes
	if passes.size() != 1 or stack.output == null:
		return false
	var material: ShaderMaterial = passes[0].material
	return material != null and int(material.get_shader_parameter("mode")) == 7 \
		and is_equal_approx(float(material.get_shader_parameter("strength")), 0.5)


func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("NG：", label)
