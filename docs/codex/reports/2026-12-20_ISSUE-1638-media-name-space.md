# #1638/#2506 素材一覧の半角空白検索

起点 `4a7153a50ffbc82dd3e64a96a1659f0f21d9c52b`。[#1638再確認](https://github.com/ButaMonky/vahren-extension/issues/1638#issuecomment-7883774623)／[#228範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7883774994)。既存Draftの範囲、半角Spaceのみ。旧Draftは構文・未公開 `ItemList.get_current()` で読み込めないため、明示boolと単一選択の公開APIを使う候補に訂正しました。

Windows Godot 4.7.2 AMD/OpenGL、入力デスクトップ不変、Dummy音声、同名風の合成PNGを実作者素材枠から選択。起点は『Red→半角Space→F→Enter』で `RedFox.png` を誤配置（Exit1、診断なし）。候補は `Red Fox.png` だけを配置（Exit0、診断なし）。全角文字を既存経路で入力すると双方 `Red　Fox.png`、作品と履歴は変わらない。半角なし、単独・期限切れ・該当なし・クリック後の半角Space、通常Enter、他枠、時刻、既存帯とUndo1回を維持しました。

既存の作者アドレス試験（送信4件と通常移動・戻り）とブックマーク試験（空の左メニュー2回、追加、開き直し、右メニュー削除）も無変更で実行し、両方Exit0・診断なし。物理入力・IME・AviUtl2・現用版は対象外。
