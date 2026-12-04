# 演出から立ち絵の動きを別名で編集する

対象 #538（#488 の後続）。起点 `2875580c9c15933067bd3b9307b9cc7f316ff80d`。

## 操作と保存

1. 演出で動き（JSON）を使う「立ち絵」の帯を選ぶ。「素材と時間」で、帯の中に再生位置を置いて「現在の姿勢をボーン編集…」を押す。
2. 「ボーン・動き」が、帯がその時刻に使うクリップ・向き・表情・口の形で開く。クリップのキーがあればそのキーから数え、繰り返す動きは周回した後の時刻を開く。
3. 「別名保存して戻る…」を押し、新しいファイル名を指定する。元の立ち絵の動きと同名の既存文書は上書きできない。選んだ帯の素材が差し替わり、元の再生時刻と選択に戻る。帯のキー・残像や同じ動きを使う別の帯はそのまま。元に戻す／やり直すは演出側で各1回で操作できる。

画像は通常のボーン編集と同じ相対参照で保存する。移動には戦略作品の同梱書き出しを使用する。動きを閉じて戻るときは未保存の変更だけ確認する。画面の入口は動き付きの立ち絵（JSON）に設けた。

## 確認

| 試験 | 結果 |
| --- | --- |
| 専用の再現。機能実装前 | 2成功・1失敗。「現在の姿勢をボーン編集…」がなく入口で停止 |
| `editor_cutscene_motion_copy.gd`。ヘッドレス | 29成功・0失敗 |
| 同専用試験。Windows、Godot 4.7.2、1920×1080、互換モード | 31成功・0失敗。ウィンドウ内のクリックで槍の途中から入り、同じ時刻で選択した槍だけの画素が変わることを比較 |
| `editor_motion_clip_reuse.gd`。実画面 | 41成功・0失敗 |
| `editor_cutscene_motion_trails.gd`。実画面 | 29成功・0失敗 |

歩きを折り返した現地0.16秒、槍突きの現地0.33秒、奥向き、編集取消、2種類の既存ファイルの上書き防止、回復操作と新しい動きの再読込を確認した。別のフォルダーに作品を移し、元の素材の場所を外してから、戦略イベント再生で編集した槍と元の槍の両方を照合した。戦闘の処理とデータ形式は変更なし。物理マウスポインターやユーザーの既存セーブは使用しなかった。

再実行は Godot で `--path prototypes/09_strategy --resolution 1920x1080 --script res://tests/editor_cutscene_motion_copy.gd`。環境変数 `VAHREN_SCENE_MOTION_CAPTURE` にPNGの出力先を指定すると、編集ウィンドウとその下に元の演出タイムラインが見える画面を保存する。今回の画像とログは `%TEMP%/vahren-538-suite-dec04/`。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-04_cutscene-motion-copy.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_motion_copy.gd（許可：prototypes/09_strategy/tests/editor_cutscene_motion_copy.gd）
結果：OK 4 件、NG 0 件
```
