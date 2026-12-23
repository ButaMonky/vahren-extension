# AviUtl2 2.1.21a の背景と選択物は同じメニュー。未接続の行は無効にする。
extends RefCounted

const ROWS := [
	"貼り付け",
	"クリップボードにイメージをコピー",
	"クリップボードにイメージをコピー(背景透過)",
	"グリッド(XY軸)の表示",
	"グリッド(カメラ制御)の表示",
	"編集視点(カメラ制御)表示",
	"回転アンカーの表示",
	"クリッピングオブジェクトの視覚化",
	"音量レベルメーターの表示(プレビュー)",
	"フレーム移動時に音声を再生(プレビュー)",
]
# ×0.25・×0.5 は実機に無い自前の項目（#1210：短い動きを連続で見比べる）。
const SPEEDS := [
	"×0.25",
	"×0.5",
	"×1.0",
	"×1.2",
	"×1.5",
	"×2.0",
	"×3.0",
	"×5.0",
	"×8.0",
]
const OPTIONS := [
	"グリッド(XY軸)の設定",
	"グリッド(カメラ制御)の設定",
	"音量レベルメーターの設定",
	"再生中のみ音量レベルメーターを反映",
	"シングルクリックでオブジェクトをフォーカス(プレビュー)",
	"クリック時にオブジェクトのグループを選択(プレビュー)",
	"オブジェクトのスナップ(プレビュー)",
	"選択オブジェクトのアンカーを優先",
	"マウスホバー時に対象以外のアンカーを非表示",
	"オブジェクトの移動軌跡に点を表示",
	"オブジェクトの中心点を表示",
	"区間のアンカー表示をオブジェクトの中心位置にする",
	"ショートカットキー操作の再生はシーン再生を優先",
	"クリップボードにPNG形式でコピー",
]


static func open(hovered: Control, board: Variant) -> bool:
	var row: Control = board._preview_row
	if hovered == row.volume.key:
		row.volume.open_menu()
		return true
	if hovered == row.scrub or hovered == row.play:
		_open_transport(board)
		return true
	var stage: Control = board._preview_stage
	if hovered != stage and not stage.is_ancestor_of(hovered):
		return false
	var layout: Variant = board._panel_layout
	var guide: Variant = board._object_guide
	var menu := PopupMenu.new()
	menu.name = &"StoryPanelMenu"
	for label: String in ROWS:
		match label:
			"グリッド(XY軸)の表示":
				_switch(menu, label, stage.grid.visible, stage.grid.toggle.bind(board))
			"回転アンカーの表示":
				_switch(menu, label, guide.show_rotation, guide.toggle_rotation)
			"音量レベルメーターの表示(プレビュー)":
				_switch(menu, label, board._status.meter.visible, layout._toggle_view.bind(layout.LEVEL_METER))
			"グリッド(カメラ制御)の表示", "編集視点(カメラ制御)表示", "クリッピングオブジェクトの視覚化":
				var guides: Control = stage.camera_guides
				guides.setup(board)
				var which: String = preload("cutscene_main_menu.gd").CAMERA_GUIDES[label]
				_switch(menu, label, preload("cutscene_main_menu.gd").camera_guide_shown(board, label), guides.toggle.bind(which))
			"クリップボードにイメージをコピー", "クリップボードにイメージをコピー(背景透過)":
				var export := preload("cutscene_export_menu.gd")
				_action(menu, label, export.available(board, label), export.apply.bind(board, label))
			_:
				_disabled(menu, label)
	_speeds(menu, board)
	var zoom := PopupMenu.new()
	board._preview_row.lens.fill_sizes(zoom)
	menu.add_submenu_node_item("拡大表示", zoom)
	var options := PopupMenu.new()
	for label: String in OPTIONS:
		match label:
			"グリッド(XY軸)の設定":
				var index := options.item_count
				options.add_item(label)
				options.index_pressed.connect(func(i: int):
					if i == index:
						stage.grid.settings(board))
			"オブジェクトのスナップ(プレビュー)":
				var snap := board.find_child("StoryObjectGuideSnap", true, false) as BaseButton
				_switch(options, label, guide.snap_enabled, func(): snap.button_pressed = not snap.button_pressed)
			"オブジェクトの中心点を表示":
				_switch(options, label, guide.show_center, func():
					guide.show_center = not guide.show_center
					guide.queue_redraw())
			_:
				_disabled(options, label)
	menu.add_submenu_node_item("オプション", options)
	layout.append_menu(menu, "preview")
	_show_preview_menu(board, menu)
	return true


static func _disabled(menu: PopupMenu, label: String) -> void:
	menu.add_item(label)
	menu.set_item_disabled(menu.item_count - 1, true)


static func _switch(menu: PopupMenu, label: String, enabled: bool, action: Callable) -> void:
	var index := menu.item_count
	menu.add_check_item(label)
	menu.set_item_checked(index, enabled)
	menu.index_pressed.connect(func(i: int):
		if i == index:
			action.call())


# シーク部分と再生ボタンにはパネル配置を追加しない。映像面と倍率の候補は共通。
static func _open_transport(board: Control) -> void:
	var menu := PopupMenu.new()
	menu.name = &"StoryPanelMenu"
	var line: Control = board._timeline
	_action(menu, "再生", not board.shot.is_empty() and not board._playing, board._toggle)
	preload("cutscene_popup_style.gd").shortcut_hint(menu, menu.item_count - 1, "プレビュー再生・一時停止")
	_action(menu, "一時停止", board._playing, board.pause)
	_action(menu, "停止", board._play_start >= 0.0, board._stop_preview)
	_switch(menu, "繰り返し", board.preview_repeat, func(): board.preview_repeat = not board.preview_repeat)
	_disabled(menu, "再生バッファの最大まで取得して再生")
	_speeds(menu, board)
	# 編集時刻を動かすまま、入力窓は再生操作列を置いた窓に出す。
	var seek := preload("cutscene_seek_dialog.gd").open.bind(board, null, board._preview_row)
	_action(menu, "指定時間に移動", not board.shot.is_empty(), seek)
	_action(menu, "フレーム範囲選択を解除", line.frame_range.anchor >= 0, preload("cutscene_ruler_menu.gd")._clear.bind(line))
	_switch(menu, "フレーム範囲選択を再生範囲にする", board.preview_in_range,
		func(): board.preview_in_range = not board.preview_in_range)
	preload("cutscene_popup_style.gd").apply(menu)
	_show_preview_menu(board, menu)


static func _show_preview_menu(board: Control, menu: PopupMenu) -> void:
	# ポップアップへ解放が届くと、元の音量ボタンには解放が戻らない。
	board._preview_row.volume._cancel()
	board._panel_layout._show_popup(menu, "preview")


static func _action(menu: PopupMenu, label: String, enabled: bool, action: Callable) -> void:
	var index := menu.item_count
	menu.add_item(label)
	menu.set_item_disabled(index, not enabled)
	if enabled:
		menu.index_pressed.connect(func(i: int):
			if i == index:
				action.call())


static func speed_of(label: String) -> float:
	return label.substr(1).to_float()


static func _speeds(menu: PopupMenu, board: Control) -> void:
	var speed := PopupMenu.new()
	for label: String in SPEEDS:
		speed.add_radio_check_item(label)
		speed.set_item_checked(speed.item_count - 1, is_equal_approx(speed_of(label), board.preview_speed))
	speed.index_pressed.connect(func(i: int): board.set_preview_speed(speed_of(SPEEDS[i])))
	menu.add_submenu_node_item("再生速度", speed)
