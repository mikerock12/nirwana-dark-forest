class_name NetworkSession
extends Node

signal status_changed(message: String)
signal rooms_changed(rooms: Array)
signal lobby_changed(lobby: Dictionary)
signal match_started(seed_value: int, rules: Dictionary, participants: Array)
signal input_received(peer_id: int, packet: Dictionary)
signal snapshot_received(snapshot: Dictionary)
signal state_received(state: Dictionary)
signal event_received(event: String, data: Dictionary)
signal peer_lost(player_id: String)
signal peer_reconnected(peer_id: int, player_id: String)
signal result_received(summary: Dictionary)
signal host_lost

const MAGIC := "NDF_LAN_V1"
const MAX_PACKET_BYTES := 4096
const ALLOWED_EVENTS := ["attack", "reload", "interact", "consume", "cook", "drop", "ping", "result_ack", "weapon_switch", "flashlight", "hazard"]

var peer: ENetMultiplayerPeer
var discovery := PacketPeerUDP.new()
var role := "offline"
var room_name := "Nirwana"
var port := MatchRules.DEFAULT_PORT
var local_player_id := ""
var reconnect_token := ""
var participants: Array = []
var ready_states: Dictionary = {}
var match_active := false
var last_snapshot: Dictionary = {}
var last_state: Dictionary = {}
var pending_result: Dictionary = {}
var last_error := ""
var _broadcast_left := 0.0
var _listening := false
var _rooms: Dictionary = {}
var _peer_players: Dictionary = {}
var _tokens: Dictionary = {}
var _last_sequences: Dictionary = {}
var _nonce := ""
var _snapshot_id := 0
var _snapshot_chunks: Dictionary = {}
var _last_completed_snapshot := 0
var _state_id := 0
var _state_chunks: Dictionary = {}
var _last_completed_state := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _fail("Não foi possível conectar ao host."))
	multiplayer.server_disconnected.connect(_on_host_lost)
	_nonce = _random_token()


func host_game(name_value: String, profile_name: String, character: String, selected_rules: Dictionary, custom_port: int = MatchRules.DEFAULT_PORT) -> Error:
	close()
	port = clampi(custom_port, 1024, 65535)
	peer = ENetMultiplayerPeer.new()
	var error := peer.create_server(port, 1, 0, 0, 0)
	if error != OK:
		last_error = "Falha ao abrir a porta UDP %d: %s" % [port, error_string(error)]
		status_changed.emit(last_error)
		peer = null
		return error
	multiplayer.multiplayer_peer = peer
	role = "host"
	room_name = _clean_name(name_value, "Floresta Nirwana")
	local_player_id = "host"
	var host_char := character if character in ["male", "female"] else "male"
	participants = [{"id": "host", "name": _clean_name(profile_name, "Host"), "character": host_char, "connected": true}]
	ready_states = {"host": false}
	_peer_players[1] = "host"
	_start_broadcast()
	status_changed.emit("Sala criada. IP local: %s · UDP %d" % [local_ip(), port])
	_emit_lobby()
	return OK


func join_game(address: String, profile_name: String, character: String, token: String = "") -> Error:
	close()
	var parsed := parse_address(address)
	if parsed.is_empty():
		last_error = "Endereço inválido. Use IPv4 do host, por exemplo 192.168.0.10."
		status_changed.emit(last_error)
		return ERR_INVALID_PARAMETER
	port = parsed["port"]
	peer = ENetMultiplayerPeer.new()
	var error := peer.create_client(parsed["host"], port, 0, 0, 0)
	if error != OK:
		last_error = "Falha ao conectar: %s" % error_string(error)
		status_changed.emit(last_error)
		peer = null
		return error
	role = "client"
	reconnect_token = token
	multiplayer.multiplayer_peer = peer
	set_meta("profile_name", _clean_name(profile_name, "Cliente"))
	set_meta("character", character if character in ["male", "female"] else "female")
	status_changed.emit("Conectando a %s:%d ..." % [parsed["host"], port])
	return OK


