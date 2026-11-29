# ゲームと編集画面で共有する、台本の地形参照の読み替え。
# 台詞・雨の種類・素材名・自由に書いた文字列はそのまま残す。
extends RefCounted

# 氾濫の変化先と、地形変化の各マスの変化先だけを書き換えた写しを返す。
static func rewrite_script(data: Dictionary,old_id: String,new_id: String) -> Dictionary:
	var copy := data.duplicate(true)
	var count := 0
	for track in copy.get("tracks",[]):
		if not track is Dictionary: continue
		match track.get("type",""):
			"flood":
				if track.get("terrain","shallow")==old_id:
					track.terrain=new_id
					count+=1
			"terrain":
				for cell in track.get("cells",[]):
					if cell is Array and cell.size()>=4 and cell[3]==old_id:
						cell[3]=new_id
						count+=1
	return {"data":copy,"counts":{"scripts":count},"error":""}
