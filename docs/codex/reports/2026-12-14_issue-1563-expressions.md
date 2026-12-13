# #1563 数値欄の計算式・参照式・エイリアス

- ブランチ：`claude-duet/expressions`（`prototypes-02-09` の `434b0807` から）
- 元の仕様：`aviutl2-spec/expressions-and-aliases.md` 1〜4 章、`audit-layer-editing.md` L5、`audit-menus.md` M2
- Codex とは #1563 で「数値欄とエイリアスは Claude 側」と取り決め済み

## したこと

### 1. 数値欄の計算式（`cutscene_track_bar.gd`）
- 直接入力に `100*2+5` などを打って Enter（または欄の外を押す）と、その場で計算して答えの数を入れる。式は残さない。
- 計算は新しい小さな計算機 `cutscene_calc.gd` で行う。入力を GDScript として実行しない（CLAUDE.md の「改造に GDScript を読み込まない」に合わせる）。
  - Godot の SpinBox は自前で式（Expression）を実行し、`^` が排他的論理和になる・関数も通る。答えを先に数へ置き換えてから SpinBox に渡すので、こちらは使われない。
- 記号の意味は AviUtl2（Lua）と同じ：`^` はべき乗（右から、`-2^2 = -4`）、`%` は床方向の余り（`-1 % 3 = 2`）、`/` は小数の割り算。
- 打てる文字は `0-9 + - . * / % ^ ( )` と空白だけ（ほかの文字は打っても入らない）。
- 読めない式・0 で割る式は値を変えず、欄を元の数に戻す。

### 2. 参照式（`cutscene_reference.gd`、移動方法メニューの「参照式」）
- 仕様の「このゲームで要るか」が「要る」なので作った。帯に `"ref_expr": {"x": "above.X + 100"}` の形で持つ。
- 名前メニューの「参照式」で入力窓（題「参照式」）を開き、式を入れる。空にすると外す。履歴に1回積む。式を付けた項目は印が付く。
- 使える名前：同じ物の項目（`X`・`拡大率` などの項目名か項目のID）、`$`（自分の項目）、`above`/`under`/`above2`…、`layer3`、段の名前、`above.X`・`layer3.$`。関数は `@max` `@min` `@abs` `@floor` `@clamp` など（`@` を付ける）。
- 計算は `cutscene_sample.gd` の `sample()` で毎コマ行う（1行のつなぎ）。編集画面の下見とゲームの再生は同じ `sample()` を通るので同じ値になる。保存前の検査（`validate`）でも式の形を確かめる。

### 3. エイリアス（`cutscene_alias.gd`）
- 帯の右クリック「エイリアスを作成」→ 入力窓（エイリアス名・ラベル）→ ファイルに書く。同じ名前があれば上書きを確かめ、「いいえ」なら入力に戻る。
- 置き場所は仕様 3.4 のとおり ProgramData ではなく編集画面のデータフォルダ：`user://cutscene_aliases/`（一つ下のフォルダまで読む）。中身はこのゲームの帯の JSON（AviUtl2 の `.object` とは互換を取らない）。
- ラベルはファイルに書かず `user://cutscene_alias_labels.cfg` に残す。オブジェクト追加メニューの「メディアオブジェクトを追加」に、ラベル（`\` で多階層）を既定の階層として並ぶ。「オブジェクト追加メニューの設定」にも並ぶ。
- 選ぶと、右クリックした段・時刻に同じ物（参照式も含む）を新しい ID で足す（貼り付けと同じ処理）。
- 名前メニューの「エイリアスを作成」：今の区間の移動方法と設定を `.track` に書く。名前メニューの最後にラベルの階層で並び、選ぶと同じ方法・設定になる。

## 未確認のところ
- 参照式の参照先が無いとき・循環したときの AviUtl2 の動き：ここでは式を付ける前の値のまま／循環した先は式を付ける前の値。
- `above` は「今の時刻に物がある、いちばん近い上の段」とした。
- 「エフェクト名.項目名」のエフェクト名：このゲームの物は効果の段を持たないので、別の物を指すときは最後の部分だけを項目名として読む。同じ物では項目名だけ。
- 参照式を付けた欄の見た目、名前メニューの「参照式を編集」などの並び：実機で未確認のため、印（チェック）だけにした。
- 物のエイリアスの既定ラベル（「オブジェクト」か「全体」か）、追加メニュー・移動方法メニューでの並ぶ位置。
- AviUtl2 はラベルを追加メニューの設定に記録する（推定）。ここでは別の設定ファイルに名前ごとに残し、追加メニューの既定の階層として使う。
- メニューにもとからある項目と同じ名前のエイリアスは作れないようにした（メニューで見分けられないため。AviUtl2 では作れるかもしれない）。
- 数値欄で式の答えを範囲・刻みに丸めるか：SpinBox の範囲・刻みにそのまま任せた。
- `+5` は Lua では書けないが、符号付きの表示をそのまま確定できるよう許した。

## 残り
- 「エイリアスをファイルに保存」（保存先を選ぶ）、`.object` のドラッグ＆ドロップ、フィルタ効果のエイリアス（`.effect`）、エクスプローラーの「エイリアス」フォルダのつなぎ。
- 参照式はカメラ帯（`camera_at`）と残像の過去の姿には効かない。設定欄の数値は式を付ける前の値を表示する。
- 参照式の名前は、項目の表示名の一部（X・Y・Z・拡大率・Z軸回転・不透明度と、テキスト・窓・入れ子・ゆがみ・発光の欄の名前）と項目のIDだけを読む。

## 変えたファイル
- 新規：`cutscene_calc.gd`、`cutscene_reference.gd`、`cutscene_alias.gd`、`cutscene_field_dialog.gd`、`tests/editor_issue_1563_expressions.gd`
- 変更：`cutscene_track_bar.gd`、`cutscene_movement_menu.gd`
- 小さなつなぎ：`cutscene_sample.gd`（+4 行）、`cutscene_band_menu.gd`（+2 行）、`cutscene_blank_menu.gd`（+5/−2 行）、`cutscene_menu_order.gd`（1 行）
- `cutscene_editor.gd`・`cutscene_object_inspector.gd` は変えていない。
- 既存試験の更新（「参照式・エイリアスは未接続のまま」を確かめていた3か所を「つながった」に）：`editor_issue_1563_movement_types.gd`、`editor_issue_1563_menu_settings.gd`、`editor_issue_1643_movement_menu.gd`

## 試験（xvfb）
| 試験 | 結果 |
|---|---|
| editor_issue_1563_expressions（新） | 成功 101 / 失敗 0 |
| 関連の既存試験 28 本（slider_ops・movement_menu・band_menu・blank_menu・add_current・menu_settings・1645 の帯操作など） | 全部成功（SCRIPT ERROR なし） |
| editor_number_slider | 成功 78 / 失敗 1（元のブランチでも同じ 1 件） |
| check_cutscene_* の一部 11 本 | 全部成功 |
| check_strategy | hash=9d4e0516a15f36f1（変わらず） |
| check_determinism | CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（変わらず） |

試験は一時フォルダ（`user://test_1563_expressions_*`）を使い、終わりに消す。
