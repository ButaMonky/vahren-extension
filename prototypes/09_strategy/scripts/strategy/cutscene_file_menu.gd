# 上のメニュー「ファイル」の作品に関わる項目と「アプリケーションを再起動」（#1563、作者決定「ゲーム用に読み替えて全部押せる」）。
# AviUtl2 の「プロジェクト」は、Ex では制作画面で開いている作品のこと。保存や終了は、カットエディターを開いている
# 制作画面（strategy_map_editor.gd の cutscene_file_command）に頼む。制作画面の外（単体の試験など）では押せない。
# 書き出し（AVI・PNG など）は cutscene_export_menu.gd。
extends RefCounted

const AppMenu := preload("cutscene_app_menu.gd")
const HOST_METHOD := &"cutscene_file_command"
# メニューの項目名と、制作画面に渡す名前。
const COMMANDS := {
	"プロジェクトを新規作成": "new",
	"プロジェクトを開く": "open",
	"プロジェクトを閉じる": "close",
	"プロジェクトを保存": "save",
	"プロジェクトを別名で保存": "save_as",
	"プロジェクトを保存して終了": "save_quit",
	"終了": "quit",
	"アプリケーションを再起動": "restart",
}
# Ex に同じ仕組みが無いので、説明の窓を出す項目。
const NOTES := {
	"最近使ったプロジェクト": "Ex は最近使った作品の一覧を持っていません。\n「プロジェクトを開く」から作品のファイルを選んでください。",
	"バックアップしたプロジェクト": "Ex は自動のバックアップを作りません。\n作品のフォルダを丸ごと写しておくのが確実です。",
}


static func labels() -> Array[String]:
	var result: Array[String] = []
	for label: String in COMMANDS:
		result.append(label)
	for label: String in NOTES:
		result.append(label)
	return result


# カットエディターを開いている制作画面（親をたどって最初に見つかったもの）。無ければ null。
static func host(board: Control) -> Node:
	var node: Node = board.get_parent()
	while node != null:
		if node.has_method(HOST_METHOD):
			return node
		node = node.get_parent()
	return null


static func available(board: Control, label: String) -> bool:
	return NOTES.has(label) or (COMMANDS.has(label) and host(board) != null)


static func apply(board: Control, label: String) -> void:
	if NOTES.has(label):
		AppMenu.show_info(board, label, String(NOTES[label]))
		return
	var owner := host(board)
	if owner == null or not COMMANDS.has(label):
		return
	# 入力中の操作（ドラッグなど）を確定してから作品を保存・切り替える。
	board._finish_current_gesture()
	board.pause()
	owner.call(HOST_METHOD, String(COMMANDS[label]))
