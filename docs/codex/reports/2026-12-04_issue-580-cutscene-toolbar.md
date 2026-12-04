# #580 演出の操作帯を見つけやすくする

## 1. まとめ

- 演出の上の帯で再生、最初へ戻る、1コマ前後に移動、元に戻す、やり直すを続けて押せます。コマ送りは目印と同じ1秒60コマで、タイムラインにフォーカスがある場合は Page Up・Page Down でも使えます。 [After Effects のコマ送りとショートカット](https://helpx.adobe.com/after-effects/desktop/get-started/keyboard-shortcuts/keyboard-shortcuts-reference.html)
- タイムラインの上で選んだ項目にキーを足し、選んだキーをコピーして元の項目に貼れます。移動・伸縮・別の項目への貼り付けは「キー操作…」から開き、名称やコマ数などの目印の設定は「目印…」から開きます。
- キーや帯が必要な操作、再生位置が帯の外にある操作、履歴が空の操作では、カーソルを乗せると使えない理由が読めます。帯の上下・分割・一時的な下見は、上の列から続けて使えます。
- 作品データ、タイムラインの時刻表示と既存のキー操作は変更していません。

![1366×768の演出画面。再生と履歴は上、選んだキーの操作はタイムライン直上](images/2026-12-04_cutscene-toolbar.png)

## 2. 作者として確認したこと

1. 演出を開き、再生の横にあるコマ送りを前後に押します。
2. 帯の中に再生位置を移し、タイムラインの上の「＋ キー」で現在の項目にキーを足します。
3. キーを選び「コピー」を押し、位置を移動して「貼る」を押します。
4. 「キー操作…」「目印…」を順に開き、伸縮の条件を読み、再生位置に目印を追加します。

開始は 5c136bd。枝は codex/cutscene-toolbar-494。実装前の専用試験はコマ送り・キー追加・小窓の入口がない箇所で成功0、失敗1でした。

## 3. 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用・Windows 1920×1080 | 19 | 0 |
| 専用・Windows 1366×768・画像 | 20 | 0 |
| 専用・画面なし | 19 | 0 |
| 戦略イベント編集 | 8 | 0 |
| 複数のキーと既存 Ctrl+C/V | 26 | 0 |
| タイムラインのポインター操作 | 18 | 0 |
| 演出の編集履歴 | 73 | 0 |
| 帯の一時的な下見（実画面） | 29 | 0 |
| 帯の表示順（実画面） | 14 | 0 |
| 目印（実画面） | 27 | 0 |
| 目印（画面なし・再確認） | 25 | 0 |

操作帯と小窓へ実画面の座標でクリックしました。目印の画面なし試験で一度だけ終了時の ObjectDB の警告が出ました。起点での比較と、最終版での画面なし・実画面の再試行では再現しませんでした。

## 4. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-580-cutscene-toolbar.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_cutscene-toolbar.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_toolbar.gd（許可：prototypes/09_strategy/tests/editor_cutscene_toolbar.gd）
結果：OK 4 件、NG 0 件
~~~
