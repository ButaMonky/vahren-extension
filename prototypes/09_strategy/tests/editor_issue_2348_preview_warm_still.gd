extends SceneTree
const Source = preload("res://scripts/strategy/cutscene_preview_video_source.gd")
const DIMS := Vector2i(32,16)
const BYTES := 1280

class ProofOwner extends RefCounted:
	var proof := RefCounted.new()
	var record: Dictionary
	var valid := true
	var delay := 0
	var take_count := 0
	func retained_still_current(token: RefCounted, path: String, epoch: int, band: int) -> bool:
		return valid and token == proof and path == "/sealed/a.webm" and epoch == 20 and band == 17
	func take_retained_still(_p: RefCounted) -> Dictionary:
		if delay:
			OS.delay_msec(delay)
		take_count += 1
		var out := record
		record = {}
		return out

class TestQueue extends "res://scripts/strategy/cutscene_video_preview_queue.gd":
	var owner := ProofOwner.new()
	func _new_retained_still_owner() -> RefCounted:
		return owner
	func raw_ready_count() -> int:
		_lock.lock()
		var count := _ready.size()
		_lock.unlock()
		return count

var pass_count := 0
var fail_count := 0
func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, title: String) -> void:
	if ok:
		pass_count += 1
	else:
		fail_count += 1
	print("OK " if ok else "FAIL ",title)

func _receipt() -> Dictionary:
	var json := JSON.stringify({"format":{"size":"499","start_time":"0.000000"},"streams":[{"index":0,"codec_name":"vp9","disposition":{"attached_pic":0},"tags":{"alpha_mode":"1"},"width":32,"height":16,"time_base":"1/1000","start_pts":0,"start_time":"0.000000"}],"frames":[{"pts":0},{"pts":33}]})
	var fp := {"bytes":499,"modified":100}
	return {"epoch":20,"ok":true,"json":json,"before":fp,"after":fp}

func _new_pair() -> Array:
	var q := TestQueue.new()
	var bytes := PackedByteArray()
	bytes.resize(BYTES)
	bytes.fill(9)
	q.owner.record = {"old_exit_confirmed":true, "state":&"still_bracket","initial_media_us":100000,
		"floor":{"format":&"yuva420p","size":DIMS,"pixels":bytes,"pts":300000,"time_base_num":1,"time_base_den":3000000},
		"following":{"pts":3004001,"time_base_num":1,"time_base_den":3000000}}
	var s := Source.new()
	s._queue = q
	assert(s.begin_source(20) and s.adopt(20,"/sealed/a.webm","/sealed/ffmpeg.exe",_receipt()))
	return [q,s]

func _ready(q: RefCounted, id: int, phase: StringName) -> bool:
	var deadline := Time.get_ticks_msec()+1000
	while Time.get_ticks_msec()<deadline:
		var data: Dictionary=q.status()
		if data.get("request_id")==id and data.get("state")==phase:
			return true
		OS.delay_usec(350)
	return false

func _req(p: Array, i: int, t: int, alternate := false, band := 17, epoch := 20) -> int:
	return p[1].call("request_retained_still",epoch,i,t,band,RefCounted.new() if alternate else p[0].owner.proof)

func _close(p: Array) -> void:
	p[1].close()
	var d := Time.get_ticks_msec()+1500
	while Time.get_ticks_msec()<d:
		if p[1].reclaim().get("can_replace",false):
			_check(true,"非同期退役完了")
			return
		OS.delay_usec(400)
	_check(false,"非同期退役完了")

func _negative(label: String, tweak: Callable, t:=120000, alternate:=false) -> void:
	var p := _new_pair()
	tweak.call(p[0].owner)
	var uid := _req(p,1,t,alternate)
	_check((uid==0 or _ready(p[0],uid,&"retained_unavailable")) and p[1].poll(t,func(_f: Dictionary)->bool:return true).get("state")!=&"frame",label)
	_close(p)

