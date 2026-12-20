# 地図の編集とデータパネルの変更を、操作名と一対の関数で記録する。
# 変更を済ませてから push し、必要なときだけ元に戻す・やり直す関数を呼ぶ。
extends RefCounted

signal changed

var byte_limit:=512*1048576
var max_steps := 200
var _past: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _busy := false
var _temporary := {}
var _held_bytes := 0
var _reserved_bytes := 0


# 済んだ変更を記録し、分岐前のやり直しと上限を超えた古い記録を捨てる。
func push(label: String, undo_func: Callable, redo_func: Callable) -> void:
	if _busy:
		return
	var bytes:=128+estimate(undo_func.get_bound_arguments())+estimate(redo_func.get_bound_arguments())
	_past.append({"label": label, "undo": undo_func, "redo": redo_func, "bytes":bytes})
	_future.clear()
	while not _past.is_empty() and (_past.size() > maxi(0,max_steps) or memory_bytes()>byte_limit):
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
	if not _temporary.is_empty():
		# A full clear must also release held entries, but recording remains active.
		_temporary = {"past": _past.duplicate(), "future": _future.duplicate()}
		_held_bytes = 0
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
func reserve_temporary_bytes(bytes: int) -> bool:
	if _busy or not _temporary.is_empty() or _reserved_bytes > 0 or bytes < 0 or memory_bytes() + bytes > byte_limit:
		return false
	_reserved_bytes = bytes
	return true


func release_temporary_bytes() -> void:
	_reserved_bytes = 0


func begin_temporary() -> bool:
	if _busy or not _temporary.is_empty():
		return false
	# Retain the existing arrays by reference, not a duplicate of their bound edits.
	_held_bytes = memory_bytes() - _reserved_bytes
	_temporary = {"past": _past, "future": _future}
	_past = []
	_future = []
	changed.emit()
	return true


func end_temporary() -> void:
	if _temporary.is_empty():
		return
	_past = _temporary.past
	_future = _temporary.future
	_temporary = {}
	_held_bytes = 0
	changed.emit()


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

func estimate(value: Variant,depth:=0) -> int:
	if depth>8:return 32
	match typeof(value):
		TYPE_PACKED_BYTE_ARRAY:return value.size()
		TYPE_PACKED_FLOAT32_ARRAY,TYPE_PACKED_INT32_ARRAY:return value.size()*4
		TYPE_PACKED_FLOAT64_ARRAY,TYPE_PACKED_VECTOR2_ARRAY,TYPE_PACKED_INT64_ARRAY:return value.size()*8
		TYPE_ARRAY:
			if value.is_typed() and value.get_typed_builtin() in [TYPE_STRING,TYPE_VECTOR2I,TYPE_VECTOR2,TYPE_INT,TYPE_FLOAT]:return 24*value.size()
			if value.size()>64:return 24*value.size()+int(value.size()/8.0)*estimate(value.slice(0,8),depth+1)
			var sum:=0
			for entry in value:sum+=estimate(entry,depth+1)
			return sum
		TYPE_DICTIONARY:
			var sum:=48
			for key in value:sum+=24+estimate(value[key],depth+1)
			return sum
		TYPE_STRING:return value.length()*4
		TYPE_OBJECT:
			if value is EditorSelectionMask:return 80+value.values.size()*4
	return 16

func memory_bytes() -> int:
	var sum := _held_bytes + _reserved_bytes
	for r in _past:sum+=int(r.get("bytes",0))
	for r in _future:sum+=int(r.get("bytes",0))
	return sum
