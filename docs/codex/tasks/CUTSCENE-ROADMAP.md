# 演出エディターの作業の順番（TASK-114〜125）
作者と決めた方針（#622・#623・#626・#627・#630、資料 claude/cutscene-aviutl-ae-features.md）：
- 中身は Flash 式（止まる区切り・自分で回る部品・ラベル・ボタン・Lua）。画面は AviUtl・After Effects 方式、1段に帯1本。言葉は AviUtl（AE の呼び名に切り替え可）。
- まずギャルゲーに出てくる程度の演出が作れること。凝ったスクリプトより基礎の機能。
- AviUtl のスクリプト（.anm など）は読み込まない。

## 順番と依存
どれも `cutscene_editor.gd`・`cutscene_canvas.gd`・`cutscene_sample.gd` を触るので**並行しない**。上から順に、前の作業の取り込み後に着手する。

| 順 | 仕様書 | 中身 | 前提 | ほかに触るファイル（予約に注意） |
|---|---|---|---|---|
| 1 | TASK-114 | クリック待ちの区切り、本線の時刻 t と経過時間 e（`cutscene_clock.gd`） | — | `scenario_event_view.gd`（イベント側の作業 #600・#640 などの後） |
| 2 | TASK-115 | 移動方法（AviUtl 式）、クリック待ちの間も動き続ける、言葉の表 `data/system/terms.json` | 114 | `editor_settings.gd`、`scenario_event_view.gd` |
| 3 | TASK-116 | 重ね順を自由に（配列の順＝描く順）、1段1帯の時間軸（▶・表示・音・ロック・単独） | 115 | `scenario_event_view.gd` |
| 4 | TASK-117 | どの物にも同じ基本の項目（X・Y・Z・拡大率・縦横比・透明度・回転・X/Y軸回転・中心）、合成モード13種、マスクを全部に | 116 | `shaders/cutscene_layer_blend.gdshader` |
| 5 | TASK-118 | 図形、フレームバッファ、帯にフィルタを積む仕組みと最初のフィルタ | 117 | `shaders/` に新しいフィルタ |
| 6 | TASK-119 | カメラ制御（3D のカメラ、Z による視差） | 117（実際は 118 の後） | `cutscene_camera_guide.gd` |
| 7 | TASK-120 | フィルタオブジェクト、今の範囲の効果（ゆがみ・白黒・発光）の移し替え | 118・119 | 範囲の効果の古い試験 |
| 8 | TASK-121 | テキストの強化（フォント・縦書き・ルビ・制御文字・1文字ずつ動かす） | 117（実際は 120 の後） | 新規 `cutscene_text.gd` |
| 9 | TASK-122 | 会話の窓（メッセージ窓・台詞の一括入力・既読・オート・スキップ・履歴） | 114・121 | `scenario_event_view.gd`・`scenario_event_editor.gd`・`data/system/settings.json` |
| 10 | TASK-123 | 下見で物を直接つかんで動かす（選ぶ・枠とつまみ・スナップ・自動で中間点・軌跡） | 117・119（実際は 122 の後） | `cutscene_camera_guide.gd`、新規 `cutscene_object_guide.gd` |
| 11 | TASK-124 | 全項目の設定欄、グラフエディター（値・速度）、親子とヌル、軌跡のベジェの取っ手 | 123 | 新規 `cutscene_graph_editor.gd`、`cutscene_object_guide.gd` |
| 12 | TASK-125 | 遊べる演出：ボタン・ラベルへのジャンプ・目印の動作・変数・演出の Lua・結果をイベントへ返す | 114・115・122・124 | 新規 `cutscene_lua.gd`、`scenario_event.gd`・`scenario_event_editor.gd`・`scenario_event_view.gd`（イベント側の作業の後） |

## 共通の決まり
- 古い演出の見た目を変えない（各仕様書の画素の試験）。
- 新しく足す画面の文字は言葉の表（TASK-115 以後）から引く。
- 試験は仕様書の「合格の試験」を先に作ってから実装する。報告書に本数と画像。

## この後に仕様を書く予定（作者と相談しながら）
- #682 の続き（深度ぼけ）、#683 3D モデル（VRM → MMD、影・トゥーン・自由なシェーダー）
- Moho 式のボーン（2本のボーンの角度で顔の向き）— Moho を触って比べてから
