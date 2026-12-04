## Pilnuje, żeby w okolicy gracza krążyło kilku przeciwników: dosyła nowych
## w losowych punktach siatki nawigacji 16–30 m od gracza, zabiera tych, którzy
## zabłądzili daleko, i liczy pokonanych.
extends Node3D

const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")

signal killed_changed(count: int)


@export var max_enemies := 8
@export var spawn_interval := 2.5
## poniżej tej liczby nowi Cienie dochodzą prawie od razu
@export var min_enemies := 3
const MIN_DIST := 16.0
const MAX_DIST := 30.0
## dalej niż to Cień jest zabierany (i zastąpiony bliżej)
const DESPAWN_DIST := 55.0

var player: Player
var killed := 0
## false = nie dosyła nowych Cieni (menu główne)
var active := true
var _timer := 1.0


## Początek nowej rozgrywki: usuwa wszystkich Cieni i zeruje licznik.
func reset() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	killed = 0
	_timer = 1.0
	killed_changed.emit(killed)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	if not player or not player.alive:
		_timer = 0.5
		return
	var alive := 0
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.is_alive():
			continue
		if e.global_position.distance_to(player.global_position) > DESPAWN_DIST:
			e.queue_free()
			continue
		alive += 1
	_timer = 0.6 if alive < min_enemies else spawn_interval
	if alive >= max_enemies:
		return
	var p = _find_spawn_point()
	if p != null:
		spawn(p)


func spawn(pos: Vector3) -> Enemy:
	var e := Enemy.new()
	e.target = player
	e.position = pos + Vector3(0, 0.1, 0)
	e.died.connect(_on_died)
	add_child(e)
	return e


func _find_spawn_point():
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return null
	for i in 20:
		var p := NavigationServer3D.map_get_random_point(map, 1, true)
		var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		if d >= MIN_DIST and d <= MAX_DIST:
			return p
	return null


func _on_died(_e: Node) -> void:
	killed += 1
	killed_changed.emit(killed)