func _on_connected() -> void:
	rpc_hello.rpc_id(1, {"protocol": MatchRules.PROTOCOL_VERSION, "content": MatchRules.CONTENT_VERSION, "name": get_meta("profile_name", "Cliente"), "character": get_meta("character", "female"), "token": reconnect_token})


@rpc("any_peer", "call_remote", "reliable", 0)
func rpc_hello(data: Dictionary) -> void:
	if role != "host": return
	var sender := multiplayer.get_remote_sender_id()
	if data.size() > 8 or int(data.get("protocol", -1)) != MatchRules.PROTOCOL_VERSION or str(data.get("content", "")) != MatchRules.CONTENT_VERSION:
		rpc_reject.rpc_id(sender, "Versão ou conteúdo incompatível.")
		return
	var token := str(data.get("token", ""))
	if match_active:
		if token.is_empty() or not _tokens.has(token):
			rpc_reject.rpc_id(sender, "A partida já começou; somente reconexão do mesmo jogador.")
			return
		var restored := str(_tokens[token])
		_peer_players[sender] = restored
		_last_sequences[sender] = 0
		for participant in participants:
			if participant["id"] == restored: participant["connected"] = true
		rpc_accept.rpc_id(sender, {"player_id": restored, "token": token, "reconnected": true})
		rpc_lobby.rpc_id(sender, {"participants": participants, "ready": ready_states, "rules": MatchRules.defaults(), "match_active": true})
		peer_reconnected.emit(sender, restored)
		status_changed.emit("Jogador reconectado.")
		return
	if participants.size() >= MatchRules.MAX_PLAYERS:
		rpc_reject.rpc_id(sender, "A sala está cheia (2 jogadores).")
		return
	var character := str(data.get("character", "female"))
	if character not in ["male", "female"]: character = "female"
	if participants[0]["character"] == character:
		character = "female" if character == "male" else "male"
	var id := "player-%d" % sender
	var new_token := _random_token()
	_tokens[new_token] = id
	_peer_players[sender] = id
	participants.append({"id": id, "name": _clean_name(str(data.get("name", "Cliente")), "Cliente"), "character": character, "connected": true})
	ready_states[id] = false
	rpc_accept.rpc_id(sender, {"player_id": id, "token": new_token, "reconnected": false})
	_sync_lobby()
	status_changed.emit("Parceiro conectado.")


@rpc("authority", "call_remote", "reliable", 0)
func rpc_accept(data: Dictionary) -> void:
	if role != "client": return
	local_player_id = str(data.get("player_id", ""))
	reconnect_token = str(data.get("token", ""))
	status_changed.emit("Conectado. Escolha o personagem e marque Pronto.")


@rpc("authority", "call_remote", "reliable", 0)
func rpc_reject(reason: String) -> void:
	_fail(reason)


func set_character(character: String) -> void:
	if character not in ["male", "female"]: return
	if role == "host":
		_choose_character(1, character)
	elif role == "client":
		rpc_character.rpc_id(1, character)


@rpc("any_peer", "call_remote", "reliable", 0)
func rpc_character(character: String) -> void:
	if role == "host": _choose_character(multiplayer.get_remote_sender_id(), character)


func _choose_character(peer_id: int, character: String) -> void:
	if match_active or character not in ["male", "female"] or not _peer_players.has(peer_id): return
	var id := str(_peer_players[peer_id])
	for participant in participants:
		if participant["id"] != id and participant["character"] == character: return
	for participant in participants:
		if participant["id"] == id: participant["character"] = character
	_sync_lobby()


func set_ready_states(value: bool) -> void:
	if role == "host": _set_ready_states(1, value)
	elif role == "client": rpc_ready_states.rpc_id(1, value)


@rpc("any_peer", "call_remote", "reliable", 0)
func rpc_ready_states(value: bool) -> void:
	if role == "host": _set_ready_states(multiplayer.get_remote_sender_id(), value)


func _set_ready_states(peer_id: int, value: bool) -> void:
	if match_active or not _peer_players.has(peer_id): return
	ready_states[str(_peer_players[peer_id])] = value
	_sync_lobby()