func _run() -> void:
	var q := TestQueue.new()
	var s := Source.new()
	_check(s.begin_source(20) and s.adopt(20,"/sealed/a.webm","/sealed/ffmpeg.exe",_receipt()),"既定Sourceは従来どおりadopt")
	_check(not s._active,"初期workerなし")
	_check(s.has_method("request_retained_still"),"明示Source入口")
	_check(q.has_method("request_retained_still") and q.has_method("retained_still_is_current"),"所有を限定するQueue入口")
	if not s.has_method("request_retained_still") or not q.has_method("request_retained_still"):
		_check(false,"同版の前後コマ保持と独立貸出は旧版に無い")
		_finish()
		return
	_check(s.request_retained_still(20,1,120000,17,RefCounted.new())==0 and not s._active,"既定の供給者なしで子もworkerも開始しない")
	s.close()
	var p := _new_pair()
	var id := _req(p,1,120000)
	_check(id>0 and _ready(p[0],id,&"still_ready"),"真正な同版の前進")
	var v: Dictionary = p[0].status()
	_check(v.pixel_bytes==2*BYTES and v.peak_pixel_bytes==2*BYTES and v.retained_pixels==BYTES,"計上二枠")
	_check(v.retained_copy_thread!=0 and v.retained_copy_thread!=OS.get_thread_caller_id(),"workerで複製")
	var event: Dictionary = p[1].poll(120000,func(row: Dictionary)->bool:
		_check(row.pixels[0]==9 and p[0].acquire().is_empty(),"単一貸出、前画素元値")
		row.pixels[0]=99
		row.pixels[BYTES-1]=77
		return true)
	_check(event.get("intent")==1 and event.get("source_us")==100000 and not event.has("pixels"),"貸出後の採用票だけ返す")
	_check(p[0].status().pixel_bytes==BYTES and p[0].status().ready_frames==0,"返却後一枠")
	_check(_req(p,1,120001)==0 and p[0].status().request_id==id,"同intent再通知なし")
	var again := _req(p,2,120001)
	_check(again>id and _ready(p[0],again,&"still_ready"),"別intentの前進")
	event = p[1].poll(120001,func(row: Dictionary)->bool:
		_check(row.pixels[0]==9 and row.pixels[BYTES-1]==9,"借り手の変更から次の貸出を隔離")
		return true)
	_check(event.get("intent")==2 and p[0].owner.take_count==1,"同じ保管元のまま、再読取0")
	var edge := _req(p,3,850000)
	_check(edge>again and _ready(p[0],edge,&"still_ready") and p[1].poll(850000,func(_f: Dictionary)->bool:return true).get("state")==&"frame","冷基点750msちょうど")
	var outside := _req(p,4,850001)
	_check(outside>edge and _ready(p[0],outside,&"retained_unavailable"),"連続温間でも基点はズレない")
	_close(p)

	_negative("初回から逆",func(_o: ProofOwner)->void:pass,99999)
	_negative("同時刻は前進でない",func(_o: ProofOwner)->void:pass,100000)
	_negative("Sちょうどは拒否",func(o: ProofOwner)->void:o.record.following.pts=360000,120000)
	_negative("同一元PTSを拒否",func(o: ProofOwner)->void:o.record.following.pts=300000)
	_negative("非単調を拒否",func(o: ProofOwner)->void:o.record.following.pts=299999)
	_negative("正常EOFは対象外",func(o: ProofOwner)->void:o.record.state=&"eof")
	_negative("切断も見逃さない",func(o: ProofOwner)->void:o.record.state=&"truncated")
	_negative("既着の前後でも壊れた証跡は不可",func(o: ProofOwner)->void:o.record.failure=&"truncated")
	_negative("既着のSと終端の矛盾は不可",func(o: ProofOwner)->void:o.record.source_eof=true)
	_negative("旧子退出未確認を拒否",func(o: ProofOwner)->void:o.record.old_exit_confirmed=false)
	var wrong_band := _new_pair()
	_check(_req(wrong_band,1,120000,false,18,21)==0 and not wrong_band[1]._active,
		"別の素材世代はworker開始前に拒否")
	var bid := _req(wrong_band,1,120000,false,18)
	_check(bid>0 and _ready(wrong_band[0],bid,&"retained_unavailable") and wrong_band[0].owner.take_count==0,
		"同版証拠でも別帯からは移譲しない")
	_close(wrong_band)
	_negative("証拠別identity",func(_o: ProofOwner)->void:pass,120000,true)
	_negative("250ms超の既着画素を拒否",func(o: ProofOwner)->void:o.delay=300)
	var frac := _new_pair()
	frac[0].owner.record.following.pts=360001
	var row_id := _req(frac,1,120000)
	_check(row_id>0 and _ready(frac[0],row_id,&"still_ready") and frac[1].poll(120000,func(_f: Dictionary)->bool:return true).get("state")==&"frame","Sが整数境界より微小に後なら可")
	_close(frac)
	var reentry := _new_pair()
	var rid := _req(reentry,1,120000)
	_check(rid>0 and _ready(reentry[0],rid,&"still_ready"),"取消対照ready")
	_check(reentry[1].poll(120000,func(_f: Dictionary)->bool:return reentry[1].stop(20,2)>rid).is_empty(),"callback中取消の画素は確定不可")
	_close(reentry)
	var revoke := _new_pair()
	var oid := _req(revoke,1,120000)
	_check(oid>0 and _ready(revoke[0],oid,&"still_ready"),"証跡失効対照ready")
	event = revoke[1].poll(120000,func(_f: Dictionary)->bool:
		revoke[0].owner.valid=false
		return true)
	_check(event.is_empty(),"callback後も同版証拠が失効したら採用なし")
	_close(revoke)
	_review_boundaries()
	_finish()


