# #1563 演出エディターのショートカットキー表（キーマップ）。
# 利用者が変えたキーだけを user:// に保存する。
# 既存の処理は「既定のキー」を見て動くので、押されたキーを既定のキーへ読み替えて渡す（translate）。
extends RefCounted

# 1つの操作に2つまでキーを登録できる。2つ目は「予備のキー」。
const MediaKeys := preload("cutscene_media_keys.gd")
const SLOTS := 2
# [操作名, 既定のキー1, 既定のキー2]。並びは AviUtl2 2.1.21a が操作を登録する順（＝上のメニューの順。
# aviutl2-spec/settings-shortcut-keys.md 3.2・3.3）。操作名はメニュー(cutscene_main_menu.json)の項目名と同じ。
# テンキーのメディア操作は既定のキーを MediaKeys から取る（ここでは空）。
const COMMANDS := [
	["次のフレームに移動", "Right", ""],
	["前のフレームに移動", "Left", ""],
	["次のセクションに移動", "Down", ""],
	["前のセクションに移動", "Up", ""],
	["先頭のフレームに移動", "Home", ""],
	["最後のフレームに移動", "End", ""],
	["選択開始フレームに移動", "", ""],
	["選択終了フレームに移動", "", ""],
	["次のマークに移動", "", ""],
	["前のマークに移動", "", ""],
	["現在のフレームをマーク", "", ""],
	["カスタムフレーム次移動A", "PageDown", ""],
	["カスタムフレーム前移動A", "PageUp", ""],
	["カスタムフレーム次移動B", "", ""],
	["カスタムフレーム前移動B", "", ""],
	["カスタムフレーム次移動C", "", ""],
	["カスタムフレーム前移動C", "", ""],
	["カスタムフレーム次移動D", "", ""],
	["カスタムフレーム前移動D", "", ""],
	["指定時間に移動", "", ""],
	["オブジェクトを切り取り", "Ctrl+X", ""],
	["オブジェクトをコピー", "Ctrl+C", ""],
	["オブジェクトを貼り付け", "Ctrl+V", ""],
	["オブジェクトを削除", "Delete", ""],
	["オブジェクトを複製", "Ctrl+D", ""],
	["オブジェクトを分割", "S", ""],
	["オブジェクトを左側に詰める", "", ""],
	["オブジェクトを切り取りして詰める", "Ctrl+Shift+X", ""],
	["オブジェクトを切り出し", "Ctrl+T", ""],
	["オブジェクトの長さを変更", "", ""],
	["オブジェクト名を変更", "F2", ""],
	["オブジェクトの表示・非表示", "", ""],
	["オブジェクトのアンカー操作をロック", "L", ""],
	["選択範囲を切り取り", "", ""],
	["選択範囲を切り取りして詰める", "Shift+Delete", ""],
	["クリップボードにイメージをコピー", "", ""],
	["クリップボードにイメージをコピー(背景透過)", "", ""],
	["オブジェクトの中間点を追加", "P", ""],
	["オブジェクトの中間点を削除", "Shift+P", ""],
	["オブジェクトのグループ化", "Ctrl+G", ""],
	["オブジェクトのグループ解除", "Ctrl+Shift+G", ""],
	["上のオブジェクトでクリッピングの有効・無効", "", ""],
	["クリッピングオブジェクトの有効・無効", "", ""],
	["カメラ制御の対象オブジェクトの有効・無効", "", ""],
	["現在のフレームを選択開始フレームにする", "BracketLeft", ""],
	["現在のフレームを選択終了フレームにする", "BracketRight", ""],
	["フレーム範囲選択を解除", "", ""],
	["全てのオブジェクトを選択", "", ""],
	["現在のフレーム以降に開始するオブジェクトを選択", "", ""],
	["現在のフレーム以前に終了するオブジェクトを選択", "", ""],
	["現在のフレーム上にあるオブジェクトを選択", "", ""],
	["オブジェクトの開始点を揃える", "", ""],
	["オブジェクトの終了点を揃える", "", ""],
	["オブジェクトの開始終了点を揃える", "", ""],
	["オブジェクトを詰めて開始位置を揃える", "", ""],
	["オブジェクトを詰めて終了位置を揃える", "", ""],
	["オブジェクトを均等配置", "", ""],
	["現在のフレームのオブジェクトを選択", "Tab", ""],
	["現在のフレームのオブジェクトを選択(逆順)", "Shift+Tab", ""],
	["次のオブジェクトを選択", "Period", ""],
	["前のオブジェクトを選択", "Comma", ""],
	["現在のフレームにメディアオブジェクトを追加", "", ""],
	["現在のフレームにフィルタオブジェクトを追加", "", ""],
	["オブジェクトにフィルタ効果を追加", "E", ""],
	["オブジェクトにプリセットを適用", "", ""],
	["メディアを上に移動", "", ""],
	["メディアを下に移動", "", ""],
	["メディアを左に移動", "", ""],
	["メディアを右に移動", "", ""],
	["メディアを拡大", "", ""],
	["メディアを縮小", "", ""],
	["メディアを左回転", "", ""],
	["メディアを右回転", "", ""],
	["メディアを画面にフィット", "", ""],
	["メディアを正面に向ける", "", ""],
	["テキストを編集", "Ctrl+E", ""],
	["現在のレイヤーをロック", "L", ""],
	["現在のレイヤーを表示/非表示", "", ""],
	["現在以外のレイヤーを表示/非表示", "", ""],
	["現在のレイヤー名を変更", "", ""],
	["現在のレイヤーの上に挿入", "", ""],
	["現在のレイヤーを複製", "", ""],
	["現在のレイヤーを削除", "", ""],
	["シーンを新規作成", "", ""],
	["現在のシーンを複製", "", ""],
	["現在のシーンを削除", "", ""],
	["現在のシーン名を変更", "", ""],
	["現在のシーンを設定", "", ""],
	["現在のシーンのグリッド(BPM)を設定", "", ""],
	["オブジェクトが参照しているシーンに移動", "", ""],
	["次のシーンに進む(表示履歴)", "Alt+Period", ""],
	["前のシーンに戻る(表示履歴)", "Alt+Comma", ""],
	["元に戻す", "Ctrl+Z", ""],
	["やり直し", "Ctrl+Shift+Z", "Ctrl+Y"],
	["キャッシュを破棄", "F5", ""],
	["アプリケーションを再起動", "Ctrl+Alt+F5", ""],
	["プロジェクトを新規作成", "Ctrl+N", ""],
	["プロジェクトを開く", "Ctrl+O", ""],
	["プロジェクトを閉じる", "", ""],
	["プロジェクトを保存", "Ctrl+S", ""],
	["プロジェクトを別名で保存", "Ctrl+Shift+S", ""],
	["プロジェクトを保存して終了", "", ""],
	["終了", "", ""],
	["ショートカットキーの設定", "", ""],
	["オブジェクト追加メニューの設定", "", ""],
	["トラックバー移動メニューの設定", "", ""],
	["時間制御メニューの設定", "", ""],
	["プリセット色メニューの設定", "", ""],
	["フォントメニューの設定", "", ""],
	["入力プラグインの設定", "", ""],
	["出力プラグインの設定", "", ""],
	["バックアップ履歴の設定", "", ""],
	["キャッシュサイズの設定", "", ""],
	["コーデックの設定", "", ""],
	["ファイル出力の設定", "", ""],
	["共通操作の設定", "", ""],
	["画面の設定", "", ""],
	["ログの設定", "", ""],
	["言語の設定", "", ""],
	# ここから表示まわり（AviUtl2 では別の登録処理。3.3）。
	["ズームイン", "", ""],
	["ズームアウト", "", ""],
	["ズームイン(レイヤー)", "AsciiCircum", ""],
	["ズームアウト(レイヤー)", "BackSlash", ""],
	["レイヤーの縦幅を大きく", "Ctrl+AsciiCircum", ""],
	["レイヤーの縦幅を小さく", "Ctrl+BackSlash", ""],
	["グリッド(BPM)の表示", "", ""],
	["グリッド(XY軸)の表示", "", ""],
	["グリッド(カメラ制御)の表示", "", ""],
	["音声波形の表示", "", ""],
	["編集視点(カメラ制御)表示", "", ""],
	["回転アンカーの表示", "", ""],
	["クリッピングオブジェクトの視覚化", "", ""],
	["音量レベルメーターの表示", "", ""],
	["プレビュー再生・停止", "Space", ""],
	["プレビュー再生・一時停止", "Ctrl+Space", ""],
	["再生バッファの最大まで取得して再生", "Ctrl+Shift+Space", ""],
	["シーン再生・停止", "", ""],
	["シーン再生・一時停止", "", ""],
	["再生バッファの最大まで取得してシーン再生", "", ""],
	# Ex だけの操作（AviUtl2 には無い）。
	["オブジェクトを上のレイヤーに移動", "Ctrl+Up", ""],
	["オブジェクトを下のレイヤーに移動", "Ctrl+Down", ""],
]
# Ex に前からキーの処理がある操作。押されたキーは translate() で既定のキーへ読み替えて、その処理に渡す。
# これ以外の操作は、メニューと同じ処理をキーから呼ぶ（cutscene_main_menu.gd の run_shortcut）。
const KEY_HANDLED := {
	"次のフレームに移動": true, "前のフレームに移動": true, "先頭のフレームに移動": true, "最後のフレームに移動": true,
	"カスタムフレーム次移動A": true, "カスタムフレーム前移動A": true,
	"オブジェクトを切り取り": true, "オブジェクトをコピー": true, "オブジェクトを貼り付け": true,
	"オブジェクトを削除": true, "オブジェクトを複製": true, "オブジェクトを分割": true, "オブジェクト名を変更": true,
	"オブジェクトの中間点を追加": true, "オブジェクトの中間点を削除": true,
	"オブジェクトのグループ化": true, "オブジェクトのグループ解除": true,
	"現在のフレームのオブジェクトを選択": true, "現在のフレームのオブジェクトを選択(逆順)": true,
	"次のオブジェクトを選択": true, "前のオブジェクトを選択": true, "オブジェクトにフィルタ効果を追加": true,
	"メディアを上に移動": true, "メディアを下に移動": true, "メディアを左に移動": true, "メディアを右に移動": true,
	"メディアを拡大": true, "メディアを縮小": true, "メディアを左回転": true, "メディアを右回転": true,
	"元に戻す": true, "やり直し": true, "プレビュー再生・停止": true, "プレビュー再生・一時停止": true,
	"オブジェクトを上のレイヤーに移動": true, "オブジェクトを下のレイヤーに移動": true,
}
# AviUtl2 で既定から同じキーを分け合う操作（L）。重なりの注意を出さない。
const SHARED := [["オブジェクトのアンカー操作をロック", "現在のレイヤーをロック"]]

