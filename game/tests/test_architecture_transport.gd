extends SceneTree
const Transport = preload("res://backend/http_transport.gd")
var checks: int = 0
var failures: int = 0
var pending: Dictionary = {}
func _initialize() -> void: run.call_deferred()
func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; printerr("FAIL: ",label)
static func failure(code: String) -> Dictionary: return {"ok":false,"error":code}
func send(transport: Node, path: String, owner: int = 0, current: bool = true) -> Dictionary:
	return await transport.exchange(OS.get_environment("BMT_ARCHITECTURE_URL"),path,HTTPClient.METHOD_GET,PackedStringArray(),PackedByteArray(),owner,{"collect":false},func() -> bool: return current,func() -> bool: return true,failure)
func delayed(transport: Node) -> void:
	pending.response = await send(transport,"/slow",17)
	pending.done = true
func run() -> void:
	var transport := Transport.new()
	root.add_child(transport)
	for _i: int in range(8):
		var response: Dictionary = await send(transport,"/ok")
		check(response.has("completed") and int(response.completed[1]) == 200 and response.completed[3].get_string_from_utf8() == "{\"value\":42}","real HTTP response and bytes survive round trip")
		await process_frame
	check(transport._idle_requests.size() <= 4 and transport.get_child_count() <= 4,"HTTP nodes remain bounded and reusable")
	var stale: Dictionary = await send(transport,"/ok",0,false)
	check(stale.get("failure",{}).get("error") == "ACCOUNT_CHANGED","stale ownership stops request before delivery")
	pending = {"done":false}
	delayed(transport)
	var deadline: int = Time.get_ticks_msec()+5000
	while transport._public_reads.is_empty() and Time.get_ticks_msec()<deadline: await process_frame
	check(not transport._public_reads.is_empty(),"delayed request registers cancellation owner")
	transport.cancel_public_reads(18)
	check(not pending.done,"unrelated owner cannot cancel request")
	transport.cancel_public_reads(17)
	while not pending.done and Time.get_ticks_msec()<deadline: await process_frame
	check(pending.done and pending.get("response",{}).get("failure",{}).get("error") == "CANCELLED","cancellation completes the waiting caller")
	await process_frame
	check(transport._public_reads.is_empty(),"cancelled request releases active ownership")
	transport.free()
	print("ARCHITECTURE_TRANSPORT: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
