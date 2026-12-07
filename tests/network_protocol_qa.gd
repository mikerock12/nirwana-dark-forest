extends SceneTree

var failures: Array[String] = []
var checks := 0


func _init() -> void:
	_run.call_deferred()


func check(value: bool, name: String) -> void:
	checks += 1
	print("PASS " if value else "FAIL ", name)
	if not value: failures.append(name)


func _run() -> void:
	var net := NetworkSession.new()
	root.add_child(net)
	net.role = "client"
	var received: Array = []
	net.snapshot_received.connect(func(snapshot: Dictionary): received.append(snapshot))
	var many_items: Array = []
	for i in 80: many_items.append({"id": "loot-%d" % i, "name": "item-%d" % i, "position": [i, 0, i]})
	var snapshot := {"clock": {"hours": 12.0, "day_index": 3}, "players": [{"id": "a", "hp": 100}], "items": many_items, "payload": Crypto.new().generate_random_bytes(1800).hex_encode()}
	var compressed := var_to_bytes(snapshot).compress(FileAccess.COMPRESSION_GZIP)
	var chunks := ceili(float(compressed.size()) / 1000.0)
	for i in range(chunks - 1, -1, -1):
		net.rpc_snapshot_chunk(1, i, chunks, compressed.slice(i * 1000, mini(compressed.size(), (i + 1) * 1000)))
	check(received.size() == 1 and received[0]["clock"]["day_index"] == 3, "reassemble reversed chunks")
	net.rpc_snapshot_chunk(1, 0, chunks, compressed.slice(0, mini(1000, compressed.size())))
	check(received.size() == 1, "duplicate completed snapshot ignored")
	if chunks > 1:
		net.rpc_snapshot_chunk(2, 0, chunks, compressed.slice(0, 1000))
		check(received.size() == 1, "lost chunk does not apply partial state")
		for i in chunks: net.rpc_snapshot_chunk(3, i, chunks, compressed.slice(i * 1000, mini(compressed.size(), (i + 1) * 1000)))
		check(received.size() == 2, "new complete snapshot recovers")
	net.rpc_snapshot_chunk(4, 0, 1, PackedByteArray([1, 2, 3]))
	net.rpc_snapshot_chunk(5, 0, 999, PackedByteArray())
	check(received.size() == 2, "invalid payloads rejected")
	var host := NetworkSession.new()
	check(host.parse_address("192.168.0.10")["port"] == 24560, "default port")
	check(host.parse_address("127.0.0.1:24660")["port"] == 24660, "manual IPv4 port")
	check(host.parse_address("[::1]:24660")["host"] == "::1", "IPv6 parsing")
	check(host.parse_address("invalid").is_empty(), "invalid address rejected")
	check(host.parse_address("127.0.0.1:80").is_empty(), "unsafe port rejected")
	host.free()
	net.free()
	print("NETWORK_PROTOCOL_QA checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