# 試験では別のファイル名に差し替える。
static var path := "user://cutscene_shortcuts.cfg"
static var _bindings := {}
static var _loaded := false


static func names() -> Array[String]:
	var result: Array[String] = []
	for row: Array in COMMANDS:
		result.append(row[0])
	return result


static func defaults() -> Dictionary:
	return _base().duplicate(true)


# 既定の表（読み取り専用。外へ渡すときは defaults() で写す）。
static var _defaults := {}


static func _base() -> Dictionary:
	if _defaults.is_empty():
		for row: Array in COMMANDS:
			_defaults[row[0]] = [row[1], row[2]]
		for code: int in MediaKeys.ACTIONS:
			_defaults[MediaKeys.ACTIONS[code][2]][0] = OS.get_keycode_string(code)
	return _defaults


# 今の割り当て。{操作名: [キー1, キー2]}。空文字は「割り当てなし」。
static func bindings() -> Dictionary:
	if not _loaded:
		load_settings()
	return _bindings.duplicate(true)


# ファイルから読み直す。読めない値は既定のまま残す。
static func load_settings() -> void:
	_bindings = defaults()
	_loaded = true
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return
	for command: String in _bindings:
		if not config.has_section_key("keys", command):
			continue
		var value: Variant = config.get_value("keys", command)
		if not value is Array or value.size() != SLOTS:
			continue
		var keys := []
		for key: Variant in value:
			keys.append(normalize(key) if key is String else "")
		_bindings[command] = keys
	# 移動量Aに独自設定がないとき、1コマ移動に残っている旧予備キーを外す。
	for direction in ["前", "次"]:
		var jump: String = "カスタムフレーム" + direction + "移動A"
		var single: String = direction + "のフレームに移動"
		if config.has_section_key("keys", jump):
			continue
		var page: String = _bindings[jump][0]
		if _bindings[single][1] == page:
			_bindings[single][1] = ""
	# 追加した既定キーより、既に明示された割り当てを優先する。
	var assigned := {}
	for command: String in _bindings:
		if config.has_section_key("keys", command):
			for key: String in _bindings[command]:
				if not key.is_empty():
					assigned[key] = true
	for command: String in _bindings:
		if not config.has_section_key("keys", command):
			for slot in SLOTS:
				if assigned.has(_bindings[command][slot]):
					_bindings[command][slot] = ""


