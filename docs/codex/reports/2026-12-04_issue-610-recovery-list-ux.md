# #610 復元できる作業の窓

- 担当：Claude
- 起点：43cc093
- ブランチ：claude/recovery-list-ux

## 変えたこと
- 自動保存の記録（.meta）に、地図の名前・元のファイルの場所・大きさを JSON で残す（古い名前だけの記録も読める）。
- 一覧の各行に「名前　元：valley.json（または「まだ保存していない地図」）　16×12 マス　日時」と、元のファイルより新しい自動保存には「保存した版より新しい」を出す。ツールチップに元のファイルの場所。
- 縮小絵は、高さを低い所から高い所までの緑の濃淡に広げる。平らな地図でも真っ黒にならない（新しい自動保存から）。一覧を広げ、絵の大きさをそろえた。
- 「捨てる」を「捨てる…」にし、確認の窓を出す。
- 「後で」か×で閉じると次に開いたときにもう一度聞く、と窓に書いた（今までどおりの動き）。

## 残り（#610 は開いたまま）
- 「別名で開く」、同じ地図の古い自動保存をまとめる・まとめて捨てる。

## 変えたファイル
- prototypes/09_strategy/scripts/editor/autosave.gd
- prototypes/09_strategy/tests/editor_recovery_list_ux.gd（新規）

## 試験（Linux）
- editor_recovery_list_ux 10/0（新規）
- editor_autosave 6/0、editor_motion_timeline_navigation 38/0
- editor_large_map は画面なしで結果の行が出ないまま終わった（起点での結果は未確認）。

## 未確認
- Windows 実機での見た目。
