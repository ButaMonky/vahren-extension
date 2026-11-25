# マップエディターの「道具」のひな形。道具を増やすときは、これを extends したファイルを1つ作り、
# editor_main.gd の TOOLS に足すだけでよい（ほかの道具や地図の作りにはさわらない）。
extends RefCounted

var editor                      # editor_main.gd
var title := ""                 # ボタンに出す名前
var hint := ""                  # 下の帯に出す使い方
var key := KEY_NONE             # 切り替えのキー


# よく使う設定を上の帯に置く。専用の設定がある道具だけで作る。
func build_quick(_bar: HBoxContainer) -> void:
	pass


# 詳しい設定の区画名と、その中身を作る関数を返す。
func sections() -> Array:
	return [["設定", build_options]]


# 道具を選んだときに、詳しい設定（色の一覧・数値など）を作る
func build_options(_box: VBoxContainer) -> void:
	pass


# ブラシ（何マスかまとめて塗る）を使うか。false ならクリックしたマス1つだけ
func uses_brush() -> bool:
	return true


# 押しっぱなしのとき、同じマスに何秒ごとにくり返しかけるか（0 = マスが変わったときだけ）
func repeat_interval() -> float:
	return 0.0


# 左ボタンを押した瞬間（start = 押したマス）
func begin_stroke(_start: Vector2i) -> void:
	pass


# 道具を選んだとき・ほかの道具に切り替えたとき
func activate() -> void:
	pass


func deactivate() -> void:
	pass


# 毎フレーム（選んでいる間だけ）
func process(_delta: float) -> void:
	pass


# 下の帯に出す、今の状態の説明（空なら出さない）
func status_text() -> String:
	return ""


# 左ボタンを離したとき
func end_stroke() -> void:
	pass


# 地図の上に描く下書き（四角を引いている途中など）。editor の重ね描きから呼ばれる
func draw_preview(_node: Node2D) -> void:
	pass


# ブラシの下のマスにかける。変えるときは editor.set_cell(...) を使う（元に戻す の記録も自動）
func apply(_cells: Array[Vector2i]) -> void:
	pass


# 右クリックの「スポイト」でマス c の中身を拾ったとき
func pick(_c: Vector2i) -> void:
	pass


# Alt＋左クリックで設定を採る。採る値がない道具でも地図には書き込まない。
func sample_cell(_c: Vector2i) -> void:
	pass

# 道具専用のキーなら処理する。
func handle_key(_event: InputEventKey) -> bool:
	return false

# ドラッグ終了時にまとめて適用する道具の指定。
func uses_shape() -> bool:
	return false
