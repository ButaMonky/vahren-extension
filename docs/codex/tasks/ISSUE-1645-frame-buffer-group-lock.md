# ISSUE-1645：フレームバッファの既存2設定を編集組の施錠から保護

- 担当 Dot 3、起点 4f5d260d87bf67db61e99ad9b0deaa8e39e2ebf1、枝 dot/1645-frame-buffer-group-lock。[担当範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7803571951)。
- 編集設定の「アルファチャンネルを維持」と「フレームバッファをクリア」の2項目だけ。フレームバッファ自身または同じ編集組の別帯が施錠され、既存の編集可否判定が拒否する場合は無効表示。表示後の施錠でも、既存の編集可否を操作時に再確認してモデルと履歴に書かない。拒否した同じ入力欄は作品の値へ戻す。
- 未施錠の同組、別の組だけが施錠されている場合、通常のフレームバッファは従来どおり変更できる。変更した項目だけ1履歴、Undo/Redoと既存既定値は維持。選択が別帯へ変わった旧入力欄は以前からの拒否を維持する。
- これはEditorの設定操作の保護であり、グループ制御オブジェクトの計算、フレームバッファの合成・ガイド、アルファの描画やゲーム、他設定の変更ではない。既存の編集可否だけを再利用する。

## 受け入れ
- 正式な同一試験で、同組の未施錠／施錠、別の施錠帯、入力欄が既に開いた後の同組の施錠を比較する。実Editorの2つのチェックとモデル、履歴、同じ停止位置、Undo/Redoを確認。
- Windowsの物理入力と画素、AviUtl2の実物との同一性はこの論理試験で合格としない。

```scope
allow: docs/codex/tasks/ISSUE-1645-frame-buffer-group-lock.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_frame_source.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_frame_buffer_group_lock.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1645-frame-buffer-group-lock.md
```
