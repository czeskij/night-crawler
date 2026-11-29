## Postać gracza: ruch kliknięciem (NavigationAgent3D) albo WASD względem kamery.
extends CharacterBody3D

const Figure = preload("res://scripts/figure.gd")

@export var walk_speed := 4.2
@export var run_multiplier := 1.8

var agent: NavigationAgent3D
var visual: Node3D
var flashlight: SpotLight3D
var _has_target := false
var _phase := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50)

	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

	visual = Figure.build(Color(0.32, 0.25, 0.17), Color(0.55, 0.04, 0.07), true)
	add_child(visual)

	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.35
	agent.radius = 0.5
	agent.height = 1.8
	agent.path_max_distance = 3.0
	add_child(agent)

	# delikatne światło "postaciowe", żeby gracz był czytelny w ciemnych zaułkach
	var rim := OmniLight3D.new()
	rim.position = Vector3(0, 2.8, 0.6)
	rim.light_color = Color(0.6, 0.7, 1.0)
	rim.light_energy = 1.2
	rim.omni_range = 5.0
	rim.light_specular = 0.2
	add_child(rim)

	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.2, 1.3, -0.2)
	flashlight.rotation.x = deg_to_rad(-14)
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.light_energy = 6.0
	flashlight.spot_range = 18.0
	flashlight.spot_angle = 24.0
	flashlight.shadow_enabled = true
	flashlight.light_volumetric_fog_energy = 2.0
	flashlight.visible = false
	visual.add_child(flashlight)


func set_destination(p: Vector3) -> void:
	agent.target_position = p
	_has_target = true


func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible


func _physics_process(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3.ZERO

	if input_dir.length() > 0.1:
		_has_target = false
		var cam := get_viewport().get_camera_3d()
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := cam.global_transform.basis.x
		right.y = 0.0
		right = right.normalized()
		dir = (right * input_dir.x - fwd * input_dir.y).normalized()
	elif _has_target:
		if agent.is_navigation_finished():
			_has_target = false
		else:
			var to_next := agent.get_next_path_position() - global_position
			to_next.y = 0.0
			if to_next.length() > 0.05:
				dir = to_next.normalized()

	var speed := walk_speed * (run_multiplier if Input.is_action_pressed("run") else 1.0)
	var target_vel := dir * speed
	velocity.x = lerpf(velocity.x, target_vel.x, 1.0 - exp(-14.0 * delta))
	velocity.z = lerpf(velocity.z, target_vel.z, 1.0 - exp(-14.0 * delta))
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 20.0 * delta
	move_and_slide()

	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() > 0.3:
		var yaw := atan2(-flat.x, -flat.y)
		visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-12.0 * delta))
	_phase = Figure.animate(visual, _phase, flat.length(), delta)
