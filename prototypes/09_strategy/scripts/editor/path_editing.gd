extends RefCounted
const Model:=preload("path_model.gd")
const OPERATIONS:=["点を消す","線を消す","点で分ける","つなぐ","閉じる・開く","向きを逆に","なめらか","角","左右対称","ふつうのパスにする","複製","削除","名前を変更"]
const USES:=["高さを決める","選択範囲にする","彫る/盛る","なぞって描く"]

static func reverse(line:Dictionary) -> void:
	line.nodes.reverse()
	for n in line.nodes:
		var v:=Vector2(n[2],n[3]);n[2]=n[4];n[3]=n[5];n[4]=v.x;n[5]=v.y

static func segment(line:Dictionary,pos:Vector2) -> int:
	var nearest:=-1
	var distance:=INF
	for i in line.nodes.size()-(0 if line.closed else 1):
		var piece:=Model.curve({"nodes":[line.nodes[i],line.nodes[(i+1)%line.nodes.size()]],"closed":false})
		var d:=piece.get_closest_point(pos).distance_squared_to(pos)
		if d<distance:nearest=i;distance=d
	return nearest

static func cut(path:Dictionary,index:int,k:int,split:bool) -> void:
	var line:Dictionary=path.lines[index]
	var pts:Array=line.nodes
	if k<0 or k>=pts.size():return
	var start:=k if split else k+1
	if line.closed:
		line.nodes=pts.slice(start)+pts.slice(0,k+1)
		line.closed=false
	elif split and k in [0,pts.size()-1]:return
	else:
		var tail:=line.duplicate(true)
		tail.nodes=pts.slice(start).duplicate(true)
		line.nodes=pts.slice(0,k+1)
		if not tail.nodes.is_empty():path.lines.insert(index+1,tail)

static func join(tool,first:int,left:int,a:int,second:int,right:int,b:int) -> bool:
	if first==second and left==right:return false
	var path:Dictionary=tool.paths()[first]
	var other:Dictionary=tool.paths()[second]
	var line:Dictionary=path.lines[left]
	var end:Dictionary=other.lines[right]
	if line.closed or end.closed:return false
	if a==0:reverse(line)
	if b>0:reverse(end)
	if Model.point(line.nodes.back()).is_equal_approx(Model.point(end.nodes.front())):
		line.nodes[-1][4]=end.nodes[0][4];line.nodes[-1][5]=end.nodes[0][5]
		end.nodes.pop_front()
	line.nodes.append_array(end.nodes)
	other.lines.remove_at(right)
	if first!=second and other.lines.is_empty():
		tool.paths().remove_at(second)
		if first>second:first-=1
	tool.selected=first;tool.line_index=left-int(path==other and right<left);tool.held=-1
	return true

static func nearest_join(tool,first:int,second:int) -> bool:
	var best:=[]
	var dist:=INF
	var paths:Array=tool.paths()
	for i in paths[first].lines.size():
		var l:Dictionary=paths[first].lines[i]
		if l.closed or l.nodes.is_empty():continue
		for j in paths[second].lines.size():
			var r:Dictionary=paths[second].lines[j]
			if r.closed or r.nodes.is_empty() or first==second and i==j:continue
			for a in [0,l.nodes.size()-1]:
				for b in [0,r.nodes.size()-1]:
					var d:=Model.point(l.nodes[a]).distance_squared_to(Model.point(r.nodes[b]))
					if d<dist:dist=d;best=[i,a,j,b]
	return false if best.is_empty() else join(tool,first,best[0],best[1],second,best[2],best[3])
