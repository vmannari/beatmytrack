extends Node
## Owns HTTP nodes, routing, cancellation and bounded connection-node reuse.
const MAX_RESPONSE_BYTES: int = 8388608
var _idle_requests: Array[HTTPRequest] = []
var _public_reads: Array[HTTPRequest] = []
var _telemetry_requests: Array[HTTPRequest] = []
var _run_wait_requests: Array[HTTPRequest] = []
var cache: Dictionary = {}
var routing: RefCounted = preload("res://backend/ipv4_fallback.gd").new()

func _take_request() -> HTTPRequest:
	var request: HTTPRequest
	if _idle_requests.is_empty():
		request = HTTPRequest.new()
		add_child(request)
	else: request = _idle_requests.pop_back()
	request.set_meta("cancelled",false)
	request.set_meta("owner_id",0)
	request.set_tls_options(TLSOptions.client())
	return request

func _release_request(request: HTTPRequest) -> void:
	if not is_instance_valid(request): return
	# Reuse bounded nodes after their completion callback has unwound. HTTPRequest
	# owns its own connection lifecycle; this saves nodes, not TLS handshakes.
	if _idle_requests.size() < 4: _idle_requests.append(request)
	else: request.queue_free()

func cancel_public_reads(owner_id: int) -> void:
	for request: HTTPRequest in _public_reads.duplicate():
		if is_instance_valid(request) and int(request.get_meta("owner_id",0)) == owner_id:
			request.cancel_request()
			request.set_meta("cancelled",true)
			request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED,0,PackedStringArray(),PackedByteArray())

func cancel_telemetry() -> void:
	for request: HTTPRequest in _telemetry_requests.duplicate():
		if not is_instance_valid(request): continue
		request.cancel_request()
		request.set_meta("cancelled",true)
		request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED,0,PackedStringArray(),PackedByteArray())

func cancel_run_waits() -> void:
	for request: HTTPRequest in _run_wait_requests.duplicate():
		if is_instance_valid(request):
			request.cancel_request()
			request.set_meta("cancelled",true)
			request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED,0,PackedStringArray(),PackedByteArray())

func exchange(origin: String, path: String, method: HTTPClient.Method, headers: PackedStringArray, body: PackedByteArray, owner_id: int, metrics: Dictionary, current: Callable, same_origin: Callable, failure: Callable) -> Dictionary:
	var request: HTTPRequest = _take_request()
	request.use_threads = true
	var run_wait: bool = path.begins_with("/runs/") and path.get_slice("?",0).ends_with("/wait")
	request.timeout = 5.0 if run_wait else 10.0 if path == "/telemetry/batches" else 2.0 if "/ghosts/" in path else 30.0
	request.body_size_limit = 16384 if path == "/telemetry/batches" else MAX_RESPONSE_BYTES
	if owner_id < 0:
		request.timeout = 3.0
		request.body_size_limit = 65536
	request.max_redirects = 0 # Never forward credentials to a redirect target.
	var profile_start: int = Time.get_ticks_usec()
	if owner_id != 0 and (method == HTTPClient.METHOD_GET or path.begins_with("/discovery/") or owner_id < 0):
		request.set_meta("owner_id",owner_id)
		_public_reads.append(request)
	if path == "/telemetry/batches": _telemetry_requests.append(request)
	if run_wait: _run_wait_requests.append(request)
	var route: Dictionary = await routing.route(origin, get_tree())
	var stale: bool = not current.call()
	if bool(request.get_meta("cancelled",false)) or stale:
		_public_reads.erase(request)
		_telemetry_requests.erase(request)
		_run_wait_requests.erase(request)
		_release_request.call_deferred(request)
		return {"failure":failure.call("CANCELLED" if not stale else "ACCOUNT_CHANGED")}
	var request_origin: String = origin
	if not route.is_empty():
		request_origin = route.url
		# The IP selects routing only: SNI/certificate identity and Host stay original.
		request.set_tls_options(TLSOptions.client(null, route.host))
		headers.append("Host: " + str(route.authority))
	var start: Error = request.request_raw(request_origin+"/v1"+path,headers,method,body)
	if start != OK:
		_public_reads.erase(request)
		_telemetry_requests.erase(request)
		_run_wait_requests.erase(request)
		_release_request.call_deferred(request)
		var failed: Dictionary = failure.call("REQUEST_START_FAILED")
		failed.not_delivered = true
		return {"failure":failed}
	var completed: Array = await request.request_completed
	var http_us: int = Time.get_ticks_usec()-profile_start
	if metrics.collect:
		metrics.http_ms = clampi((Time.get_ticks_usec()-profile_start)/1000,0,preload("res://backend/network_health.gd").MAX_MS)
		# HTTPRequest's counter is before automatic gzip/deflate decompression.
		metrics.response_body_bytes = request.get_downloaded_bytes()
	metrics.request_id = preload("res://backend/network_health.gd").request_id(completed[2])
	metrics.http_status = int(completed[1])
	_public_reads.erase(request)
	_telemetry_requests.erase(request)
	_run_wait_requests.erase(request)
	var cancelled: bool = bool(request.get_meta("cancelled",false))
	_release_request.call_deferred(request)
	if cancelled or not same_origin.call(): return {"failure":failure.call("CANCELLED")}
	return {"completed":completed,"http_us":http_us}
