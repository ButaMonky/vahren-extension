# #1323 灯台を空の作品から組み直す通し試験を、新しい項目UIと今の戦果の数え方に合わせる

- 原因（2つ）：(1) 新テキスト統合後、演出の長さは秒とフレームが並ぶ欄になり、本文・揃え・名前の板の色は専用欄（TextBody・TextAlign・TextNamePlate）になったが、試験は旧［項目］リストを探して止まった。(2) その先で、#1322 と同じ理由（#957 で倒れた元の隊長の部隊が街へ下がる）で東の攻城に負けた。
- 修正（試験だけ。製品コード・データ・合格条件は変更なし）：
  - tests/editor_returning_tide_author_events.gd：長さは先頭の秒の SpinBox、本文・揃え・名前の板の色は専用欄を実際のコントロールで操作。比較条件は外さず、生データ書き換えもしない。
  - tests/editor_returning_tide_authored_endings.gd：#1322 と同じく、主力を core.move で道に沿って桟橋へ集め、満員まで core.hire_troops で補充してから攻める（補助関数 `_next_step` を追加）。
- 試験：editor_returning_tide_authored_endings 成功574、失敗0（変更前は105/1）。空の作品→保存・書き出し→通常プレイ→東西の勝利結末・固有の結末まで通る（headless。xvfb でも同じ）。
- 残し：Windows 実機・描画つきでの確認。
