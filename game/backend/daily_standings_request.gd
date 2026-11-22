extends RefCounted
## Refresh a changed vehicle contract once within the initiating view's request.

static func read(client: Node, path: String, owner: int, current: Callable) -> Dictionary:
	var response := await _request(client,path,owner)
	if reason(response) != "DAILY_LIMITS_CONTRACT_CHANGED" or not current.is_valid() or not current.call():
		return response
	# Both standings routes share the same day/version/vehicle contract.
	var query := path.get_slice("?",1).get_slice("&limit=",0)
	var limits := await _request(client,"/track-of-the-day/limits?"+query,owner)
	if not current.is_valid() or not current.call(): return response
	if not limits.get("ok",false): return limits
	return await _request(client,path,owner)

static func reason(response: Dictionary) -> String:
	if int(response.get("status",0)) != 409: return ""
	var data: Variant = response.get("data")
	return str(data.get("detail",response.get("error",""))) if data is Dictionary else str(response.get("error",""))

static func _request(client: Node, path: String, owner: int) -> Dictionary:
	if client.signed_in(): return await client.request_api(path,HTTPClient.METHOD_GET,{},"",true)
	return await client.request_public(path,owner)