func _review_boundaries() -> void:
	var denied := _new_pair()
	var seq := _req(denied,1,120000)
	_check(seq>0 and _ready(denied[0],seq,&"still_ready") and denied[1].poll(120000,func(_f: Dictionary)->bool:return false).is_empty(),
		"consumer falseは採用しない")
	var later := _req(denied,2,110000)
	_check(later>seq and _ready(denied[0],later,&"still_ready") and denied[1].poll(110000,func(_f: Dictionary)->bool:return true).get("state")==&"frame",
		"未採用120msは表示位置を進めず110msを採用できる")
	_close(denied)
	var expiry := _new_pair()
	var er := _req(expiry,1,120000)
	_check(er>0 and _ready(expiry[0],er,&"still_ready"),"期限切れ対照ready")
	OS.delay_msec(330)
	_check(expiry[0].raw_ready_count()==0,"pollなしで未消費readyを回収")
	var es: Dictionary=expiry[0].status()
	_check(es.get("state")==&"retained_unavailable" and es.get("ready_frames")==0,"期限切れをreadyとして報告しない")
	var next := _req(expiry,2,119000)
	_check(next>er and _ready(expiry[0],next,&"still_ready"),"未消費の期限切れが次の前進を塞がない")
	_close(expiry)
	var pending := _new_pair()
	pending[0].owner.delay=550
	var pe := _req(pending,1,120000)
	_check(pe>0,"遅い供給者の対照を登録")
	OS.delay_msec(330)
	_check(pending[0].status().get("state")==&"retained_unavailable","供給者が動作中でも期限を先に公開")
	_check(_req(pending,2,120001)==0,"遅い供給者が退役するまでは重ねて起こさない")
	_close(pending)
	var borrowed := _new_pair()
	var bi := _req(borrowed,1,120000)
	_check(bi>0 and _ready(borrowed[0],bi,&"still_ready"),"期限をまたぐ貸出の正対照")
	var lease_row: Dictionary=borrowed[0].acquire()
	var lease_id: int=lease_row.get("lease_id",0)
	OS.delay_msec(330)
	var bv: Dictionary=borrowed[0].status()
	_check(lease_id>0 and bv.get("state")==&"retained_unavailable" and bv.get("pixel_bytes")==2*BYTES and lease_row.pixels.size()==BYTES,
		"実貸出を期限で奪わず保持＋貸出二枠のまま")
	_check(_req(borrowed,2,120001)==0,"返却前の二重貸出を防ぐ")
	lease_row.clear()
	_check(borrowed[0].release(lease_id) and not borrowed[0].release(lease_id) and borrowed[0].status().pixel_bytes==BYTES,
		"期限後の実貸出は所有者だけへ一度返却")
	_close(borrowed)
	var changed := _new_pair()
	var cg := _req(changed,1,120000)
	_check(cg>0 and _ready(changed[0],cg,&"still_ready"),"書き換わる世代の前段ready")
	var old_result: Dictionary=changed[1].poll(120000,func(_r: Dictionary)->bool:
		return changed[1].begin_source(21))
	_check(old_result.is_empty() and changed[0].status().get("lease_request_id",0)==0,
		"借用中の世代変更は旧採用を拒否し元貸出だけ返す")
	_close(changed)

func _finish() -> void:
	print("成功 %d 件、失敗 %d 件" % [pass_count,fail_count])
	quit(1 if fail_count else 0)
