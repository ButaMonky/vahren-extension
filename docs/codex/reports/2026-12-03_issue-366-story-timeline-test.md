# Issue #366　演出の既存タイムライン試験

## 1. まとめ

| 確認 | 試験の変更 |
| --- | --- |
| 立ち絵の項目 | `x`、`y`、`scale`、`opacity`、`rotation`、`clip`、`expression`、`mouth`、`facing`、`silhouette` を表示順に照合する |
| キーの選択 | 見出しの高さ `Timeline.HEADER` と行の高さ `Timeline.ROW` から、位置Xの行の中央をクリックする |

「口」と「シルエット」の追加後も試験の期待件数が8のままだった。目印用の帯が加わった後の見出しは50pxで、試験の旧座標39pxは見出し内に入っていた。

## 2. 変更と確認

変更は `prototypes/09_strategy/tests/check_story_timeline_views.gd` とこの報告書。範囲検査はOK 2件、NG 0件。

| Godot 4.7.2 で検証した製品コード | 旧試験 | 修正した試験 |
| --- | ---: | ---: |
| 基点 `4de2e07e1fee184e0cc08902adec859f43fcc336` | 9成功・2失敗 | 11成功・0失敗 |
| Issue #250 候補 `54f3d57b5fdc1a60add6f73b445392f76a788776` | 9成功・2失敗 | 11成功・0失敗 |

#250 担当の変更前の対照 `e315737` も9成功・2失敗だった。別のユーザーデータ領域を使い、基点と #250 候補に同じ旧試験と修正版を渡した。候補の演出エディターとキー編集スクリプトは、改行をそろえたファイルのハッシュをコミットと照合した。

旧試験で失敗したのは「立ち絵の全項目を独立した列で表示」と「項目のタイムラインでキーを選べる」の2項目。ドラッグ、コマ表、重複防止、保存と再読込を含む残りの検査は従来どおり実行した。

## 3. 再確認と作業場所

- Godot 4.7.2 で `--headless --path prototypes/09_strategy --script res://tests/check_story_timeline_views.gd` を実行する。
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-summon-skill-particles-dec03`
- 作業のコミット `c32f66e`
