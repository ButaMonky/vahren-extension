# 今開いている作品に合わせて、スクリプトが読むフォルダ（cutscene_script_assets.gd の root）を切り替える（#2673 段階6a）。
# 持ち出し作品を開いている時はその JSON があるフォルダ、それ以外は同梱の res://data/strategy。
#   遊ぶ時（試遊を含む）：bridge.gd の core の setter が set_play を呼ぶ。
#   制作中：strategy_map_editor.gd が set_editor で「今の作品のフォルダを返す関数」を預け、使う直前に sync で読み直す。
extends RefCounted

const Assets := preload("cutscene_script_assets.gd")

static var _play := Assets.BUNDLED_ROOT
static var _editor := Callable()


static func set_play(folder: String) -> void:
	_play = folder if not folder.is_empty() else Assets.BUNDLED_ROOT
	_apply(_play)


# 空の Callable を渡すと（制作画面を閉じた時）、遊ぶ側の値に戻る。
static func set_editor(getter: Callable) -> void:
	_editor = getter
	if not _editor.is_valid():
		_apply(_play)


# 制作中だけ、預かった関数の値で root を書き直す（空なら同梱）。制作中でなければ何もしない。
static func sync() -> void:
	if _editor.is_valid():
		var folder := str(_editor.call())
		_apply(folder if not folder.is_empty() else Assets.BUNDLED_ROOT)


# 値が実際に変わる時だけ、共有の記憶も空にする。
static func _apply(folder: String) -> void:
	if Assets.root != folder:
		Assets.root = folder
		Assets.clear()
