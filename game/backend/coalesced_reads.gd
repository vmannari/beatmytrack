extends Node
## Coalesces idempotent reads within one exact origin/player/session identity.
var flights: Dictionary = {}
var identity: Callable
var authenticated_read: Callable
var public_read: Callable
var checked: Callable
var failure: Callable

func read(path: String, authorized: bool) -> Dictionary:
	var owner: Array = identity.call()
	var key: String = str(owner[0])+"/"+str(owner[1])+"/"+str(owner[2])+"/"+str(authorized)+path
	if flights.has(key):
		var existing: Dictionary = flights[key]
		existing.shared = true
		while not existing.done:
			await get_tree().process_frame
			if identity.call() != owner: return failure.call("ACCOUNT_CHANGED")
		if identity.call() != owner: return failure.call("ACCOUNT_CHANGED")
		return checked.call(existing.response.duplicate(true),path,HTTPClient.METHOD_GET)
	if flights.size() >= 64: return failure.call("READ_BUSY",503)
	var pending: Dictionary = {"done":false,"shared":false,"response":{}}
	flights[key] = pending
	pending.response = await authenticated_read.call(path) if authorized else await public_read.call(path)
	pending.done = true
	flights.erase(key)
	if identity.call() != owner: return failure.call("ACCOUNT_CHANGED")
	# A waiting caller may resume a frame after the owner starts editing its copy.
	return pending.response.duplicate(true) if pending.shared else pending.response
