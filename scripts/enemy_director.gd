## Pilnuje, żeby w okolicy gracza krążyło kilku przeciwników: dosyła nowych
## w losowych punktach siatki nawigacji 16–30 m od gracza, zabiera tych, którzy
## zabłądzili daleko, i liczy pokonanych.
extends Node3D

signal killed_changed(count: int)

const Enemy = preload("res://scripts/enemy.gd")
const HeartPickup = preload("res://scripts/heart_pickup.gd")

@export var max_enemies := 8
@export var spawn_interval := 2.5
## poniżej tej liczby nowi Cienie dochodzą prawie od razu
@export var min_enemies := 3
const MIN_DIST := 16.0
const MAX_DIST := 30.0
## dalej niż to Cień jest zabierany (i zastąpiony bliżej)
const DESPAWN_DIST := 55.0
## serduszka: wypadają tylko, gdy gracz ma mniej niż połowę zdrowia — z taką szansą
## na pokonanego Cienia i z minimalnym odstępem między zrzutami, żeby nie sypały się zbyt często
const HEART_HP_THRESHOLD := 0.5
const HEART_CHANCE := 0.5
const HEART_COOLDOWN := 20.0

var player: Node3D
var killed := 0
var _timer := 1.0
var _heart_cooldown := 8.0


func _physics_process(delta: float) -> void:
	_heart_cooldown -= delta
	_timer -= delta
	if _timer > 0.0:
		return
	if not player or not player.get("alive"):
		_timer = 0.5
		return
	var alive := 0
	for e in get_tree().get_nodes_in_group("enemies"):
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


func spawn(pos: Vector3) -> Node:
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


func _on_died(e: Node) -> void:
	killed += 1
	killed_changed.emit(killed)
	_maybe_drop_heart((e as Node3D).global_position)


func _maybe_drop_heart(pos: Vector3) -> void:
	if _heart_cooldown > 0.0 or not player:
		return
	if float(player.get("hp")) >= float(player.get("MAX_HP")) * HEART_HP_THRESHOLD:
		return
	if randf() > HEART_CHANCE:
		return
	_heart_cooldown = HEART_COOLDOWN
	var h := HeartPickup.new()
	h.player = player
	h.position = pos
	add_child(h)
