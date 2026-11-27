class_name GameFonts
extends RefCounted
## Bundled script coverage; original Latin typography keeps its existing faces.
const JAPANESE_PATH := "res://assets/fonts/multilingual/notosansjp/NotoSansJP[wght].ttf"
const KOREAN_PATH := "res://assets/fonts/multilingual/notosanskr/NotoSansKR[wght].ttf"
const GOOGLE_PATH := "res://assets/fonts/multilingual/googlesans/GoogleSans[GRAD,opsz,wght].ttf"
const LATIN_PATHS := ["res://assets/fonts/Barlow-Regular.ttf","res://assets/fonts/BarlowCondensed-SemiBold.ttf","res://assets/fonts/libre_baskerville/LibreBaskerville.ttf","res://assets/fonts/libre_baskerville/LibreBaskerville-Italic.ttf",GOOGLE_PATH]
static var JAPANESE: FontFile:
	get: return _font(JAPANESE_PATH)
static var KOREAN: FontFile:
	get: return _font(KOREAN_PATH)
static var GOOGLE: FontFile:
	get: return _font(GOOGLE_PATH)
static var LATIN: Array[Font]:
	get:
		if LATIN.is_empty():
			for path: String in LATIN_PATHS: LATIN.append(_font(path))
		return LATIN
static var _fonts: Dictionary = {}
static var _script: String = ""
static var _variations: Dictionary = {}

static func cache_font(path: String, font: FontFile) -> void:
	_fonts[path] = font

static func _font(path: String) -> FontFile:
	if not _fonts.has(path):
		_fonts[path] = load(path)
	return _fonts[path]

static func face(base: Font, weight: int) -> FontVariation:
	var key: String = str(base.get_instance_id())+":"+str(weight)
	if not _variations.has(key):
		var result := FontVariation.new()
		result.base_font = base
		result.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):float(weight)}
		_variations[key] = result
	return _variations[key]

static func configure(locale: String) -> void:
	var script: String = "ko" if locale.begins_with("ko") else "ja"
	if _script == script: return
	_script = script
	for index: int in LATIN.size():
		var weight: int = 600 if index == 1 else 400
		var japanese: Font = face(JAPANESE,weight)
		var korean: Font = face(KOREAN,weight)
		var fallback: Array[Font] = []
		fallback.assign([korean,japanese] if script == "ko" else [japanese,korean])
		LATIN[index].fallbacks = fallback
	# Editor callouts and touch symbols also use the engine's default font.
	ThemeDB.fallback_font.fallbacks = LATIN[0].fallbacks
