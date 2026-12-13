# #1645 レイヤー編集の横バー位置とフレーム表示
#1563 第1段階。wave1226、codex/1645-cursor-bar、起点 83407957、仕様 0b60211f。公開関数追加なし。

## 実機との対応
AviUtl2 2.1.21a の [比較02](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7674351401)・[03](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7674357437)・[04](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7674404098) および実機画像と style.conf の FrameCursor / FrameCursorWide を参照。
空白、時間目盛、横倍率の右クリックから「オプション」を開く。「スクロールバーを上側に表示」で倍率と横バーが目盛りの上に移り、再度選ぶと下に戻る。縦バーは右に残る。「カーソルをフレーム範囲で表示」は初期ON。拡大時に1コマを示し、OFFでは1px。
開発版の空き行で5px幅の赤線は #843838、罫線は #909090。実機の広幅の色と交点色に一致。実機と同一倍率での全画面差分、上バー高さ（現行18px、実機の移動量は約13px）、作者の使用感確認は残る。

![横バーを上にした開発画面](images/issue-1645-cursor-bar.png)

## 検証
Godot 4.7.2、隔離デスクトップ、Dummy音声。editor_issue_1645_ 以下の4試験で125件成功、失敗0。
- cursor_bar 24件。1920×1080、1366×768。実描画、縦7pxスクロール、上下復帰、倍率、履歴、再生位置、作品の保持。初回の試験で基準秒数に画素数を指定した誤りを修正して再実行。
- ruler_menu 28件、timeline_scale 43件、blank_menu 30件。
- 独立レビューでコマ途中と場面末尾での範囲ずれを指摘。既存のフレーム番号計算に統一し、コマ途中の描画を試験に追加。再レビュー指摘なし。

設定永続化、空き行の暗転、クリック時のレイヤー選択やフォーカスは別作業。範囲検査とCI結果は #1645 に追記。
