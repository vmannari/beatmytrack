extends RefCounted

static func valid(url: String) -> bool:
	var loopback := url.begins_with("http://127.0.0.1:") or url.begins_with("http://localhost:")
	return (url.begins_with("https://") or loopback) and "@" not in url and "?" not in url and "#" not in url and "\n" not in url and "\r" not in url
