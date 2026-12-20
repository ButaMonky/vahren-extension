# 編集プレビューの未読PCM16 WAVだけを用意する。作品、時計、Nodeへ触れるのは呼出元だけ。
extends RefCounted

const Prepared := preload("cutscene_wav_drop_prepared.gd")
static var _lane: Lane


static func lane() -> Lane:
	if _lane == null:
		_lane = Lane.new()
	return _lane


# 受入判定は小さなヘッダーのみ。従来の直接ドロップと同じPCM境界を使う。
static func admission(key: String) -> Dictionary:
	if not key.is_absolute_path() or key.begins_with("res://") or key.begins_with("user://"):
		return {}
	var source := Prepared.resolved(key)
	var normalized := source.to_lower()
	for scheme in ["res://", "user://"]:
		var directory := Prepared.resolved(scheme).to_lower().trim_suffix("/")
		if normalized == directory or normalized.begins_with(directory + "/"):
			return {}
	if source.get_extension().to_lower() != "wav" or ResourceLoader.exists(key, "AudioStream"):
		return {}
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		return {}
	var size := file.get_length()
	var stamp := FileAccess.get_modified_time(source)
	if size <= Prepared.WAV_HEADER or size - Prepared.WAV_HEADER > Prepared.PCM_LIMIT or stamp == 0:
		return {}
	var info := Prepared.new()._single_pcm_info(file.get_buffer(Prepared.WAV_HEADER), size)
	if info.is_empty():
		return {}
	return {"source": source, "size": size, "mtime": stamp, "seconds": float(info.frames) / float(info.rate)}


class Job extends RefCounted:
	var _lock := Mutex.new()
	var _cancelled := false

	func cancel() -> void:
		_lock.lock()
		_cancelled = true
		_lock.unlock()

	func stopped() -> bool:
		_lock.lock()
		var state := _cancelled
		_lock.unlock()
		return state

	func read(source: String) -> Dictionary:
		return Prepared.new().prepare_single_read(source, {"first": 0.0, "end": 0.01, "columns": 1}, stopped)


# 別窓や場面を閉じた後も同じ枠で退役を回収する。作業は最大1、未開始は最新1。
class Lane extends RefCounted:
	var _tree: SceneTree
	var _worker: Thread
	var _job: Job
	var _input := {}
	var _request := {}
	var _token := 0
	var _running_token := 0
	var _watches: Array[WeakRef] = []
	var _leave := Callable()
	var _refresh_after_join := Callable()

	func begin(owner: Node, canvas: Node, context: Dictionary, meta: Dictionary) -> void:
		_watch()
		if _job != null:
			_job.cancel()
		_token += 1
		_request = {"token": _token, "owner": weakref(owner), "context": context, "meta": meta}
		_leave = cancel.bind(owner.get_instance_id())
		for node in [owner, canvas]:
			_watches.append(weakref(node))
			node.tree_exiting.connect(_leave, CONNECT_ONE_SHOT)
		if _tree == null:
			_tree = owner.get_tree()
			_tree.process_frame.connect(_poll)
			_tree.root.tree_exiting.connect(_finish, CONNECT_ONE_SHOT)
		if _worker == null:
			_launch()

	func consume_press(owner: Node) -> bool:
		if not _is_owner(owner.get_instance_id()):
			return false
		var valid := _current(_request)
		cancel(owner.get_instance_id())
		return valid

	func cancel(owner: int) -> void:
		if _is_owner(owner):
			_cancel_request()

	func _is_owner(id: int) -> bool:
		if _request.is_empty():
			return false
		var node: Node = _request.owner.get_ref()
		return node != null and node.get_instance_id() == id

	func length_hint(owner: Node, key: String, refresh: Callable) -> Variant:
		var source := Prepared.resolved(key)
		var waiting: Dictionary = _request.get("meta", {})
		var latest: bool = not waiting.is_empty() and waiting.source == source
		var running: bool = not _input.is_empty() and _input.source == source
		if not latest and not running:
			return null
		var prepared := Prepared.new()
		# 他の素材の退役中でも、最新待ちにはすでに確認したヘッダーがある。
		if latest and _is_owner(owner.get_instance_id()) and _current(_request) and prepared.matches_source(source, waiting):
			return float(waiting.seconds)
		if running and prepared.matches_source(source, _input):
			return float(_input.seconds)
		# 古い版や確証のない待ちからは返さず、回収後に通常の確認を一度だけ行う。
		_refresh_after_join = refresh
		return -1.0

	func _watch() -> void:
		if _leave.is_valid():
			for node_ref in _watches:
				var node: Node = node_ref.get_ref()
				if node != null and node.tree_exiting.is_connected(_leave):
					node.tree_exiting.disconnect(_leave)
		_watches.clear()
		_leave = Callable()

	func _cancel_request() -> void:
		if _job != null and int(_request.get("token", -1)) == _running_token:
			_job.cancel()
		_request = {}
		_watch()

	func _current(request: Dictionary) -> bool:
		if request.is_empty():
			return false
		var node: Node = request.owner.get_ref()
		return node != null and node.is_inside_tree() and bool(node.call("_wav_cold_preview_current", request.context))

	func _launch() -> void:
		if not _current(_request):
			_cancel_request()
			return
		_input = _request.meta
		_running_token = _request.token
		_job = Job.new()
		_worker = Thread.new()
		if _worker.start(_job.read.bind(String(_input.source))) != OK:
			_worker = null
			_job = null
			_input = {}
			_complete({})

	func _complete(result: Dictionary) -> void:
		var request := _request
		_request = {}
		_watch()
		if _current(request):
			var node: Node = request.owner.get_ref()
			node.call("_wav_cold_preview_resume", request.context, request.meta, result)

	func _poll() -> void:
		if not _request.is_empty() and not _current(_request):
			_cancel_request()
		if _worker != null and not _worker.is_alive():
			var result: Dictionary = _worker.wait_to_finish()
			_worker = null
			_job = null
			_input = {}
			if int(_request.get("token", -1)) == _running_token:
				_complete(result)
			elif not _request.is_empty():
				_launch()
			var refresh := _refresh_after_join
			_refresh_after_join = Callable()
			if refresh.is_valid():
				refresh.call_deferred()
		if _worker == null and _request.is_empty():
			_detach()

	func _detach() -> void:
		if _tree != null:
			if _tree.process_frame.is_connected(_poll):
				_tree.process_frame.disconnect(_poll)
			if _tree.root.tree_exiting.is_connected(_finish):
				_tree.root.tree_exiting.disconnect(_finish)
		_tree = null

	func _finish() -> void:
		_cancel_request()
		if _worker != null:
			_worker.wait_to_finish()
			_worker = null
		_job = null
		_input = {}
		_refresh_after_join = Callable()
		_detach()
