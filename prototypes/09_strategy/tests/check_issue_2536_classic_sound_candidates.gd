extends SceneTree
const AudioScript=preload("res://scripts/audio/audio.gd")
class Recorder extends AudioScript:
	var calls:Array[String]=[]
	func se(id:String, _opts:Dictionary={}) -> int:
		calls.append(id)
		return 7 if sounds.has(id) else -1
func _initialize()->void:
	var a:=Recorder.new()
	a.sounds={"hit_s15a":{},"hit_s15b":{},"single":{},"literal,key":{}}
	if not a.has_method("se_classic"):
		print("RED: battle has no candidate-aware dispatch")
		a.free()
		quit(1)
		return
	a._rng.seed=42
	var fail:=0
	for row:Array in [["single","single",7],["literal,key","literal,key",7],["@","","-1"],["missing,,, hit_s15a, @","hit_s15a",7],["bad,none","","-1"]]:
		a.calls.clear()
		var rc:int=a.se_classic(row[0])
		if rc!=int(row[2]) or a.calls!=([] if row[1]=="" else [row[1]]):fail+=1
	var seen:Dictionary={}
	for i:int in range(32):
		a.calls.clear()
		if a.se_classic("hit_s15a, hit_s15b")!=7 or a.calls.size()!=1:fail+=1
		else:seen[a.calls[0]]=true
	if seen.size()!=2:fail+=1
	print("checks=38 failures=",fail," choices=",seen.keys())
	a.free()
	quit(1 if fail else 0)
