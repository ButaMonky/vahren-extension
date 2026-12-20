# ISSUE-2444 キー付き通常文字帯の左短縮

- [対象Issue](https://github.com/ButaMonky/vahren-extension/issues/2444#issuecomment-7882363370) / [担当台帳](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7882363542)。起点 `ec8ab6f6`、追加の曲線回帰の基準 `11871f79`。
- 現行の選択済み単独文字帯の左短縮だけ。Xの全キーが元の範囲および短縮後に残り、新しい右終端には触れず、同じ一覧の順で表示され、右端も変わらない場合のみ #2629 の時間欄と絶対キー表示の同期を再利用。キーの相対値、素材、既存の保護とUndo/Redoは変更しない。
- 曲線を調整中／キー選択／別種類／範囲外キー／終端ちょうどのキー／連結・効果等は従来の再構築。右端と左伸長の既存動作は変えない。現用・旧保存は対象外。
- 通常のビューポート入力で左短縮と既存の上限、開始/終了の秒とフレーム、キー一覧からの秒/フレームと移動、設定欄から追加編集、Undo/Redoと隣の帯の不変。範囲外キーと曲線、右端・左伸長を負対照。Windows Compatibilityで次の描画を計測。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_2444_keyed_left_shrink.gd
allow: docs/codex/reports/2026-12-20_ISSUE-2444-keyed-left-shrink.md
```
