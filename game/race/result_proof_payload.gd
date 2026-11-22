extends RefCounted

static func attach(completed_game: Node, ticket_data: Dictionary) -> void:
	var proof: Dictionary = completed_game.race_proof.recording(completed_game.track_session)
	if not proof.is_empty():
		var incidents: Dictionary = preload("res://race/race_incidents.gd").build(completed_game.track_session,completed_game.lap_telemetry,completed_game.sim.state)
		if not incidents.is_empty(): proof.incidents = incidents
		ticket_data["_race_proof"] = proof
		ticket_data["_race_ghost_source"] = completed_game.ghost_run.snapshot_for_save()
		ticket_data["_claimed_lap_ticks"] = preload("res://backend/backend_client.gd")._lap_tick_summary(completed_game.track_session.lap_times,completed_game.track_session.elapsed_ticks,completed_game.track_session.tick_rate)
