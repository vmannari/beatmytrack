extends RefCounted
## Exact position transport. Server decodes before hashing or verification.
const STRIDE: int = 21
const MAX_SAMPLES: int = 36012

# Both VehicleState vectors are float32. Heading, pitch and height already
# travel with the optional ghost and are unnecessary for the ranked screen.
static func encode_motion(proof: Dictionary) -> Dictionary:
	var samples: Array = proof.get("samples",[])
	if proof.get("schema") != "bmt-race-proof-v1" or samples.size() < 2 or samples.size() > MAX_SAMPLES: return {}
	var body := PackedByteArray()
	body.resize(samples.size()*21)
	for index: int in range(samples.size()):
		var row: Array = samples[index]
		if row.size() != 8: return {}
		var offset: int = index*21
		body.encode_u32(offset,int(row[0]))
		body.encode_float(offset+4,row[1])
		body.encode_float(offset+8,row[2])
		body.encode_float(offset+12,row[4])
		body.encode_float(offset+16,row[5])
		body[offset+20] = int(row[6])
	return {"schema":"bmt-packed-motion-v1","count":samples.size(),"data":Marshalls.raw_to_base64(body)}

static func compact_ghost(ghost: Dictionary, samples: Array) -> Dictionary:
	var poses: Array = ghost.get("poses",[])
	if poses.is_empty() or poses.size() != samples.size(): return ghost
	var channels: Array = []
	for i: int in range(poses.size()):
		var pose: Array = poses[i]
		var row: Array = samples[i]
		if pose.size() != 7: return ghost
		var point := Vector2(row[1],row[2])
		if pose[0] != row[0] or pose[1] != point.x or pose[2] != point.y:
			channels.append(pose) # A fractional finish has its own exact position.
		elif pose[3] == 0 and pose[5] == 0 and pose[6] == 0:
			channels.append(pose[4])
		else:
			channels.append(pose.slice(3))
	return {"schema":"bmt-motion-ghost-v1","ticks":ghost.ticks,"poses":channels}

static func encode(proof: Dictionary) -> Dictionary:
	if proof.get("schema") != "bmt-race-path-v1" or not proof.get("samples") is Array: return proof
	var samples: Array = proof.samples
	if samples.size() < 2 or samples.size() > MAX_SAMPLES: return proof
	var body := PackedByteArray()
	body.resize(samples.size()*STRIDE)
	for index: int in range(samples.size()):
		var row: Array = samples[index]
		if row.size() != 4: return proof
		var integers: int = 0
		for component: int in [1,2]:
			if row[component] is int:
				if int(row[component]) < -9007199254740992 or int(row[component]) > 9007199254740992: return proof
				integers |= 1 << (component-1)
		var offset: int = index*STRIDE
		body.encode_u32(offset,int(row[0]))
		body.encode_double(offset+4,float(row[1]))
		body.encode_double(offset+12,float(row[2]))
		body[offset+20] = int(row[3]) | (integers << 1)
	var result: Dictionary = {"schema":"bmt-packed-path-v1","count":samples.size(),"data":Marshalls.raw_to_base64(body)}
	if proof.has("incidents"): result.incidents = proof.incidents
	return result
