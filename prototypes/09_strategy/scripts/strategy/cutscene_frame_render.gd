# 編集中のシーンの1コマを、シーンの大きさの画像に描く（#1563 書き出し・クリップボード用）。
# 下見とは別の描画面（見えない SubViewport）に同じ作品を出し直して描くので、操作枠や編集用の下地は写らない。
# transparent が真なら、背景の下地を塗らずに透明のまま残す（「背景透過」）。
extends RefCounted

const Canvas := preload("cutscene_canvas.gd")
const Cuts := preload("cutscene_sample.gd")


# 背景の下地を塗るかどうかだけを切り替えた描画面。
class FrameCanvas extends "res://scripts/strategy/cutscene_canvas.gd":
	var transparent := false

	func draws_opaque_backdrop() -> bool:
		return not transparent and super.draws_opaque_backdrop()


var _viewport: SubViewport
var _canvas: FrameCanvas
var _source: Dictionary


# board の子に見えない描画面を作る。使い終わったら close() で消す。
# document を渡せばその作品（バッチ出力の別シーン）を、無ければ下見と同じ作品を描く。
func open(board: Control, transparent := false, document: Dictionary = {}) -> void:
	var source: Variant = board._canvas
	_source = source.shot if document.is_empty() else document
	var size := Vector2i(Cuts.scene_size(_source).round())
	_viewport = SubViewport.new()
	_viewport.name = &"StoryFrameRender"
	_viewport.size = Vector2i(maxi(1, size.x), maxi(1, size.y))
	_viewport.transparent_bg = transparent
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
	_canvas = FrameCanvas.new()
	_canvas.transparent = transparent
	_viewport.add_child(_canvas)
	_canvas.size = Vector2(_viewport.size)
	_canvas.present(_source)
	# 下見で隠した帯・消音・単独表示は、今のシーンの書き出し（バッチの Root も）でも同じにする。
	if is_same(_source, source.shot):
		_canvas.set_preview_tracks(source._preview_hidden, source._preview_muted, source._preview_solo)


# at 秒のコマを描いて画像で返す。描き終わるまで待つ（await で呼ぶ）。
func frame(at: float) -> Image:
	_canvas.seek(at, false, {"play_loops": false})
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	# 入れ子のシーンや効果の子画面は1回遅れて描けることがあるので、もう一度描く。
	# 画素を読むスクリプトは、読み戻しが揃う（pixels_settled）まで同じ時刻で描き直す（数回まで）。
	for attempt in 6:
		if not is_instance_valid(_viewport):
			return null
		if attempt > 0:
			if _canvas.pixels_settled():
				break
			_canvas.seek(at, false, {"play_loops": false})
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	if not is_instance_valid(_viewport):
		return null
	var image := _viewport.get_texture().get_image()
	if image != null:
		image.convert(Image.FORMAT_RGBA8)
	return image


func close() -> void:
	if is_instance_valid(_viewport):
		_viewport.queue_free()
	_viewport = null
	_canvas = null


# 1コマだけ描く近道。
static func render(board: Control, at: float, transparent := false) -> Image:
	var renderer := new()
	renderer.open(board, transparent)
	var image: Image = await renderer.frame(at)
	renderer.close()
	return image
