## Kamera izometryczna podążająca za graczem. Obrót Q/E co 45°, zoom kółkiem.
## Lewy przycisk myszy (klik lub przytrzymanie) wyznacza cel marszu.
extends Node3D

signal ground_clicked(position: Vector3, is_new_click: bool)

const PITCH := deg_to_rad(-50.0)

var target: Node3D
var camera: Camera3D
var distance := 46.0
var distance_target := 46.0
var yaw_target := deg_to_rad(45.0)
var _holding := false
var _hold_timer := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 28.0
	camera.near = 1.0
	camera.far = 400.0
	camera.rotation.x = PITCH
	add_child(camera)
	camera.make_current()
	rotation.y = yaw_target
	_update_camera()


func snap() -> void:
	if target:
		global_position = target.global_position


func _update_camera() -> void:
	camera.position = Vector3(0.0, sin(-PITCH) * distance, cos(PITCH) * distance)


func _process(delta: float) -> void:
	if target:
		global_position = global_position.lerp(target.global_position, 1.0 - exp(-6.0 * delta))
	rotation.y = lerp_angle(rotation.y, yaw_target, 1.0 - exp(-8.0 * delta))
	distance = lerpf(distance, distance_target, 1.0 - exp(-8.0 * delta))
	_update_camera()

	if _holding:
		_hold_timer -= delta
		if _hold_timer <= 0.0:
			_hold_timer = 0.12
			_emit_click(get_viewport().get_mouse_position(), false)


func mouse_to_ground(screen_pos: Vector2):
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)


func _emit_click(screen_pos: Vector2, is_new: bool) -> void:
	var hit = mouse_to_ground(screen_pos)
	if hit != null:
		ground_clicked.emit(hit, is_new)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_holding = mb.pressed
			_hold_timer = 0.25
			if mb.pressed:
				_emit_click(mb.position, true)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance_target = maxf(18.0, distance_target - 3.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance_target = minf(80.0, distance_target + 3.0)
	elif event.is_action_pressed("rotate_left"):
		yaw_target += PI / 4.0
	elif event.is_action_pressed("rotate_right"):
		yaw_target -= PI / 4.0
