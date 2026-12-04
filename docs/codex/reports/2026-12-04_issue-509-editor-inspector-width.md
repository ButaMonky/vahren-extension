# #509 戦闘マップのエディター：右の設定の欄が狭く切れる

- 担当：Claude
- 起点：60bc575
- ブランチ：claude/editor-inspector-width

## 変えたこと
- 右の設定の欄の左端に、幅を変える区切り（6px）を足した。乗せるとカーソルが左右の矢印になり、明るくなる。ドラッグで 320〜760px の間で幅を変えられ、離したときの幅を user://editor_layout.cfg に覚える。ダブルクリックで元の幅（380px）に戻す。
- 右の欄の中身は横にスクロールさせず、欄の幅に合わせて折り返すようにした（右で切れていた「作る」ボタンや説明文が見える）。
- 素材の道具の「足元の点」「占めるマス」の数字の入力に最小幅と伸びる設定を付け、詰まって重ならないようにした。
- 素材ライブラリの場所は「…/09_strategy/library」のように末尾だけ見せ、全体はツールチップにした。

## 残り（この PR では未着手、#509 は開いたまま）
- ライブラリの場所のコピーのボタン。
- 使っていない左の欄を畳む機能。

## 変えたファイル
- prototypes/09_strategy/scripts/editor/editor_main.gd（右の欄を作る所と、幅の関数）
- prototypes/09_strategy/scripts/editor/tool_assets.gd
- prototypes/09_strategy/tests/editor_inspector_width.gd（新規）

## 試験（Linux）
- editor_inspector_width 10/0（新規）
- editor_asset_search 26/0（画面あり 27/0、画像で右の欄が切れないことを確認）、editor_asset_shelf_history 26/0、editor_object_check 8/0
- editor_modes は 131/38 だが、起点でも同じ 131/38（数字キーのモード切り替えの既存の失敗。この変更とは無関係）

## 未確認
- 実際のマウスでのドラッグ。試験は区切りの gui_input を直接呼んで確かめている。xvfb で実際のマウス入力（Input.parse_input_event / push_input）を送る試験も作ったが、区切りに入力が届かず（乗せた判定だけは区切りになる）、原因を切り分けられなかったので入れていない。Windows の 1920×1080・1366×768 での実操作（ドラッグ・幅を覚える・ダブルクリックで戻る・狭い幅での入力とボタン）は未確認。
- 修正：ツールチップの判定を、Windows のドライブ付きパスでも通るよう、素材ライブラリの実パスとの比較に変えた。
