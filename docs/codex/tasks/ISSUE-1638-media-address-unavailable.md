# ISSUE-1638 素材枠のアドレス欄に失敗理由を表示

- [対象 #1638](https://github.com/ButaMonky/vahren-extension/issues/1638#issuecomment-7882611059) / [担当台帳 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7882611190) / [先行範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7858897404) / [既存 Draft #2504](https://github.com/ButaMonky/vahren-extension/pull/2504)。起点 `0a83c661`、既存修正 `676b6690`。
- 素材枠のアドレス欄で Enter し、指定したフォルダーを開けなかった場合だけ、同じ枠の既存の非モーダル案内で「指定のフォルダーを開けません」と通知する。入力欄は従来どおり現在の場所に戻る。
- 戻る／進むの文言と復旧、正しい入力、元の行選択・一覧・履歴・別枠・作品・時刻を維持。同じ通知を再利用し、正常移動で消す。ファイル一覧の文字検索、ブックマーク、素材読み込み、保存、ゲーム画面は対象外。
- 作者用の通常枠を使う既存専用回帰で、失敗入力を2回、正常入力、履歴先の欠落と復元を比較する。物理入力と合成入力を区別する。

## 許可パス

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_explorer_panel.gd
allow: prototypes/09_strategy/tests/acceptance/author_media_address_unavailable.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1638-media-address-unavailable.md
```
