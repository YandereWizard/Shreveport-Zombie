extends Node

signal host_started
signal connected_to_host
signal connection_failed
signal player_list_changed
signal peer_dropped(peer_id: int)
signal disconnected

const DEFAULT_PORT := 24567
const MAX_CLIENTS := 8

var peer: ENetMultiplayerPeer
var players: Dictionary = {}
var last_error: String = ""
var intended_port: int = DEFAULT_PORT
var intended_ip: String = "127.0.0.1"
var local_character: String = "convict"
var local_ready: bool = false
var in_session: bool = false


func _ready() -> void:
	var mp := api()
	if mp == null:
		return
	mp.peer_connected.connect(_on_peer_connected)
	mp.peer_disconnected.connect(_on_peer_disconnected)
	mp.connected_to_server.connect(_on_connected_to_server)
	mp.connection_failed.connect(_on_connection_failed)
	mp.server_disconnected.connect(_on_server_disconnected)


## SceneTree MultiplayerAPI is null when a node is outside the tree (scene
## change, queue_free, peer teardown). Never call multiplayer.* without this.
func api(n: Node = null) -> MultiplayerAPI:
	var node: Node = self if n == null else n
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	return node.multiplayer


func has_peer(n: Node = null) -> bool:
	var mp := api(n)
	return mp != null and mp.has_multiplayer_peer()


func is_server(n: Node = null) -> bool:
	var mp := api(n)
	return mp != null and mp.has_multiplayer_peer() and mp.is_server()


func is_host(n: Node = null) -> bool:
	return is_server(n)


func local_id(n: Node = null) -> int:
	var mp := api(n)
	if mp == null or not mp.has_multiplayer_peer():
		return 1
	return mp.get_unique_id()


func host_game(port: int = DEFAULT_PORT) -> Error:
	leave()
	intended_port = port
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		last_error = "Could not host on port %d (error %d)" % [port, err]
		peer = null
		return err
	var mp := api()
	if mp == null:
		last_error = "Multiplayer API unavailable"
		peer.close()
		peer = null
		return ERR_UNAVAILABLE
	mp.multiplayer_peer = peer
	in_session = true
	local_character = "convict"
	local_ready = false
	_register_player(local_id(), local_character, local_ready)
	host_started.emit()
	player_list_changed.emit()
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	intended_ip = ip
	intended_port = port
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		last_error = "Could not join %s:%d (error %d)" % [ip, port, err]
		peer = null
		return err
	var mp := api()
	if mp == null:
		last_error = "Multiplayer API unavailable"
		peer.close()
		peer = null
		return ERR_UNAVAILABLE
	mp.multiplayer_peer = peer
	in_session = true
	local_character = "big_mike"
	local_ready = false
	return OK


func leave() -> void:
	in_session = false
	players.clear()
	local_ready = false
	var mp := api()
	if mp != null and mp.has_multiplayer_peer():
		mp.multiplayer_peer = null
	if peer != null:
		peer.close()
		peer = null
	disconnected.emit()


func set_local_character(id: String) -> void:
	local_character = id
	_push_local_state()


func set_local_ready(is_ready: bool) -> void:
	local_ready = is_ready
	_push_local_state()


func all_ready() -> bool:
	if players.is_empty():
		return false
	for p in players.values():
		if not p.get("ready", false):
			return false
	return true


func connected_peer_ids() -> Array:
	var ids: Array = players.keys()
	ids.sort()
	return ids


func _push_local_state() -> void:
	var id := local_id()
	_register_player(id, local_character, local_ready)
	if has_peer():
		rpc_id(0, "_rpc_player_state", id, local_character, local_ready)
	player_list_changed.emit()


func _register_player(id: int, character: String, is_ready: bool) -> void:
	players[id] = {
		"id": id,
		"character": character,
		"ready": is_ready,
		"name": _default_name(id, character),
	}


func _default_name(id: int, character: String) -> String:
	var host_tag := "Host" if id == 1 else "P%d" % id
	var c: CharacterData = Catalog.get_character(character) if Catalog else null
	var cn: String = c.display_name if c else character
	return "%s — %s" % [host_tag, cn]


@rpc("any_peer", "call_remote", "reliable")
func _rpc_player_state(id: int, character: String, is_ready: bool) -> void:
	_register_player(id, character, is_ready)
	if is_host():
		_broadcast_full_list()
	player_list_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_full_list(list: Dictionary) -> void:
	players = list
	player_list_changed.emit()


func _broadcast_full_list() -> void:
	if has_peer():
		rpc("_rpc_full_list", players)


func _on_peer_connected(id: int) -> void:
	if is_host():
		_register_player(id, "big_mike", false)
		_broadcast_full_list()
		if has_peer():
			rpc_id(id, "_rpc_full_list", players)
	player_list_changed.emit()


func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	peer_dropped.emit(id)
	player_list_changed.emit()
	if is_host():
		_broadcast_full_list()


func _on_connected_to_server() -> void:
	_register_player(local_id(), local_character, local_ready)
	if has_peer():
		rpc_id(1, "_rpc_player_state", local_id(), local_character, local_ready)
	connected_to_host.emit()
	player_list_changed.emit()


func _on_connection_failed() -> void:
	last_error = "Connection failed"
	leave()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	leave()
