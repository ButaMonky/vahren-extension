# 作者の画面で波を作り、持ち運んだ演出を戦略と通常戦闘で確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Model := preload("res://scripts/strategy/cutscene_sample.gd")
const Playback := preload("res://scripts/strategy/scenario_event_view.gd")


# 元の素材と音を含む台本に、編集画面から波の帯を足す。
func _make_source(folder: String) -> bool:
	if not super._make_source(folder):
		return false
	var path := folder.path_join(SOURCE)
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "編集する作品を開く"):
		return false
	var editor := Editor.new()
	editor.initial_data = doc.data
	root.add_child(editor)
	if not _check(_press(editor, "イベントを作る"), "イベント編集を開く"):
		editor.queue_free()
		return false
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	var bench = events._shot
	var picker: OptionButton = bench.find_child("StoryTrackKind", true, false)
	for i in picker.item_count:
		if picker.get_item_metadata(i) == Model.REGION_DISTORTION:
			picker.select(i)
			break
	var add: Button = bench.find_child("StoryTrackAdd", true, false)
	add.pressed.emit()
	var amount: SpinBox = bench.find_child("DistortionBase_amount", true, false)
	if not _check(amount != null, "ゆがみの帯を一覧から追加し、揺れの幅を表示する"):
		editor.queue_free()
		return false
	amount.value = 21
	var shot: Dictionary = editor.doc.data.events[0].nodes[0].shot
	_check(shot.tracks[-1].properties.amount == 21.0, "幅の入力が帯に保存される")
	var saved := _check(editor.doc.save(path) == OK and doc.open(path) == OK
		and doc.data.events[0].nodes[0].shot.tracks[-1].properties.amount == 21.0, "波を保存して開き直す")
	editor.free()
	return saved


# 通常戦闘までの既存の確認に、GPUへの波の入力確認を加える。
func _matches(view, time: float) -> bool:
	return super._matches(view, time) and _active_wave(view._cutscene)


# 波の画面コピーが動く状態で、保存した強さが描画に入っているかを調べる。
func _active_wave(canvas: Control) -> bool:
	var sample: Array = canvas.get("_ripples")
	if sample.is_empty() or sample[0].copy.copy_mode != BackBufferCopy.COPY_MODE_RECT:
		return false
	var amplitude: Vector2 = sample[0].material.get_shader_parameter("amplitude_pixels")
	return amplitude.length() > 0.0 and is_equal_approx(canvas.get("_pose").distortion_regions[0].pose.amount, 21.0)


# 収録した見本を戦略のプレイヤーで送り、章が既存の会話へつながるか検査する。
func _battle(path: String) -> void:
	await super._battle(path)
	if not _check(_press(current_scene, "水門の夜の見本を遊ぶ"), "タイトルから『水門の夜』を選べる"):
		return
	var data: Dictionary = current_scene.get("_workshop_scenario")
	if not _check(Editor.Document.validate(data).is_empty(), "見本の二つの場面と既存の章の参照が有効"):
		return
	var event: Dictionary = data.events[0]
	var player := Playback.new()
	player.project = data
	root.add_child(player)
	if _check(player.begin(event, {}), "戦略画面で『水門の夜』を開く"):
		player.set_process(false)
		player._canvas.seek(1.1)
		var ripples: Array = player._canvas._ripples
		_check(not ripples.is_empty() and ripples[0].copy.copy_mode == BackBufferCopy.COPY_MODE_RECT,
			"収録した水面の波が戦略の再生で有効になる")
		var capture := OS.get_environment("VAHREN_DISTORTION_CAPTURE")
		if not capture.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "水門の夜の再生画面を記録する")
	player.queue_free()
	await process_frame
