# #1645 フレームバッファ：前段の透過画像を使うエディター下見
- [作者承認と担当登録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7793863059)。2026-12-17 JST、Dot 6。
- 起点 `44f7033f10638d52c7948a54635821f9a7cdae4f`、枝 `dot/1645-frame-buffer-composite`。
- 既存の #1645 段メニュー・設定データは変更しない。フリー順・通常描画・同時に有効なフレームバッファ1帯の編集面と再生面だけを扱う。前段の写真・立ち絵・通常図形を透明な子画面に一度取り込み、後段は取り込まず元の順で描く。子画面の色とアルファを保ち、フレームバッファの位置・不透明度は親への出力で適用する。拡大回転や他効果・マスク・複合／入れ子は別。音声、時計、保存、共有ファイル形式、ゲーム本編・書き出し・集計用の複製面は変更しない。
- アルファ維持オン：クリアOFFは前段を表示したまま取り込み結果を重ね、ONは取り込んだ前段を元位置で描かない。 元位置に見える物の既存の操作枠と選択を保ち、コピー自体を別の帯として選ばない。OFFの場合の空白色・アルファ値は、この範囲で決めない。AviUtl2 2.1.21aに設定と説明はあるが、実機の色・既定・比較図形をこの試験で証明しない。範囲外の画面は、フレームバッファがない場合と同じ既存描画に戻す。
- 既存の描画先・premultiplied合成を流用する。1面を再利用し、前段が同じときは移動・クリア変更だけで元を再描画しない。開始、サイズ変更、時刻移動、終了で古い画面を残さない。毎コマCPU読み戻し、新規依存、新シェーダーは不要。
- 受け入れ：既存メニューから有効帯を追加し、既知の前半透明図形・後段と実際の順序を作る。純Sample旧の対照2と対象1、同じ編集／再生／透過画面2寸法のREDを同一fixtureでGREENにする。画素を読まない性能確認を分け、既存HUD／標準描画／合成の回帰と終了後の描画先を確かめる。実際に動かなかった環境と合格を混同しない。正式scopeと独立レビュー後にDraft提出。

```scope
allow: docs/codex/tasks/ISSUE-1645-frame-buffer-composite.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_frame_buffer_composite.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1645-frame-buffer-composite.md
```