# 既定と違う操作だけを保存する。保存できたら true。
static func save(map: Dictionary) -> bool:
	var config := ConfigFile.new()
	var base := defaults()
	for command: String in base:
		var keys: Array = map.get(command, base[command])
		if keys != base[command]:
			config.set_value("keys", command, keys)
	if config.save(path) != OK:
		return false
	_bindings = base
	for command: String in base:
		_bindings[command] = (map.get(command, base[command]) as Array).duplicate()
	_loaded = true
	return true


# 「Shift+Ctrl+Z」なども「Ctrl+Shift+Z」にそろえる。読めない文字は空にする。
static func normalize(key: String) -> String:
	if key.strip_edges().is_empty():
		return ""
	var code := OS.find_keycode_from_string(key)
	return "" if code & KEY_CODE_MASK == KEY_NONE else OS.get_keycode_string(code)


# 押されたキーを表の書き方にする。Shift・Ctrl などだけのときは空。
static func event_text(event: InputEventKey) -> String:
	var key := event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if key == KEY_NONE or key in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return ""
	var code := int(key)
	if event.shift_pressed:
		code |= KEY_MASK_SHIFT
	if event.alt_pressed:
		code |= KEY_MASK_ALT
	if event.is_command_or_control_pressed():
		code |= KEY_MASK_CTRL
	elif event.meta_pressed:
		code |= KEY_MASK_META
	return OS.get_keycode_string(code)


