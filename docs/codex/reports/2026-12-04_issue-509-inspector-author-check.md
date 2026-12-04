# #509 素材の設定欄を狭い画面で操作する

## 1. まとめ

| 作者の操作 | 直したこと |
| --- | --- |
| 設定欄の幅を変える | 地図との境目をドラッグし、離した幅を覚える。ダブルクリックで戻す。高さ・地形・物では既存の開閉ボタン側の区切りだけが表示される。 |
| 素材の足元・大きさを数字で指定する | 足元の横と縦、占めるマスの横幅と奥行きを一行ずつ表示する。新しい世界の入力と「作る」も縦に置く。 |
| 素材フォルダーを探す | 短い場所の表示からツールチップで全体を読み、「場所をコピー」でフルパスをコピーする。 |
| 地図のために場所を空ける | 素材モードの左欄をその場で畳み、同じ位置のボタンで戻す。 |

![1366×768で、幅最小の素材の設定欄](images/2026-12-04_inspector-assets-1366.png)

## 2. 作者目線で見つけたこと

- 境目が二つあると、どちらを動かせばよいか迷います。欄を隠したあとに残る線も、何のために触れるのか分かりませんでした。既存の開閉と幅調整を同じ境目にまとめました。
- 数値を同じ行に置くと、ラベルと数値を対応させる負担が増えます。1366×768では、座標を直しているのか占める範囲を直しているのか、一行ずつ読めるようにしました。
- GIMPの、本体を見渡せるよう必要なときにパネルを畳む操作を参考にしました。 [GIMPの画面構成](https://docs.gimp.org/3.0/en_GB/gimp-concepts-main-windows.html)
- 狭い幅で素材名の後にIDが並ぶと、一覧と設定で同じIDが繰り返し目に入ります。同名素材を見分ける際にはIDが必要なので、名前、補助ID、検索の役割を別の点検項目にします。

## 3. 確認

先行PR #532 の Windows 画面で、幅のドラッグは動きました。コピー・左欄の開閉・高さの区切りの重複を確かめる追加試験は成功20、失敗8。修正後は1920×1080・1366×768を開き、表示された位置へマウスの移動・クリック・ドラッグを配信して成功37、失敗0でした。左欄の開閉、コピーしたパス、幅を覚えて戻す操作、幅最小での数値欄とボタンの右端まで確認しました。

### 画面で試す

1. 地図エディターの「素材」で右欄の境目を左へドラッグし、ダブルクリックで戻す。
2. 「場所をコピー」を押して、任意の文字欄に貼り付け、フルパスを確認する。
3. 左の矢印で道具欄を畳み、もう一度押す。物の画像を選んで最小幅にする。
4. 高さモードに切り替え、右欄を隠す。設定欄と一緒に幅を調整する区切りが隠れるのを確認する。

### 作業場所

開始 `2be7d32`。枝 `codex/editor-inspector-author-check`。#532 の2コミットを取り込み、作者の操作と範囲を確認してから追加修正しました。左の開閉は素材モードで有効で、ほかのモードの開閉はその画面で扱います。

### 関連試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| editor_asset_search | 26 | 0 |
| editor_asset_shelf_history | 26 | 0 |
| editor_object_check | 8 | 0 |
| editor_inspector_width（画面なし） | 10 | 0 |

地図の読み書きとC++は変更していません。

## 4. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-509-editor-inspector-width.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-04_issue-509-inspector-author-check.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_inspector-assets-1366.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/editor_main.gd（許可：prototypes/09_strategy/scripts/editor/editor_main.gd）
OK  prototypes/09_strategy/scripts/editor/slim_panels.gd（許可：prototypes/09_strategy/scripts/editor/slim_panels.gd）
OK  prototypes/09_strategy/scripts/editor/tool_assets.gd（許可：prototypes/09_strategy/scripts/editor/tool_assets.gd）
OK  prototypes/09_strategy/tests/editor_inspector_width.gd（許可：prototypes/09_strategy/tests/editor_inspector_width.gd）
結果：OK 7 件、NG 0 件
~~~
