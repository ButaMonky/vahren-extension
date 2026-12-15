# #1645 空白メニューの「オブジェクト選択」とCtrl

第1段階。wave1226/vahren-extension、codex/1645-ctrl-select、起点 d4bf736b、範囲 af7ddfe9。実装・試験は本書と同じコミット。

## 根拠と判断

AviUtl2 2.1.21a 実機の「レイヤー空白.json」では親は無効、配下の4項目はすべて有効。作者画像7a7be33aは帯が存在する状態でも親が灰色。提供された静的解析資料から「オブジェクト選択」の文字列参照に絞って確認すると、メニュー生成時にCtrlを押している場合だけ親を有効にしている。[仮想キー表](https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes) と [GetKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getkeystate) でキーと押下状態の読み方を確認した。Ctrl押下時の実機画面は未撮影。開発版ではメニューを開く右ボタン解放時の入力を使う。

## 実装

cutscene_layer_view_drag.gd から cutscene_editor.gd の空白用経路にCtrlを渡し、cutscene_blank_menu.gd の build に省略可能な ctrl_pressed を追加。子4項目の有効状態は再生位置によらず、実行は既存の選択処理に任せる。該当なしでは選択を保持。上部「編集」と右ドラッグには変更なし。

通常の右クリック

![通常](images/issue-1645-ctrl-select-normal.png)

Ctrlを押して右クリックし、右キーで子を開いた状態

![Ctrl](images/issue-1645-ctrl-select-ctrl.png)

通常時の矢印は実機より濃い。物理マウスでの実機と開発版の並行操作、別DPIは未確認。

## 試験

Godot 4.7.2、分離デスクトップ、音声Dummy。専用試験は1920×1080と1366×768でレイヤー編集に押下と解放を送り、Ctrlの4通り、メニューの状態、全選択、履歴を確認。修正前12件不一致、修正後32件成功。独立レビューで必須修正なし。

|試験|成功|
|---|---:|
|editor_issue_1645_ctrl_select|32|
|editor_issue_1645_blank_menu|81|
|editor_issue_1645_layer_drag_scale|44|
|editor_issue_1645_object_selection|74|
|editor_issue_1645_blank_spacing|70|
|計|301|
