# ISSUE-1499 配布後に破損したGIFのコマを修復する受入

担当 Codex。起点 `e2ceffe2`、枝 `codex/1499-repair-imported-gif-frame`。関連 #1137、#668、#1160、#1480、#1487、#228。

- 既存の素材ドロップ試験で配布したGIFから2コマ目のPNGだけを破損させる。
- 通常読込が拒み、作者画面の作品検査が該当コマを指すことを確認する。既存の修復画面を使い、コマだけを差し替える。
- 再検査、別名保存、再配布後の厳格読込を確認する。旧配布版と差し替え元を外し、章の再生で修復したコマと動画の音声が使えることを確かめる。

```scope
allow: prototypes/09_strategy/tests/editor_cutscene_media_drop.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1499-repair-imported-gif-frame.md
```
