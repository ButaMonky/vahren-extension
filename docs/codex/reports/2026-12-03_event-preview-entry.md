# 戦略イベントの下見で勢力と開始場面を選ぶ

[作業仕様・PRの引き継ぎ先　Issue #300](https://github.com/ButaMonky/vahren-extension/issues/300)

## できるようになったこと

イベント編集画面の「下見の勢力」でプレイヤー勢力を選び、章の冒頭または左の一覧で選んだ場面から再生できる。Lua条件の場面を選ぶと、その勢力で条件を評価した結果がすぐに表示される。

![街道の守備隊を選び、通行する門を決めるLua条件から下見できる画面](2026-12-03_event-preview-entry.png)

| 仕様 | 結果 |
| --- | --- |
| 勢力ごとの分岐を試す | 青は東門、赤は西門に到着。中立勢力は候補から除いた |
| 冒頭と途中の再生を切り替える | 左の一覧でLua条件を選んだまま、2通りの開始を両勢力で確認した |
| 次章へ進む | どちらの開始方法でも勢力を引き継ぎ、次章はその章の冒頭から再生した |
| 本番の進行と保存を保つ | 編集通知0回。作品と進行中データが下見前後で一致した。保存スロットのSHA-256が一致し、再読込すると元の赤勢力の冒頭に戻った |

## 実装と範囲

- `prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd` に勢力の選択欄と開始ボタンを追加。途中開始には、選んだ場面IDと勢力を下見プレイヤーの既存の再開処理へ渡す。
- `prototypes/09_strategy/tests/editor_event_preview_entry.gd` に、本番を保存してから同じ作品の下見を試す回帰試験を追加。
- 報告書と画面写真は `docs/codex/reports/` に収録。公開関数・保存形式の追加はない。

## 確認結果

Windows、Godot 4.7.2。下記7本は `--headless --audio-driver Dummy --path prototypes/09_strategy --script res://tests/<試験名>.gd` で実行し、終了コードはすべて0。試験のユーザーデータは一時ディレクトリに分離した。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| editor_event_preview_entry | 22 | 0 |
| check_scenario_event | 10 | 0 |
| check_chapter_end_links | 14 | 0 |
| editor_event_duplicate | 15 | 0 |
| editor_event_safe_delete | 22 | 0 |
| check_portable_fortress_campaign | 35 | 0 |
| check_campaign_result_resume | 20 | 0 |
| 合計 | 138 | 0 |

実装前には専用試験が「下見用の勢力を選べる」で失敗した。実装後、画面付きのCompatibility描画でも専用試験を実行し、画像の保存を含めて23件成功、0件失敗。画像で操作欄と台本の開始場面を確認した。戦闘計算・地図の読み書きに変更はなく、照合値7本の再計測は対象外。

変更範囲は Issue #300 の許可パスを一時仕様書に転記し、`python tools/check_scope.py --spec <一時仕様書> --base 2db2aba6688e0986e37b118594f1fc33946792e4` で照合した。出力は「結果：OK 4 件、NG 0 件」。

## 画面で試す手順

1. 戦略地図の編集画面で「イベントを作る」を押し、勢力で行き先が分かれる章を選ぶ。
2. 左の場面一覧でLua条件を選び、「下見の勢力」を切り替えて「選んだ場面から下見」を押す。Escで編集画面に戻る。
3. 同じ場面を選んだまま「冒頭から下見」を押し、台本の「最初の場面」から始まることを確かめる。

## 仕様上の判断

途中開始では、それまでの選択肢と勝敗は未指定として評価する。その履歴を含めて確認するには「冒頭から下見」で選択肢や戦闘を通る。初期勢力には従来の下見と同じく先頭の非中立勢力を使う。

## 作業記録

- 担当　Codex
- ブランチ　`codex/event-preview-entry-context` → `prototypes-02-09`
- 起点　`2db2aba6688e0986e37b118594f1fc33946792e4`
- 作業コピー　`C:/Users/Saito/AppData/Local/Temp/vahren-event-preview-entry-context-300`
- 実装と試験　`f50aa6f` 勢力と開始場面を指定してイベントを下見できるようにする
