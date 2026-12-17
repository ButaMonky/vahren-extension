# 実機の子終了を推測せず、独立プローブと連続した選択の境界を検査する。
extends SceneTree

const PATH_A := "C:/review/material-a.webm"
const PATH_B := "C:/review/material-b.webm"
const EXE := "C:/tools/ffprobe.exe"
const VALID := '{"format":{"size":"96","start_time":"0.000000"},"streams":[{"index":0,"codec_name":"vp9","codec_type":"video","width":4,"height":4,"time_base":"1/1000","start_pts":0,"start_time":"0.000000","disposition":{"attached_pic":0},"tags":{"alpha_mode":"1"}}],"frames":[{"pts":0,"best_effort_timestamp":0}]}'
var _pass := 0
var _fail := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("PROBE_FAIL ", label)

func _settle(probe: RefCounted) -> Dictionary:
	var end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < end:
		var result: Dictionary = probe.poll()
		if not result.is_empty() or probe.status().worker_reclaimed:
			return result
		await process_frame
	_check(false, "ワーカーの回収期限")
	return {}

func _wait_started(probe: RefCounted) -> bool:
	var deadline := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < deadline:
		if probe.child_started():
			return true
		await process_frame
	return false

func _run() -> void:
	var file := "res://scripts/strategy/cutscene_preview_alpha_probe.gd"
	if not ResourceLoader.exists(file):
		for label: String in ["起動", "メタデータ", "異常終了", "出力量", "時間", "世代交代", "取消", "退出未確認"]:
			_check(false, "旧版には独立した有界取得がない：" + label)
		_done()
		return
	var model := GDScript.new()
	model.source_code = 'extends "res://scripts/strategy/cutscene_preview_alpha_probe.gd"\n' + MOCK
	if model.reload() != OK:
		_check(false, "試験用の子プロセスアダプターの構文")
		_done()
		return

	var probe: RefCounted = model.new()
	probe.output = VALID
	_check(probe.request(1, "https://host.invalid/a.webm", EXE) == ERR_INVALID_PARAMETER, "リモートを起動しない")
	_check(probe.request(2, "C:/review/../a.webm", EXE) == ERR_INVALID_PARAMETER, "相対経路成分を拒否")
	_check(probe.request(3, PATH_A, "C:/tools/tool.exe") == ERR_INVALID_PARAMETER, "別のプログラムを起動しない")
	_check(probe.request(4, PATH_A, EXE) == OK, "明示した候補を一件処理")
	var first: Dictionary = await _settle(probe)
	_check(first.get("state") == &"candidate" and first.get("epoch") == 4 and first.get("path") == PATH_A
		and first.get("before") == first.get("after"), "同じ世代・経路でのみ候補")
	_check(first.get("same_version_proven", true) == false and first.get("alpha_proven", true) == false,
		"静的な版や透過画素を保証しない")
	var args: PackedStringArray = probe.args
	_check(args.has("%+#8") and args.has("-read_intervals") and not args.has("-select_streams")
		and args[args.find("-protocol_whitelist") + 1] == "file" and args[args.size() - 1] == PATH_A, "8パケット窓・全ストリーム・file限定")
	_check(probe.poll().is_empty() and probe.launches == 1 and probe.cleaned == 1
		and probe.status().can_replace, "取得は一度・終了後回収")
	_check(probe.request(4, PATH_A, EXE) == ERR_ALREADY_IN_USE, "同じ要求を二重起動しない")

	for pair: Array in [["exit", &"exit"], ["stderr", &"stderr"], ["long_stdout", &"output_limit"],
			["mixed", &"output_limit"], ["malformed", &"metadata"], ["changed", &"changed"],
			["no_stamp", &"input"], ["spawn", &"launch"], ["missing_pipe", &"launch"]]:
		var item: RefCounted = model.new()
		item.mode = pair[0]
		item.output = VALID
		_check(item.request(1, PATH_A, EXE) == OK, "始動 " + pair[0])
		var got: Dictionary = await _settle(item)
		_check(got.get("state") == &"rejected" and got.get("reason") == pair[1] and not got.has("json"),
			"異常の候補を渡さない " + pair[0])
		_check(item.read_bytes <= 65536 and item.status().can_replace, "予算内で終了確認 " + pair[0])
		if pair[0] == "spawn" or pair[0] == "no_stamp":
			_check(item.cleaned == 0, "存在しない子を解放しない")
		if pair[0] == "no_stamp":
			_check(item.launches == 0, "事前観測不能なら起動しない")
		if pair[0] == "mixed":
			_check(item.out_seen > 0 and item.err_seen > 0, "両パイプ合算の制限")

	var active: RefCounted = model.new()
	active.output = VALID
	active.mode = "blocked"
	_check(active.request(10, PATH_A, EXE) == OK, "旧素材を開始")
	_check(await _wait_started(active), "実行中の子から世代を切り替える対照")
	var rival: RefCounted = model.new()
	rival.output = VALID
	_check(rival.request(1, PATH_B, EXE) == ERR_BUSY and rival.launches == 0, "他所有者も二重起動しない")
	_check(active.request(11, PATH_B, EXE) == ERR_BUSY, "新しい選択で旧素材を失効")
	var stale: Dictionary = await _settle(active)
	_check(stale.is_empty() and active.status().can_replace, "旧世代の結果を返さず子を回収")
	active.mode = "normal"
	_check(active.request(11, PATH_B, EXE) == OK, "退出確認後だけ新しい選択を再試行")
	var new: Dictionary = await _settle(active)
	_check(new.get("path") == PATH_B and new.get("epoch") == 11 and active.launches <= 2, "新しい資料と正確に対応")
	_check(active.request(11, PATH_A, EXE) == ERR_INVALID_PARAMETER, "同じ世代を違うパスに流用しない")

	var unsupported: RefCounted = model.new()
	unsupported.output = VALID
	unsupported.mode = "blocked"
	_check(unsupported.request(1, PATH_A, EXE) == OK, "対象外切替の旧子を起動")
	_check(await _wait_started(unsupported), "対象外切替も起動後に行う")
	_check(unsupported.request(2, "C:/review/unsupported.png", EXE) == ERR_INVALID_PARAMETER,
		"対象外の新素材は起動しない")
	unsupported.allow_finish()
	var not_returned: Dictionary = await _settle(unsupported)
	_check(not_returned.is_empty() and unsupported.launches == 1 and unsupported.status().can_replace,
		"対象外の新世代でも旧候補は戻さず、旧子を確認して回収")

	var deselected: RefCounted = model.new()
	deselected.output = VALID
	deselected.mode = "blocked"
	_check(deselected.request(1, PATH_A, EXE) == OK, "選択なしの対照を開始")
	_check(await _wait_started(deselected), "選択解除は起動後に行う")
	_check(deselected.has_method("invalidate") and deselected.call("invalidate", 2) == true,
		"新しい空選択を明示できる")
	deselected.allow_finish()
	_check((await _settle(deselected)).is_empty() and deselected.launches == 1 and deselected.status().can_replace,
		"空選択でも別の子は起動せず旧候補を返さない")

	var cancelled: RefCounted = model.new()
	cancelled.output = VALID
	cancelled.mode = "blocked"
	_check(cancelled.request(1, PATH_A, EXE) == OK, "取消対照を開始")
	_check(await _wait_started(cancelled), "実行中の子を取消す対照")
	cancelled.close()
	_check((await _settle(cancelled)).is_empty() and cancelled.status().can_replace, "終了時に結果を出さず回収")
	_check(cancelled.request(2, PATH_B, EXE) == ERR_UNAVAILABLE, "閉じた所有者は再開しない")

	var deadline: RefCounted = model.new()
	deadline.output = VALID
	deadline.mode = "known_timeout"
	_check(deadline.request(1, PATH_A, EXE) == OK, "時間制限対照を開始")
	var later: Dictionary = await _settle(deadline)
	_check(later.get("reason") == &"deadline" and not later.has("json") and deadline.status().can_replace,
		"期限後は確認できた子でも結果を捨てる")

	var unconfirmed: RefCounted = model.new()
	unconfirmed.mode = "unconfirmed"
	_check(unconfirmed.request(1, PATH_A, EXE) == OK, "退出未確認対照を開始")
	var withheld: Dictionary = await _settle(unconfirmed)
	_check(withheld.get("reason") == &"stop_unconfirmed" and unconfirmed.status().worker_reclaimed
		and not unconfirmed.status().can_replace and unconfirmed.cleaned == 1, "回収済みと子退出を混同しない")
	_check(unconfirmed.request(2, PATH_B, EXE) == ERR_UNAVAILABLE, "旧所有者自身の次起動を禁止")
	var newcomer: RefCounted = model.new()
	_check(newcomer.request(1, PATH_B, EXE) == ERR_UNAVAILABLE and newcomer.launches == 0,
		"新規所有者からも保守停止を迂回しない")
	_done()

