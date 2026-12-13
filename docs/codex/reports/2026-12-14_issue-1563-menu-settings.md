# #1563 設定メニューのメニュー設定4種
ブランチ claude-duet/menu-settings、起点 origin/prototypes-02-09（443c7764）。AviUtl2 の公開マニュアルにある「〜メニューの設定」4種（並び順・ラベルによる階層・表示/非表示）を、時間制御メニューの設定と同じ画面と保存形式で追加した。

## 追加したもの
- `scripts/strategy/cutscene_menu_order.gd`（新規）：4種の共通部品。
  - `open(board, key)`：Codex 作の `cutscene_curve_menu_settings.gd` の画面を題名だけ変えて開く。まだ保存していない項目には、元のメニューでの階層をラベル欄に入れて表示する。
  - `object_tree(branch, tree)`：余白メニューの JSON の枝を設定どおりに組み直す。
  - `arrange(menu, key)`：組み立て済みの PopupMenu を並べ替える。番号・チェック・無効・付加情報・アイコンは保ち、子メニュー（階層）で選んだ項目は元のメニューの `id_pressed` として届ける。
  - `find(menu, id)` / `metadata(menu, id)`：子メニューを含めて番号から項目を探す。
  - 保存先はメニューごとに別ファイル `user://cutscene_menu_<object|movement|color|font>.cfg`。中身は時間制御メニューと同じ `[menu] items=[{name, folder, shown}]`。ファイルが無い間は元のメニューを一切変えない。保存に無い新しい項目は末尾に、知らない名前は無視する。
- 設定メニューの4項目（オブジェクト追加・トラックバー移動・プリセット色・フォント）を有効化。

## 既存ファイルへの接続（行数）
- `cutscene_main_menu.gd`：+3行（読み込み1行、4項目を actions に登録する2行）。
- `cutscene_movement_menu.gd`：+2行・変更2行（読み込み、`arrange` 呼び出し、`_choose` の項目探しを子メニュー対応に）。
- `cutscene_blank_menu.gd`：+1行・変更2行（メディア・フィルタオブジェクト・フィルタ効果の枝を `object_tree` に通す）。
- `cutscene_color_palettes.gd`：+7行（空行含む）（`arrange` 呼び出しと、階層内の色を返す `preset_color`）。
- `cutscene_editor.gd`：変更3行。プリセット色の選択を `index_pressed` から `id_pressed` に替え、色を `preset_color` で探す（階層内の色を選べるようにするため避けられなかった）。
- `cutscene_curve_menu_settings.gd`：変更なし。

## 対象の決め方
- オブジェクト追加：余白メニューの「メディアオブジェクトを追加」「フィルタオブジェクトを追加」「フィルタ効果を追加」の中身を1つの一覧（144件）で設定。ラベルは各枝の中での階層。同じ名前は3つの枝で同じ設定を使う。オブジェクト設定欄の「＋」から開くフィルタ効果の一覧は対象外。
- トラックバー移動：移動方法メニューの15件。
- プリセット色：色設定のパレットの名前付きの色。パレットが複数のときは「パレット名 ／ 色名」が項目名になるため、パレット数が変わると以前の設定は新しい項目として末尾に回る。
- フォント：端末の書体一覧（`OS.get_system_fonts()`）を設定・保存できる。文字オブジェクトの書体を選ぶ欄がまだ無いため、設定を反映する先は無い（書体欄を作るときに `arrange` を呼ぶ）。

## 検証
Godot 4.7.2、xvfb、Dummy音声。新規 `tests/editor_issue_1563_menu_settings.gd` 成功47 失敗0（既定の順序、並べ替え・非表示・2段の階層・新規項目の末尾追加の反映、4項目の題名と有効化、階層内から選んだ移動方法・画像ファイル追加・プリセット色の適用と取り消し）。試験の設定は一時的な名前で保存し、終了時に消す。
関連の既存試験：movement_menu 44、curve_menu 27、curve_targets 32、inspector_context 22、color_palettes 20、color_target 27、blank_menu 30、add_current 22、band_display 29、click_focus 46、cursor_bar 24、group_click 50、layer_snap 50、range_cut 72、right_cursor 44、main_menu 32、popup_style 24、initial_timeline_layers 13、すべて失敗0。照合値は check_strategy hash=9d4e0516a15f36f1、check_determinism CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20 で変化なし。
注意：color_palettes の「時刻変更後に古い候補を適用しない」は `index_pressed` を直接送る試験のため、接続を `id_pressed` に替えた後は何も起きずに成功する（結果は同じだが確認の意味は弱くなった）。

## 残り
- AviUtl2 実機の各設定画面の寸法・既定の大きさは未確認（時間制御メニューの画面と同じ 590×388）。
- 説明文は時間制御メニュー用の「移動\速い」の例のまま。
- フォントメニューの「ドロップダウンにも適用」と見本の文字は未実装（共通画面の変更が必要なため）。
- オブジェクト設定欄のフィルタ効果追加メニューへの反映、独立レビュー、作者確認は未了。
