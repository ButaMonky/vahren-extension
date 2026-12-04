# #510 戦略地図の作品設定と戦場の下見

## 1. まとめ

| 項目 | 結果 |
| --- | --- |
| 作品名を探す | 「ファイル」から「作品の設定…」を開き、シナリオ名を変更できる。適用前にキャンセルできる |
| 拠点で使う地図を見分ける | 戦場の名前・ファイル名・真上から見た小画像を表示。参照先のパスはマウスを重ねると読める |
| 地図を取り替える | ファイル選択で差し替えると名前と画像が更新される。見つからない地図にはその旨を表示する |
| 拠点の札と地方 | #517 の重なり回避・地方選択を引き続き使う。拠点は地図上の印から選ぶ |
| 下書きと通常の試遊 | 名前と地図の保存形式を維持。空の作品から保存・開き直し・戦闘・結末まで確認 |

## 2. 作者の目線で気づいたこと

- 作品名の欄が拠点を選ぶたびに上に出ると、「この名前は今選んだ拠点に付くのか」と迷う。作品全体に効く項目をメニューに置き、適用とキャンセルを分けた。Godot も全体設定を上部のメニューから開く。[Godot のプロジェクト設定](https://docs.godotengine.org/en/stable/tutorials/editor/project_settings.html)
- 相対パスの文字だけでは、似た名前の戦場を選び間違えても分かりにくい。戦場名・ファイル名と地形の小画像を一緒に見せる。地図のデータに名前と画像の下見を添える考え方は QGIS のブラウザを参照した。[QGIS のブラウザパネル](https://docs.qgis.org/4.4/en/docs/user_manual/introduction/browser.html)
- 下見は地形の色と覆い、穴の確認用。高さ、建物、部隊の配置の詳細はマップエディターで見る。#506 に残る操作メニュー全体の整理とは分けた。

## 3. 変更したファイル

- strategy_map_editor.gd に作品名の小窓、選択拠点の戦場の下見を追加。
- editor_strategy_map_settings_preview.gd で作品名の適用・破棄、拠点選択、戦場の差し替え・欠落時を確認。
- editor_strategy_map_labels.gd、editor_blank_project_campaign.gd、check_strategy_project_inspector.gd は移動した設定と地図選択の入口に合わせた。既存の重なり、保存から試遊、欠落修復の確認は維持した。

## 4. 実画面での操作

1. 戦略地図の左上の「ファイル」から「作品の設定…」を開く。
2. シナリオ名を入力して「適用」。変更が不要なら「キャンセル」。
3. 地図上の拠点を選び、右の「戦う地図」で名前と絵を見る。
4. 「ゲーム用の地図を選ぶ…」で別の地図を指定し、名前と絵が変わることを確かめる。

## 5. 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 作品の設定・戦場の下見（画面なし） | 10 | 0 |
| 拠点の札・地方 | 12 | 0 |
| 作品の検査と修復 | 32 | 0 |
| 空の作品から通常戦闘・結末 | 62 | 0 |
| 拠点・道・退却路の履歴 | 19 | 0 |

実装前は専用試験が「ファイルの位置から作品の設定を探せる」で失敗した。

開始コミット 2be7d32。作業ブランチ codex/strategy-map-settings-preview。

1920×1080 の実画面では13件成功、失敗0。マウス入力でファイルメニューを開き、設定の適用とキャンセル、地図の拠点選択を確認した。メニューの項目と選択したファイルは、それぞれ項目を選ぶ通知を試験から渡した。

![選んだ拠点の戦場名・ファイル名・小画像](images/2026-12-04_strategy-map-preview.png)

## 6. 気づいたこと

- 既存の「地方」は名前と内部で使う値が共通なので、既存の作品にある center などはそのまま表示される。地方の一覧から選べ、作り手が入力した日本語の地方名も使える。
- 関連して、画面上部に似た優先度のボタンが多く、一目では保存や制作機能を拾いにくい。全体のメニュー整理は #506 に引き継ぐ。
- 作業場所 C:/Users/Saito/AppData/Local/Temp/vahren-510-strategy-project-settings。#574 を取り込んだ本線へ追従済み。

## 7. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-510-strategy-map-settings-preview.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_strategy-map-preview.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/tests/check_strategy_project_inspector.gd（許可：prototypes/09_strategy/tests/check_strategy_project_inspector.gd）
OK  prototypes/09_strategy/tests/editor_blank_project_campaign.gd（許可：prototypes/09_strategy/tests/editor_blank_project_campaign.gd）
OK  prototypes/09_strategy/tests/editor_strategy_map_labels.gd（許可：prototypes/09_strategy/tests/editor_strategy_map_labels.gd）
OK  prototypes/09_strategy/tests/editor_strategy_map_settings_preview.gd（許可：prototypes/09_strategy/tests/editor_strategy_map_settings_preview.gd）
結果：OK 7 件、NG 0 件
~~~