func can_start() -> bool:
	return role == "host" and participants.size() == 2 and ready_states.size() == 2 and ready_states.values().all(func(value): return bool(value))


func start_match(seed_value: int, rules: Dictionary) -> bool:
	if not can_start(): return false
	_last_sequences.clear()
	match_active = true
	rpc_start.rpc(seed_value, MatchRules.validated(rules), participants)
	match_started.emit(seed_value, MatchRules.validated(rules), participants.duplicate(true))
	return true


@rpc("authority", "call_remote", "reliable", 0)
func rpc_start(seed_value: int, rules: Dictionary, players: Array) -> void:
	if role != "client" or players.size() != 2: return
	match_active = true
	participants = players.duplicate(true)
	match_started.emit(seed_value, MatchRules.validated(rules), participants)


func send_input(packet: Dictionary, sequence: int) -> void:
	if role == "client" and match_active and peer != null and peer.get_connection_status() == ENetMultiplayerPeer.CONNECTION_CONNECTED:
		packet["sequence"] = sequence
		rpc_input.rpc_id(1, packet)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func rpc_input(packet: Dictionary) -> void:
	if role != "host" or not match_active or packet.size() > 12: return
	var sender := multiplayer.get_remote_sender_id()
	if not _peer_players.has(sender): return
	var sequence := int(packet.get("sequence", -1))
	if sequence <= int(_last_sequences.get(sender, -1)): return
	_last_sequences[sender] = sequence
	input_received.emit(sender, packet)


func broadcast_snapshot(snapshot: Dictionary) -> void:
	if role != "host" or not match_active: return
	last_snapshot = snapshot
	_snapshot_id += 1
	var compressed := var_to_bytes(snapshot).compress(FileAccess.COMPRESSION_GZIP)
	if compressed.is_empty() or compressed.size() > 524288: return
	var chunks := ceili(float(compressed.size()) / 1000.0)
	for index in chunks:
		rpc_snapshot_chunk.rpc(_snapshot_id, index, chunks, compressed.slice(index * 1000, mini(compressed.size(), (index + 1) * 1000)))


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func rpc_snapshot_chunk(snapshot_id: int, index: int, total: int, payload: PackedByteArray) -> void:
	if role != "client" or snapshot_id <= _last_completed_snapshot or total <= 0 or total > 512 or index < 0 or index >= total or payload.size() > 1000: return
	if not _snapshot_chunks.has(snapshot_id):
		_snapshot_chunks[snapshot_id] = {"total": total, "parts": {}}
		for old_id in _snapshot_chunks.keys():
			if old_id < snapshot_id - 2: _snapshot_chunks.erase(old_id)
	var chunk: Dictionary = _snapshot_chunks[snapshot_id]
	chunk["parts"][index] = payload
	if chunk["parts"].size() != total: return
	var compressed := PackedByteArray()
	for i in total: compressed.append_array(chunk["parts"][i])
	_snapshot_chunks.erase(snapshot_id)
	for old_id in _snapshot_chunks.keys():
		if old_id <= snapshot_id: _snapshot_chunks.erase(old_id)
	if compressed.size() < 18 or compressed[0] != 0x1f or compressed[1] != 0x8b: return
	var data := compressed.decompress_dynamic(1048576, FileAccess.COMPRESSION_GZIP)
	if data.is_empty(): return
	var snapshot: Variant = bytes_to_var(data)
	if not snapshot is Dictionary or snapshot.size() > 16: return
	_last_completed_snapshot = snapshot_id
	last_snapshot = snapshot
	snapshot_received.emit(snapshot)


func broadcast_state(state: Dictionary) -> void:
	if role != "host" or not match_active or state.is_empty(): return
	last_state = state
	_state_id += 1
	var compressed := var_to_bytes(state).compress(FileAccess.COMPRESSION_GZIP)
	if compressed.is_empty() or compressed.size() > 524288: return
	var chunks := ceili(float(compressed.size()) / 1000.0)
	for index in chunks:
		rpc_state_chunk.rpc(_state_id, index, chunks, compressed.slice(index * 1000, mini(compressed.size(), (index + 1) * 1000)))


