# 再生操作の記号。白い原図を一度だけ描画し、無効時は呼び出し側で着色する。
extends RefCounted

const SHAPES := {
	"☷": '<path d="M6 8H6.2 M6 14H6.2 M6 20H6.2" stroke="white" stroke-width="3" stroke-linecap="round"/><path d="M10 8H19 M10 14H19 M10 20H19" stroke="white" stroke-width="2.6"/>',
	"▶": '<path d="M8.35 5.5L21.4 14 8.35 22.5Z"/>',
	"■": '<rect x="7" y="7" width="14" height="14"/>',
	"Ⅰ▶": '<path d="M5.55 5.3H8.45V22.7H5.55Z M11.2 5.3L22.35 14 11.2 22.5Z"/>',
	"≫": '<path d="M7 7L14 14 7 21 M14 7L21 14 14 21" fill="none" stroke="white" stroke-width="2.7" stroke-linecap="round" stroke-linejoin="round"/>',
	"▶Ⅰ": '<path d="M12 5.5L21 14 12 22.5Z"/><path d="M5.5 14H15 M21.75 6.5V21.5" stroke="white" stroke-width="2.7" stroke-linecap="round"/>',
	"♪": '<path d="M3 11.5H6.5L12 8.5V19.5L6.5 16.5H3Z"/><path d="M13 11Q16 14 13 17 M14.7 9.5Q18.5 14 15 18.5" stroke="white" fill="none" stroke-width="1.3"/>',
	"⊕": '<g stroke="white" fill="none"><circle cx="10.2" cy="12.1" r="5.1" stroke-width="1.8"/><path d="M14 16L18 20.5" stroke-width="2.2" stroke-linecap="round"/><path d="M7.25 12H13.25 M10.25 9V15" stroke-width="1.45"/></g>',
}
const MIRROR := {"◀Ⅰ":"Ⅰ▶", "≪":"≫", "Ⅰ◀":"▶Ⅰ"}
static var _cache := {}


static func texture(symbol: String) -> Texture2D:
	if not _cache.has(symbol):
		var shape: String = SHAPES[MIRROR.get(symbol, symbol)]
		if MIRROR.has(symbol):
			shape = '<g transform="translate(28 0) scale(-1 1)">%s</g>' % shape
		var image := Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" fill="white">%s</svg>'
		image.load_svg_from_string(svg % shape, 4.0)
		image.resize(28, 28, Image.INTERPOLATE_TRILINEAR)
		image.fix_alpha_edges()
		_cache[symbol] = ImageTexture.create_from_image(image)
	return _cache[symbol]
