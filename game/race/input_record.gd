extends RefCounted
## One integer per immutable input, outside canonical simulation and wire formats.
const MAX_INPUTS: int = 216000

static func pack(frame: DriveFrame) -> int:
	return (frame.steer & 255) | (frame.throttle << 8) | (frame.brake << 16) | (frame.handbrake << 24) | (frame.launch_start << 32)

static func unpack(value: int, index: int = 0) -> Array[int]:
	if value < 0 or value >> 34 != 0: return []
	var steer: int = value & 255
	if steer > 127: steer -= 256
	var launch: int = value >> 32
	if steer < -127 or launch > 2 or (launch > 0 and index != 0): return []
	var result: Array[int] = [steer,(value >> 8) & 255,(value >> 16) & 255]
	var handbrake: int = (value >> 24) & 255
	if handbrake > 0 or launch > 0: result.append(handbrake)
	if launch > 0: result.append(launch)
	return result

static func legacy(frames: Variant) -> Array:
	if not (frames is Array or frames is PackedInt64Array): return []
	if frames.is_empty() or frames.size() > MAX_INPUTS: return []
	var result: Array = []
	for index: int in range(frames.size()):
		var value: Variant = frames[index]
		if value is int:
			var row: Array[int] = unpack(value,index)
			if row.is_empty(): return []
			result.append(row)
		elif value is Array:
			# Existing diagnostic and pre-update input-only journals remain exact.
			if value.size() < 3 or value.size() > 5: return []
			var channels: Array[int] = []
			for channel: int in range(value.size()):
				var number: Variant = value[channel]
				if not (number is int or number is float) or not is_finite(float(number)) or floorf(float(number)) != float(number): return []
				var low: int = -127 if channel == 0 else 1 if channel == 4 else 0
				var high: int = 127 if channel == 0 else 2 if channel == 4 else 255
				if value[channel] < low or value[channel] > high or (channel == 4 and index != 0): return []
				channels.append(int(number))
			result.append(channels)
		else: return []
	return result

static func wire(frames: Variant, rewinds: Array) -> Dictionary:
	if not (frames is PackedInt64Array or frames is Array): return {}
	if frames.is_empty() or frames.size() > MAX_INPUTS: return {}
	if frames is Array:
		frames = legacy(frames)
		if frames.is_empty(): return {}
	var bytes := PackedByteArray()
	bytes.resize(frames.size()*6)
	for index: int in range(frames.size()):
		var row: Array = unpack(frames[index],index) if frames is PackedInt64Array else frames[index]
		if row.size() not in [3,4,5]: return {}
		var offset: int = index*6
		bytes[offset] = row.size()
		bytes[offset+1] = int(row[0])+127
		bytes[offset+2] = int(row[1])
		bytes[offset+3] = int(row[2])
		if row.size() >= 4: bytes[offset+4] = int(row[3])
		if row.size() == 5: bytes[offset+5] = int(row[4])
	var packet: Dictionary = {"schema":"bmt-packed-input-v1","replay_schema":"bmt-replay-v1","frame_count":frames.size(),"controls":Marshalls.raw_to_base64(bytes)}
	if not rewinds.is_empty():
		packet.replay_schema = "bmt-replay-v2"
		packet.rewinds = rewinds
	return packet

static func count(recording: Dictionary) -> int:
	if recording.get("frames") is Array:
		return recording.frames.size() if recording.frames.size() <= MAX_INPUTS else 0
	if recording.get("schema") != "bmt-local-trajectory-v1" or not recording.has("race_proof"): return 0
	var value: Variant = recording.get("input_count")
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)): return 0
	return int(value) if value > 0 and value <= MAX_INPUTS else 0
