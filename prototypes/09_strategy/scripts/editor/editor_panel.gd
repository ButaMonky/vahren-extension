# マップエディターの「データ」の窓に表示するパネルのひな形。
# 派生したパネルを editor_main.gd の PANELS に加えると、専用のタブができる。
# 編集した値は editor.push_custom() に元に戻す関数とやり直す関数を渡して記録する。
extends RefCounted

var editor
var title := ""


# 「データ」の窓を開いたとき、タブの中に部品を作る。
func build(_box: VBoxContainer) -> void:
	pass
