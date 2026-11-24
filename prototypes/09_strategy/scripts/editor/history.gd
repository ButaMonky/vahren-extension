# 地図の編集とデータパネルの変更を、操作名と一対の関数で記録する。
# 変更を済ませてから push し、必要なときだけ元に戻す・やり直す関数を呼ぶ。
extends RefCounted

signal changed

var max_steps := 200
var _past: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _busy := false


# 済んだ変更を記録し、分岐前のやり直しと上限を超えた古い記録を捨てる。
func push(label: String, undo_func: Callable, redo_func: Callable) -> void:
	if _busy:
		return
	_past.append({"label": label, "undo": undo_func, "redo": redo_func})
	_future.clear()
	while _past.size() > maxi(0, max_steps):
		_past.pop_front()
	changed.emit()


# 直前の操作を元に戻す。
func undo() -> bool:
	return _move(_past, _future, "undo")


# 取り消した操作をもう一度適用する。
func redo() -> bool:
	return _move(_future, _past, "redo")


# 適用中の再入を防ぎ、完了した操作を反対側の記録に移す。
func _move(source: Array[Dictionary], destination: Array[Dictionary], action: String) -> bool:
	if _busy or source.is_empty():
		return false
	var record: Dictionary = source.pop_back()
	_busy = true
	record[action].call()
	_busy = false
	destination.append(record)
	changed.emit()
	return true


# 地図を開き直すときなどに全履歴を消し、表示にも知らせる。
func clear() -> void:
	_past.clear()
	_future.clear()
	changed.emit()


# 一時編集で追加した記録を捨てる。変更そのものの復元は呼び出し側が行う。
func truncate(count: int) -> void:
	var keep := clampi(count, 0, _past.size())
	if keep == _past.size() and _future.is_empty():
		return
	_past.resize(keep)
	_future.clear()
	changed.emit()


# 元に戻せる操作の数を返す。
func undo_count() -> int:
	return _past.size()


# やり直せる操作の数を返す。
func redo_count() -> int:
	return _future.size()


# 次に元に戻す操作の名前を返す。
func undo_label() -> String:
	return "" if _past.is_empty() else _past.back()["label"]


# 次にやり直す操作の名前を返す。
func redo_label() -> String:
	return "" if _future.is_empty() else _future.back()["label"]
