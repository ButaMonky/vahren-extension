# #852 拠点の「地方」が何か分からない

## 今の状態
地方の欄にはもう「選ぶ ▾」（ほかの拠点の地方を、拠点の数つきで選ぶ）があった（#510）。足りなかったのは「何に使うか」と「どこにどの地方があるか」。

## 決めたこと（おすすめで進めた）
- 地方の欄の下に説明：**同じ地方の拠点は毎月の天気が同じになる**（天気は戦闘の天気のマップギミックにも効く）。center・north・east・south・west は、ゲームの画面では中央・北・東・南・西と出ることも書いた。
  - 調べた結果、今のコードで地方を使っているのは天気だけ（`core.gd` の weather）。季節の地図は地方ごとではないので書いていない。
- **「地図で地方を色分けする」** の切り替え：拠点のまわりを地方ごとの色で薄く塗る。色は地方の名前から決まる（同じ名前はいつも同じ色）。

選ばなかった案：地方を「名前つきの一覧」として作品のデータに別に持つ案は、データの形を変える（拠点の文字の地方との移し替えが要る）ので、今回は見送り。今の「打てば新しい地方ができる」はそのまま。

## 変えたファイル
- `scripts/strategy/strategy_map_editor.gd`
- `tests/editor_strategy_map_labels.gd`（4項目を追加）

## 試験
editor_strategy_map_labels 16/0、editor_strategy_* の残り（background_choice 35/0、map_history 19/0、map_settings_preview 44/0 ほか）、check_authored_scenario_roundtrip 54/0、check_portable_scenario 27/0 ほか。
editor_strategy_author_menus 12/10 は本線でも同じ。check_returning_tide_campaign 60/2（戦闘の勝敗）は今回の画面の変更とは関係しない。
