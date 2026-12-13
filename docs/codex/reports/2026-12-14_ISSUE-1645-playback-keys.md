# #1645 再生・停止と再生・一時停止を別々に割り当てる

[Dot報告](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7678745292)。従来は1行の主キーが一時停止、予備が停止という異なる操作だった。[実機の再生メニュー比較](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7676185520)に従い、設定行を分けた。既定は停止がSpace、一時停止がCtrl+Space。既存のクリック待ち処理は変更しない。

Windows Godot 4.7.2隔離窓、無音。設定保存・再読込後、1.0秒から0.5秒進めて同じキーを押す。停止のF5とF6はいずれも1.0秒、一時停止のF7とF8はいずれも1.5秒。旧キーの解除も確認。キー設定71、クリック停止100、操作帯43、計214件成功。独立レビュー指摘なし。AviUtl2での物理キー押下・外観の細部比較は未了。

![設定画面の再生2行](images/issue-1645-playback-keys.png)