@rpc("authority", "call_remote", "reliable", 0)
func rpc_state_chunk(state_id: int, index: int, total: int, payload: PackedByteArray) -> void:
	if role != "client" or state_id <= _last_completed_state or total <= 0 or total > 512 or index < 0 or index >= total or payload.size() > 1000: return
	if not _state_chunks.has(state_id):
		_state_chunks[state_id] = {"total": total, "parts": {}}
	var chunk: Dictionary = _state_chunks[state_id]
	chunk["parts"][index] = payload
	if chunk["parts"].size() != total: return
	var compressed := PackedByteArray()
	for i in total: compressed.append_array(chunk["parts"][i])
	_state_chunks.erase(state_id)
	for old_id in _state_chunks.keys():
		if old_id <= state_id: _state_chunks.erase(old_id)
	if compressed.size() < 18 or compressed[0] != 0x1f or compressed[1] != 0x8b: return
	var data := compressed.decompress_dynamic(1048576, FileAccess.COMPRESSION_GZIP)
	if data.is_empty(): return
	var state: Variant = bytes_to_var(data)
	if not state is Dictionary or state.size() > 16: return
	_last_completed_state = state_id
	last_state = state
	state_received.emit(state)


func send_event(event: String, data: Dictionary) -> void:
	if event not in ALLOWED_EVENTS or data.size() > 12: return
	if role == "client": rpc_event.rpc_id(1, event, data)
	elif role == "host": rpc_event.rpc(event, data)


@rpc("any_peer", "call_remote", "reliable", 2)
func rpc_event(event: String, data: Dictionary) -> void:
	if event not in ALLOWED_EVENTS or data.size() > 12: return
	var sender := multiplayer.get_remote_sender_id()
	if role == "host" and sender != 0 and not _peer_players.has(sender): return
	event_received.emit(event, data)


func publish_result(summary: Dictionary) -> void:
	if role != "host": return
	pending_result = summary.duplicate(true)
	rpc_result.rpc(summary)


@rpc("authority", "call_remote", "reliable", 2)
func rpc_result(summary: Dictionary) -> void:
	if role != "client" or summary.size() > 24: return
	result_received.emit(summary)
	rpc_result_ack.rpc_id(1, str(summary.get("match_id", "")))


@rpc("any_peer", "call_remote", "reliable", 2)
func rpc_result_ack(match_id: String) -> void:
	if role == "host" and pending_result.get("match_id", "") == match_id:
		pending_result["acknowledged"] = true


func start_discovery() -> Error:
	_stop_discovery()
	var error := discovery.bind(MatchRules.DISCOVERY_PORT, "0.0.0.0", 64)
	if error != OK:
		status_changed.emit("Broadcast indisponível; use IP manual.")
		return error
	_listening = true
	return OK


func _start_broadcast() -> void:
	discovery.close()
	discovery = PacketPeerUDP.new()
	discovery.set_broadcast_enabled(true)
	discovery.set_dest_address("255.255.255.255", MatchRules.DISCOVERY_PORT)
	_broadcast_left = 0.0


func _process(delta: float) -> void:
	if role == "host":
		_broadcast_left -= delta
		if _broadcast_left <= 0.0:
			_broadcast_left = 1.0
			var offer := {"magic": MAGIC, "name": room_name, "ip": local_ip(), "port": port, "protocol": MatchRules.PROTOCOL_VERSION, "content": MatchRules.CONTENT_VERSION, "capacity": participants.size(), "nonce": _nonce}
			discovery.put_packet(JSON.stringify(offer).to_utf8_buffer())
	if _listening:
		var changed := false
		while discovery.get_available_packet_count() > 0:
			var packet := discovery.get_packet()
			if packet.size() > 512: continue
			var parser := JSON.new()
			if parser.parse(packet.get_string_from_utf8()) != OK or not parser.data is Dictionary: continue
			var offer: Dictionary = parser.data
			if offer.get("magic") != MAGIC or offer.get("protocol") != MatchRules.PROTOCOL_VERSION or offer.get("content") != MatchRules.CONTENT_VERSION: continue
			var ip := discovery.get_packet_ip()
			if not _valid_ip(ip): continue
			offer["ip"] = ip
			offer["expires"] = Time.get_ticks_msec() + 4000
			var room_key := str(offer.get("nonce", ip))
			if not _rooms.has(room_key): changed = true
			_rooms[room_key] = offer
		for key in _rooms.keys():
			if int(_rooms[key]["expires"]) < Time.get_ticks_msec():
				_rooms.erase(key)
				changed = true
		if changed: rooms_changed.emit(_rooms.values())


