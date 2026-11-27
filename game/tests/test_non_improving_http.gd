extends SceneTree
const Client = preload("res://backend/backend_client.gd")
const Cloud = preload("res://backend/cloud_tracks.gd")
var checks: int = 0
var failures: int = 0

class RetainedCloud extends "res://backend/cloud_tracks.gd":
	func _retire_replay(_job: Dictionary) -> void:
		pass # Keep this test's committed recording to exercise an exact retry body.

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: "+message)

func run() -> void:
	create_timer(90.0).timeout.connect(func() -> void: print("FAIL: skip HTTP deadline"); quit(1))
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("BMT_CLOUD_FIXTURE")))
	var client := Client.new()
	root.add_child(client)
	check(client.configure(OS.get_environment("BMT_API_URL")) == OK,"configure owned loopback API")
	var boot: Dictionary = await client.request_api("/bootstrap")
	check(boot.ok and client._capabilities.get("non_improving_runs_version") == 1,"negotiate skip protocol")
	var login: Dictionary = await client.developer_login(OS.get_environment("BMT_DEV_AUTH_KEY"))
	check(login.ok,"authenticate the disposable fixture")
	var source: Dictionary = await client.request_api("/skip-fixture",HTTPClient.METHOD_POST,{},client.new_operation_key(),true)
	check(source.ok,"seed an authoritative race and flying-lap PB")
	if not source.ok: print(source); quit(1); return
	var issued: Dictionary = await client.race_ticket(str(source.data.version_id),"compact",client.new_operation_key())
	check(issued.ok,"obtain ordinary pinned race ticket")
	var cloud := RetainedCloud.new()
	cloud.client = client
	cloud.root_override = OS.get_environment("BMT_SKIP_NATIVE_ROOT")
	root.add_child(cloud)
	issued.data._race_proof = fixture.race_proof
	issued.data._race_ghost = fixture.ghost
	issued.data._claimed_lap_ticks = source.data.lap_ticks
	check(cloud.enqueue_completed(issued.data,fixture.replay.frames),"normal durable save queue accepts completed evidence")
	var directory: String = cloud.outbox_path().get_base_dir().path_join("runs")
	var path: String = directory.path_join(str(issued.data.ticket_id).sha256_text()+".job.json")
	var job: Dictionary = {}
	for attempt: int in range(80):
		await cloud.flush_outbox()
		job = Cloud._read_file(path)
		if job.get("done",false) or job.has("failure"): break
		await create_timer(0.1).timeout
	check(job.get("done",false) and not job.has("failure"),"ranked upload completes its outbox job")
	var recovered: Dictionary = await client.request_api(client.run_read_path("/run-tickets/"+str(issued.data.ticket_id)+"/submission"),HTTPClient.METHOD_GET,{},"",true)
	check(recovered.ok and recovered.data.run.status == "verified" and int(recovered.data.run.time_ticks) == 12757,"HTTP receipt contains the simulated five-lap time")
	var recording: Dictionary = Cloud._load_replay(directory.path_join(str(job.replay)),str(job.replay_hash))
	check(recording.get("schema") == "bmt-packed-input-v1","durable replay contains the recorded controls")
	var retry: Dictionary = await client.request_api("/runs",HTTPClient.METHOD_POST,{"ticket_id":issued.data.ticket_id,"replay":recording},str(job.key),true)
	check(retry.ok and retry.data.run_id == recovered.data.run.run_id,"an exact retry recovers the original race")
	var receipt: Dictionary = await client.request_api("/economy/rewards/"+str(issued.data.ticket_id),HTTPClient.METHOD_GET,{},"",true)
	check(receipt.ok and int(receipt.data.amount) >= 250 and receipt.data.amount == recovered.data.run.completion.reward.amount,"the verified clean drive credits completion and clean-race coins once")
	var legacy: Dictionary = await client.race_ticket(str(source.data.version_id),"compact",client.new_operation_key())
	var claims: Array = source.data.lap_ticks.map(func(value: Variant) -> int: return int(value))
	var path_only: Dictionary = Client._pack_trajectory(fixture.replay.frames.size(),fixture.race_proof,[],{},false,true,claims)
	var skipped: Dictionary = await client.request_api("/runs",HTTPClient.METHOD_POST,{"ticket_id":legacy.data.ticket_id,"replay":path_only},client.new_operation_key(),true)
	check(skipped.ok and skipped.data.get("status") == "skipped","an old path can discard a tied result")
	var old_receipt: Dictionary = await client.request_api(client.run_read_path("/run-tickets/"+str(legacy.data.ticket_id)+"/submission"),HTTPClient.METHOD_GET,{},"",true)
	check(old_receipt.ok and old_receipt.data.run.completion.reward == null,"a skipped path cannot earn spendable coins")
	var count: Dictionary = await client.request_api("/skip-fixture/count")
	check(count.ok and int(count.data.calls) == 1,"the worker verified only the drive that received coins")
	cloud.queue_free()
	client.queue_free()
	await process_frame
	print("NON_IMPROVING_HTTP: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
