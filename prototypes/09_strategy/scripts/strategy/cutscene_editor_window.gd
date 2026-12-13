# カットシーンのレイヤー編集を単独で試す起動口。
# 編集中の作品には触れず、終了時に体験用の変更を破棄する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var board: Board

# ゲーム側の画面設定が終わってから単独窓の倍率を決める。
func _initialize() -> void:
	_open.call_deferred()

# この体験用ウィンドウだけ、ゲーム用の縮小を避ける。
func _fit_editor() -> void:
	var s := Vector2(root.size)
	if s.x < 16 or s.y < 16:
		return
	var scale := maxf(1.0, floorf(minf(s.x / 1920.0, s.y / 1080.0)))
	scale = minf(scale, minf(s.x / 1280.0, s.y / 720.0))
	root.content_scale_size = Vector2i((s / scale).round())

# 実際の編集画面を開き、時間軸を体験用の場面に合わせる。
func _open() -> void:
	root.title = "カットシーンエディター　｜　レイヤー編集 体験用（終了すると変更は消えます）"
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size_changed.connect(_fit_editor)
	_fit_editor()
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 12.0, "layer_order": "free",
		"markers": [{"name": "合図", "time": 6.0}],
		"tracks": [
			{"id":"title","name":"霧の渡し場","layer":1,"kind":"text","start":0.0,"end":4.0,"midpoints":[2.0],"properties":{"text":"霧の渡し場","x":960.0,"y":390.0}},
			{"id":"voice","name":"船頭","layer":2,"kind":"text","start":1.0,"end":5.0,"properties":{"text":"船を出すぞ。","x":960.0,"y":740.0}},
			{"id":"answer","name":"旅人","layer":3,"kind":"text","start":6.0,"end":9.0,"properties":{"text":"待ってくれ！","x":960.0,"y":740.0}},
			{"id":"dawn","name":"夜明け","layer":1,"kind":"text","start":9.0,"end":12.0,"properties":{"text":"夜明け","x":960.0,"y":390.0}}]}
	board.edit_shot(shot)
	board.select_track(board.shot.tracks.find_custom(func(track: Dictionary) -> bool: return track.id == "voice"))
	board.seek(1.5)
	await process_frame
	await process_frame
	board._timeline.fit_view()
