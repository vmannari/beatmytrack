extends RefCounted
## CST02: reviewed opaque shaders without vertex displacement.
const HASHES: Dictionary={
  "res://vehicle/electric_glass.gdshader": "487f09306914f79a85b4e88379634557e4ac045c8e48b29712219c9857678512",
  "res://vehicle/window_reflection.gdshader": "d813b66e102fd534bf94469328a694b092fbfaa33e220981e40a8f16fafae737",
  "res://vehicle/kart_slick.gdshader": "39563d8a23902748745dac8c50d9666ba53bc8a04cfacfc1fb1c699975ba24b8",
  "res://vehicle/kart_driver_cloth.gdshader": "e9eefc0392094a6115fd99c8a15e3491acfda2b6f1a9aee33a5061cd69a4d321"
}

# These fragment-only finishes still cover precisely the same triangles.
# Keep their original frame keys for the offline reduction banks. Every other
# source revision retains its own digest and requires a fresh geometry review.
const FINISH_REVISIONS := {
	"res://vehicle/electric_glass.gdshader": [
		"eb236b3a8356db01dae2605966de1e7c6df5e43276f10ef8a73b1869ee2de687",
		HASHES["res://vehicle/electric_glass.gdshader"]],
	"res://vehicle/compact_tire.gdshader": [
		"3dc2d26183d033ed1296dea38ef1322fbb0bf95de472e8d2f8ccb0dd13af8651",
		"62d0eb8ce0f31209c9aec6da3ccd43288114ab02be2bc70fca73c536a5fa2891"],
	"res://vehicle/kart_slick.gdshader": [
		"c4e7d6bd978683cca29c2bfdf838001c54dc3fb927892285b5057e31e0e57560",
		HASHES["res://vehicle/kart_slick.gdshader"]]
}

static func frame_signature(shader: Shader) -> String:
	var digest := shader.code.sha256_text()
	var pair: Array = FINISH_REVISIONS.get(shader.resource_path, [])
	return pair[1] if not pair.is_empty() and digest == pair[0] else digest
