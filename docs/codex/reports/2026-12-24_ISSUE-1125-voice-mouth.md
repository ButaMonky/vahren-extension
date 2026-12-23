# #1125 声の大きさから口のキーを打つ

仕様：`docs/codex/tasks/CUTSCENE-DECIDED-2026-12-24.md` の「4. #1125」。

## 変えた物
- 新規 `scripts/strategy/cutscene_lip_sync.gd`（計算と窓）
- `scripts/strategy/cutscene_editor.gd`（読み込みとボタンの2行）
- 新規 `tests/check_cutscene_lip_sync.gd`、`tests/editor_cutscene_lip_sync.gd`

## 試験
- 新しい試験：計算 成功12・失敗0、画面 成功19・失敗0。
- 既存：check_cutscene_face_keys 7/0、editor_cutscene_face_keys 31/0、editor_cutscene_mouths 44/0、editor_cutscene_mouth_fallback 9/0、editor_cutscene_waveform 25/0、check_portrait_expression_axes 26/0、check_portrait_expression 10/0、editor_named_portrait_expressions 36/0、editor_issue_1444_text_voice_repair 32/0（成功/失敗）。
- editor_composite_outline 14/0。
- editor_issue_1563_expressions：成功95・失敗6。cutscene_editor.gd を変更前に戻しても同じ結果。
- `tools/run_tests.ps1` は PowerShell が無いため未実施。画面の画像は付けていない。

## 仕様に書かれていない所で決めたこと・残り
- 音声の帯には再生速度の設定が無い。速度のある「動画の音」も声の一覧に入れた。
- 音声の帯や動画の音の繰り返し再生には合わせない（1周目だけ）。
- 時間制御の帯には合わせない。
- 声の前半が無音で、直前の口が開いた形のときは、声の始まりに閉じたキーを1つ足す。
- クリック待ちには、目印と本文の `<p>` の両方を数える。閉じるキーは待ちの1刻み前。

レビュー対応：キーを帯の中に収める。声の出だしと同じ時刻のクリック待ちは理由を出す。声の終わりちょうどの次の台詞のキーは残す。計算の試験15/0、画面19/0。
制限：台詞が文字送りなしで末尾に <p> を持つと、出だしで待ちになるため口を打てない（仕様の「待ちの直前で閉じる」による）。「動画の音」を声の一覧に足している（仕様の一覧より1種類多い）。
