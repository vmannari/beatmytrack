extends "res://vehicle/effect_render_preparation.gd"
## Schedule actual wheel emissions for the first covered race frames.

static func prepare_wheels(world: Node3D, effects: SandDust, camera: Camera3D, impact: TextureRect, owner: Node, draw: Callable, current: Callable) -> Dictionary:
	# Each installed emitter gets a real draw. Wheel copies of the same effect
	# can submit together even on first entry; no equivalence receipt is inferred.
	var prepared: Dictionary = begin(world,null,camera,impact)
	prepared["complete"] = DisplayServer.get_name() == "headless"
	if DisplayServer.get_name() == "headless": return prepared
	if not _current(world,camera,current) or not is_instance_valid(owner): return prepared
	var pool: Node3D = owner.get_node_or_null(POOL_NAME)
	if pool == null:
		pool = Pool.new()
		pool.name = POOL_NAME
		owner.add_child(pool)
	prepared["pool"] = weakref(pool)
	prepared["initialized"] = {}
	prepared["reused"] = 0
	var families: Dictionary = {}
	if is_instance_valid(effects) and effects.is_visible_in_tree():
		for source: Node in effects.get_children():
			if source is GPUParticles3D and source.is_visible_in_tree():
				var family: String = str(source.name).rstrip("0123456789")
				if not families.has(family): families[family] = []
				families[family].append(weakref(source))
	for sources: Array in families.values():
		var first: int = 0
		while first < sources.size():
			if not _current(world,camera,current) or not is_instance_valid(pool): return prepared
			var batch: Array[GPUParticles3D] = []
			var source_at_start: GPUParticles3D = sources[first].get_ref()
			if source_at_start == null: return prepared
			# Limit the first encounter with a fresh driver context to one proxy.
			var cold_start: bool = prepared.particles == 0 and not pool.contains("Covered"+str(source_at_start.name))
			var end: int = mini(first+(1 if cold_start else REUSED_PER_DRAW),sources.size())
			for i: int in range(first,end):
				var source: GPUParticles3D = sources[i].get_ref()
				if source == null: return prepared
				var key: String = "Covered"+str(source.name)
				if pool.contains(key): prepared.reused += 1
				var particles: GPUParticles3D = pool.take(key)
				_configure_particle(particles,source,world,camera)
				particles.one_shot = false
				pool.measure(particles)
				prepared.nodes.append(particles)
				prepared.particles += 1
				batch.append(particles)
			first = end
			if not draw.is_valid() or not bool(await draw.call()): return prepared
			if not _current(world,camera,current): return prepared
			for particles: GPUParticles3D in batch:
				if is_instance_valid(particles): prepared.initialized[particles.get_instance_id()] = true
	prepared.complete = true
	return prepared