func _done() -> void:
	print("PROBE2348 ", JSON.stringify({"pass":_pass,"fail":_fail,"windows_child":false}))
	quit(int(_fail > 0))

const MOCK := """
var mode := "normal"
var output := ""
var launches := 0
var cleaned := 0
var args := PackedStringArray()
var read_bytes := 0
var out_seen := 0
var err_seen := 0
var snapshots := 0
var time := 0
var calls := 0
var started_lock := Mutex.new()
var running := false
var allowed_to_finish := false

func allow_finish() -> void:
	started_lock.lock()
	allowed_to_finish = true
	started_lock.unlock()

func finish_allowed() -> bool:
	started_lock.lock()
	var value := allowed_to_finish
	started_lock.unlock()
	return value

func child_started() -> bool:
	started_lock.lock()
	var value := running
	started_lock.unlock()
	return value

func _platform_ok() -> bool:
	return true

func _canonical(path: String) -> String:
	return path

func _snapshot(path: String) -> Dictionary:
	snapshots += 1
	if mode == "no_stamp":
		return {}
	return {"path":path,"bytes":96,"modified":42 + int(mode == "changed" and snapshots > 1)}

func _launch(args_to_use: PackedStringArray, _exe: String) -> Dictionary:
	launches += 1
	args = args_to_use
	calls = 0
	out_seen = 0
	err_seen = 0
	if mode == "spawn":
		return {}
	started_lock.lock()
	running = true
	started_lock.unlock()
	return {"pid":99,"stdio":true,"stderr":true}

func _valid_pipes(child: Dictionary) -> bool:
	return child.size() == 3 and mode != "missing_pipe"

func _read(_child: Dictionary, err: bool, budget: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	if mode in ["long_stdout","mixed"] and (not err or mode == "mixed"):
		bytes.resize(budget)
	elif mode == "stderr" and err and err_seen == 0:
		bytes = "decoder refused".to_utf8_buffer()
	elif mode == "malformed" and not err and out_seen == 0:
		bytes = "{}".to_utf8_buffer()
	elif mode not in ["unconfirmed","known_timeout"] and not err and out_seen == 0:
		bytes = output.to_utf8_buffer()
	if err:
		err_seen += bytes.size()
	else:
		out_seen += bytes.size()
	read_bytes += bytes.size()
	return bytes

func _exit_code(_pid: int) -> int:
	calls += 1
	if mode == "known_timeout":
		return 0 if time >= 2800 else -1
	if mode == "unconfirmed" or (mode == "blocked" and not _is_cancelled() and not finish_allowed()):
		return -1
	return 5 if mode == "exit" else 0

func _release(_child: Dictionary, _known: bool) -> void:
	cleaned += 1

func _now() -> int:
	time += 700 if mode in ["known_timeout","unconfirmed"] else 1
	return time

func _pause() -> void:
	OS.delay_msec(2)
"""
