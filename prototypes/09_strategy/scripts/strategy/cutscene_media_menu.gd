# 上のメニュー「編集＞メディア操作」の11項目。
# 移動・拡大縮小・回転の8項目はテンキーの操作（cutscene_media_keys.gd）と同じ本体を使う。
# 画面にフィットと正面に向けるは、下見の操作枠（cutscene_object_guide.gd）の選択中の物に効かせる。
extends RefCounted

const MediaKeys := preload("cutscene_media_keys.gd")
const FIT := "メディアを画面にフィット"
const FRONT := "メディアを正面に向ける"
const TEXT := "テキストを編集"
const COMMANDS: Array[String] = [
	"メディアを上に移動", "メディアを下に移動", "メディアを左に移動", "メディアを右に移動",
	"メディアを拡大", "メディアを縮小", "メディアを左回転", "メディアを右回転", FIT, FRONT, TEXT,
]


static func available(board: Control, label: String) -> bool:
	if board._playing:
		return false
	if label == FIT or label == FRONT:
		_refresh_targets(board)
	match label:
		FIT:
			return board._object_guide.can_edit_selected("scale")
		FRONT:
			return board._object_guide.can_edit_selected("rotation")
		TEXT:
			var track: Dictionary = board._current()
			var body := board.find_child("TextBody", true, false) as TextEdit
			return track.get("kind", "") == "text" and not track.get("locked", false) \
					and body != null and body.is_visible_in_tree()
	var action := MediaKeys.action_for(label)
	return not action.is_empty() and MediaKeys.available(board, action)


# 直接操作を切っていると操作枠は隠れたまま古い選択を持つので、今の選択で枠を作り直す。
static func _refresh_targets(board: Control) -> void:
	if not board._object_guide.visible and not board.shot.is_empty():
		board._present_object_guide(board._current())


static func apply(board: Control, label: String) -> void:
	if not available(board, label):
		return
	match label:
		FIT:
			board._object_guide.fit_selected()
		FRONT:
			board._object_guide.face_front_selected()
		TEXT:
			# 設定欄の本文へ入力を移す。テキスト編集の窓が自動で開く設定なら、そちらも開く。
			var body := board.find_child("TextBody", true, false) as TextEdit
			if body != null and body.is_visible_in_tree():
				body.grab_focus()
				body.select_all()
		_:
			MediaKeys.run(board, MediaKeys.action_for(label))
