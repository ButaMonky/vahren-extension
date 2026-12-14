# #2045 独立シーンから参照中のイベントと保存先を守る

[再現と合格条件](https://github.com/ButaMonky/vahren-extension/issues/2045) ・ [担当と作者承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7692279740) ・ 関連 #1635 / #1563

2026-12-14 17:25 JST、作者が本仕様書1枚の新規追加と限定修正・試験・PR提出を明示承認。担当 Dot、起点 `prototypes-02-09` の `0ba89baca6ca0857381e16acfbb92393318811c1`、枝 `dot/2045-editor-scene-refs`。保護文書の例外は本書の追加のみ。既存仕様・合格試験は変更しない。取り込みは対象外。

## 再現と修正範囲

Root に帯がなく、独立シーン B の帯だけが別イベント X の演出を参照する作品で、X を削除でき、欠損参照が通常の作品として保存される。演出参照の検査に限り、独立シーン（`editor_scenes`、埋め込み内の一覧も含む）とその中の埋め込みも参照元として調べる。独立シーンは参照先の索引に加えず、一覧と埋め込みの深さは既存の入力検査と同じ上限で別々に数える。参照候補・再生・保存形式・公開入出力・他の画面は変更しない。

## 合格条件と確認

1. 独立シーンの直接参照と埋め込み内の参照の両方で、参照元を示して X の削除を確認窓の前に拒否する。確認中に参照が増えた場合も確定時に拒否する。帯やイベントを勝手に外さない。
2. 通常の Root 帯の保護、無関係なイベントの削除、削除するイベント内で一緒に消える参照だけの場合の削除を維持する。
3. 欠損参照は作品検査と通常保存・別名保存で参照元と理由を示す。独立シーン内の欠損には、同じ帯IDの Root を誤って選択する修復リンクを付けない。書き込む前に拒否し、既存の正常ファイルは不変、新しいファイルは作らない。正常な独立シーンの保存・再読込・参照解決、修復のための編集読込と下書きを維持する。
4. Windows の独立コピーで合成作品を使い、Godot 4.7.2 の画面なし・無音で専用試験の修正前後、変更スクリプトの構文検査と既存の参照回帰試験を確認する。画面描画・OS入力・AviUtl2 実機との一致は判定しない。
5. 本書を独立レビューし単独で先行登録してから実装する。全差分の `tools/check_scope.py` で本書が常時保護として NG になる理由と追加1枚の個別照合を記録する。仕様登録コミットを基準にした後続差分は NG 0、全差分の `git diff --check` と独立レビューを確認し、報告書と #228 に結果を残す。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_composition.gd
allow: prototypes/09_strategy/tests/check_issue_2045_editor_scene_refs.gd
allow: prototypes/09_strategy/tests/check_issue_2045_editor_scene_refs.gd.uid
allow: docs/codex/reports/2026-12-14_ISSUE-2045-editor-scene-refs.md
deny: prototypes/09_strategy/tests/acceptance/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```
