## Tryb testowy sterowany flagami po `--` w wierszu poleceń: zrzuty ekranu po zadanej
## liczbie klatek, sztuczne kliknięcia, przeciwnicy od razu przy graczu, stała kamera.
## main.gd czyta stąd ustawienia startowe, a resztę harness robi sam co klatkę.
##   --shot=ścieżka.png --frames=N   zrzut po N klatkach i wyjście
##   --seq=N --seq-step=K            N kolejnych zrzutów co K klatek (podgląd animacji)
##   --walk=x,z [--run]              gracz idzie (biegnie) do punktu
##   --combo=30,45,s80               klatki kliknięć ataku; "s" = umiejętność
##   --enemy-near=N                  N Cieni od razu obok gracza, w pościgu
##   --weapon=K --dist=M --yaw=°     broń, stała odległość i kąt kamery
##   --clean --no-enemies --stats    bez HUD-u, bez Cieni, statystyki co 5 s
extends Node

const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")

var shot_path := ""
var shot_frames := 0
var seq := 0
var seq_step := 3
## stała odległość kamery; 0 = dynamiczny zoom
var dist := 0.0
var has_yaw := false
var yaw := 0.0
var combo := PackedStringArray()
var enemy_near := 0
var stats := false
var clean := false
var no_enemies := false
var run := false
## rodzaj broni (Figure.Weapon) albo -1 = z ustawień gracza
var weapon := -1
var has_walk := false
var walk_to := Vector3.ZERO

var player: Player
var director: Node3D  # enemy_director.gd

var _frame := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--frames="):
			shot_frames = int(a.substr(9))
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a.begins_with("--yaw="):
			has_yaw = true
			yaw = deg_to_rad(float(a.substr(6)))
		elif a.begins_with("--seq="):
			seq = int(a.substr(6))
		elif a.begins_with("--seq-step="):
			seq_step = int(a.substr(11))
		elif a.begins_with("--combo="):
			combo = a.substr(8).split(",")
		elif a.begins_with("--enemy-near="):
			enemy_near = int(a.substr(13))
		elif a == "--stats":
			stats = true
		elif a == "--clean":
			clean = true
		elif a == "--no-enemies":
			no_enemies = true
		elif a == "--run":
			run = true
		elif a.begins_with("--weapon="):
			weapon = int(a.substr(9))
		elif a.begins_with("--walk="):
			var parts := a.substr(7).split(",")
			has_walk = true
			walk_to = Vector3(float(parts[0]), 0, float(parts[1]))


func _process(_delta: float) -> void:
	_frame += 1
	if _frame == 30 and has_walk:
		player.set_destination(walk_to)
		if run:
			Input.action_press("run")
	if stats and _frame % 500 == 0:
		_print_stats()
	if _frame == 20:
		for i in enemy_near:
			var ang := TAU * i / float(enemy_near)
			var e: Enemy = director.spawn(player.global_position + Vector3(sin(ang), 0, -cos(ang)) * 4.5)
			e.state = Enemy.State.CHASE
	for c in combo:
		if c.begins_with("s") and _frame == int(c.substr(1)):
			player.skill_at(_nearest_enemy())
		elif c.is_valid_int() and _frame == int(c):
			player.attack_at(_nearest_enemy())
	_take_shots()


## W teście celujemy w najbliższego przeciwnika; null, jeśli żadnego nie ma.
func _nearest_enemy():
	var aim = null
	var best := 1e9
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		var d := e.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			aim = e.global_position
	return aim


func _print_stats() -> void:
	var near := 0
	var mid := 0
	var all := 0
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		all += 1
		var d := e.global_position.distance_to(player.global_position)
		if d < 15.0:
			near += 1
		elif d < 30.0:
			mid += 1
	print("t=%ds Cienie: <15 m %d, 15–30 m %d, razem %d, HP %d" % [_frame / 100, near, mid, all, player.hp])


func _take_shots() -> void:
	if shot_path == "":
		return
	var first := maxi(shot_frames, 5)
	if seq > 0:
		var i := _frame - first
		if i >= 0 and i % seq_step == 0:
			var n := i / seq_step
			get_viewport().get_texture().get_image().save_png(shot_path.replace(".png", "_%02d.png" % n))
			if n >= seq - 1:
				get_tree().quit()
		return
	if _frame == first:
		get_viewport().get_texture().get_image().save_png(shot_path)
		print("Zapisano zrzut: ", shot_path, "  gracz: ", player.global_position)
		get_tree().quit()