func player_for_peer(peer_id: int) -> String:
	return str(_peer_players.get(peer_id, ""))


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if role != "host" or not _peer_players.has(id): return
	var player_id := str(_peer_players[id])
	_peer_players.erase(id)
	_last_sequences.erase(id)
	for participant in participants:
		if participant["id"] == player_id: participant["connected"] = false
	peer_lost.emit(player_id)
	_sync_lobby()


func _on_host_lost() -> void:
	if role == "client":
		peer = null
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_fail("Conexão perdida. Tentando preservar a sessão para reconexão.")
		host_lost.emit()


func _sync_lobby() -> void:
	if role != "host": return
	var lobby := {"participants": participants, "ready": ready_states, "match_active": match_active, "ip": local_ip(), "port": port}
	rpc_lobby.rpc(lobby)
	_emit_lobby()


@rpc("authority", "call_remote", "reliable", 0)
func rpc_lobby(lobby: Dictionary) -> void:
	if role != "client": return
	participants = lobby.get("participants", []).duplicate(true)
	ready_states = lobby.get("ready", {}).duplicate(true)
	match_active = bool(lobby.get("match_active", match_active))
	_emit_lobby()


func _emit_lobby() -> void:
	lobby_changed.emit({"participants": participants, "ready": ready_states, "match_active": match_active, "ip": local_ip(), "port": port})


func _fail(message: String) -> void:
	last_error = message
	status_changed.emit(message)


func close() -> void:
	_listening = false
	_rooms.clear()
	discovery.close()
	discovery = PacketPeerUDP.new()
	if peer:
		peer.close()
		peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = "offline"
	participants.clear()
	ready_states.clear()
	_peer_players.clear()
	_tokens.clear()
	_last_sequences.clear()
	match_active = false
	last_snapshot.clear()
	last_state.clear()
	_snapshot_id = 0
	_snapshot_chunks.clear()
	_last_completed_snapshot = 0
	_state_id = 0
	_state_chunks.clear()
	_last_completed_state = 0
	local_player_id = ""


func local_ip() -> String:
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or (address.begins_with("172.") and ":" not in address): return address
	return "127.0.0.1"


func parse_address(value: String) -> Dictionary:
	var address := value.strip_edges()
	var selected_port := MatchRules.DEFAULT_PORT
	if address.begins_with("[") and address.contains("]:"):
		var parts := address.split("]:")
		address = parts[0].trim_prefix("[")
		selected_port = int(parts[1])
	elif address.count(":") == 1:
		var parts := address.split(":")
		address = parts[0]
		selected_port = int(parts[1])
	if not _valid_ip(address) or selected_port < 1024 or selected_port > 65535: return {}
	return {"host": address, "port": selected_port}


func _clean_name(value: String, fallback: String) -> String:
	var result := value.strip_edges().left(24)
	return fallback if result.is_empty() else result


func _valid_ip(address: String) -> bool:
	if address.contains(":"):
		return address.length() >= 2 and address.count(":") >= 2 and not RegEx.create_from_string("^[0-9A-Fa-f:]+$").search(address) == null
	var parts := address.split(".")
	if parts.size() != 4: return false
	for part in parts:
		if not RegEx.create_from_string("^[0-9]{1,3}$").search(part): return false
		if int(part) < 0 or int(part) > 255: return false
	return true


func _random_token() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func _stop_discovery() -> void:
	_listening = false
	discovery.close()
	discovery = PacketPeerUDP.new()
