# 作業報告：#1643 非リンク曲線の制御点上限

- 仕様書：`docs/codex/tasks/ISSUE-1643-curve-point-cap.md`
- 起点：`c30355e857a5a1b4e894b3a08e237ec18d024411`。独立枝 `dot/1643-unlinked-curve-cap`。仕様登録 `7072a307`。
- [担当と承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7761746789)・[元の再現](https://github.com/ButaMonky/vahren-extension/issues/1643#issuecomment-7760752927)。

## 結果

非リンクの曲線だけ、既存の256点上限をメニュー表示と共通の追加実行入口で使用した。255→256は既存どおり。満杯時は他の操作を確定する前に拒否し、古い同一帯・同一軸のメニューからの操作も再判定。既存の点、取っ手、選択、時刻、保留操作、未保存状態、Undo/Redoを保つ。読み込み・保存形式・リンクON側の処理は変更していない。

## 検証

- 公式 Godot 4.7.2 / Linux headless（Dummy）。同一専用試験は修正前9成功・3失敗（exit 1）、修正後12成功・0失敗（exit 0）。実グラフ相当の合成ダブルクリック、現メニュー無効、古いコールバック、削除後の再追加、256点の厳格保存再読込、257点入力拒否、通常のリンク追加を検査。
- 製品2ファイル・専用試験の構文検査はすべてexit 0。製品差分の独立査読で必須修正なし。Windows の独立コピー（同じ Godot 4.7.2、ヘッドレス／Dummy）でも候補ファイルの Git blob を照合し、同一試験が12成功・0失敗、exit 0。Windows・Linuxとも AudioNative 未ロードの既知診断があるが、この無音試験対象は通過。署名、正式な範囲、変更ファイル数は提出前に検査する。
- [リンクONで保存が止まる別件](https://github.com/ButaMonky/vahren-extension/issues/1643#issuecomment-7761428950)は範囲外。Windowsの物理マウスとAviUtl2の動作はこの修正の合格条件には含まれない。