# この操作に割り当てたキーなら true。
static func matches(command: String, event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var text := event_text(event)
	return not text.is_empty() and _current().get(command, []).has(text)


# 今の割り当て（写さずに読む。書き換えないこと）。
static func _current() -> Dictionary:
	if not _loaded:
		load_settings()
	return _bindings


# 操作に今付いている最初のキー。無ければ空。メニューの右に出す。
static func key_for(command: String) -> String:
	for key: String in _current().get(command, []):
		if not key.is_empty():
			return key
	return ""


# このキーが付いている操作を、表の順に返す。
static func commands_for(text: String) -> Array[String]:
	var result: Array[String] = []
	if text.is_empty():
		return result
	var map := _current()
	for row: Array in COMMANDS:
		if map.get(row[0], []).has(text):
			result.append(row[0])
	return result


# 同じキーが2つ以上の操作に付いているものを {キー: [操作名…]} で返す。
static func conflicts(map: Dictionary) -> Dictionary:
	var owners := {}
	for command: String in names():
		for key: String in map.get(command, []):
			if key.is_empty():
				continue
			if not owners.has(key):
				owners[key] = []
			if not owners[key].has(command):
				owners[key].append(command)
	var result := {}
	for key: String in owners:
		if owners[key].size() > 1 and not _shared(owners[key]):
			result[key] = owners[key]
	return result


static func _shared(commands: Array) -> bool:
	for pair: Array in SHARED:
		if commands.size() == pair.size() and pair.all(func(command: String) -> bool: return commands.has(command)):
			return true
	return false


# 押されたキーを、既存の処理が待っている既定のキーへ読み替える。
# 表にないキーはそのまま返す。既定のキーでも、今どの操作にも付いていなければ null（何もしない）。
static func translate(event: InputEventKey) -> InputEventKey:
	var text := event_text(event)
	if text.is_empty():
		return event
	var map := _current()
	var base := _base()
	for row: Array in COMMANDS:
		var command: String = row[0]
		var slot: int = map.get(command, []).find(text)
		if slot < 0:
			continue
		var target: String = base[command][slot]
		if target.is_empty():
			target = base[command][0] if not base[command][0].is_empty() else base[command][1]
		# 既定のキーが無い操作は読み替え先が無い。押されたキーのまま渡す（メニューの処理は run_shortcut が呼ぶ）。
		if target.is_empty():
			return event
		return event if target == text else _key_event(event, target)
	for row: Array in COMMANDS:
		if base[row[0]].has(text):
			return null
	return event


# 既定のキーの押下として作り直す。押した・離した、繰り返しの区別は元のまま。
static func _key_event(source: InputEventKey, text: String) -> InputEventKey:
	var code := OS.find_keycode_from_string(text)
	var event := InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.physical_keycode = event.keycode
	event.key_label = event.keycode
	event.pressed = source.pressed
	event.echo = source.echo
	event.window_id = source.window_id
	event.device = source.device
	event.shift_pressed = code & KEY_MASK_SHIFT != 0
	event.alt_pressed = code & KEY_MASK_ALT != 0
	event.ctrl_pressed = code & KEY_MASK_CTRL != 0
	event.meta_pressed = code & KEY_MASK_META != 0
	return event


# 設定メニューから開く。画面は編集画面ごとに1つだけ作る。
static func open_dialog(board: Control) -> void:
	var dialog := board.get_node_or_null(^"StoryShortcutDialog") as ConfirmationDialog
	if dialog == null:
		dialog = load("res://scripts/strategy/cutscene_shortcut_dialog.gd").new()
		dialog.name = &"StoryShortcutDialog"
		board.add_child(dialog)
	dialog.edit(bindings())
