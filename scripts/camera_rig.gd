## Kamera izometryczna podążająca za graczem. Obrót Q/E co 45°, zoom Ctrl+kółkiem albo klawiszami −/=.
## Lewy przycisk myszy to atak w stronę kursora (cięcie albo strzał); ruch jest tylko z klawiatury.
## Kamera żyje w SubViewporcie widoku pikselowego (pixel_view.gd) i jest przyciągana do siatki pikseli.
extends Node3D

signal attack_clicked(position)

const PITCH := deg_to_rad(-50.0)

var target: Node3D
var view: CanvasLayer  # pixel_view.gd
var camera: Camera3D
var distance := 46.0
var distance_target := 46.0
var yaw_target := deg_to_rad(45.0)
var _shake := 0.0


func _ready() -> void:
	camera = view.camera
	camera.fov = 28.0
	camera.near = 1.0
	camera.far = 400.0
	rotation.y = yaw_target
	_update_camera()


func snap() -> void:
	if target:
		global_position = target.global_position


func _update_camera() -> void:
	var cam_basis := Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, PITCH)
	var focus := global_position
	# rozmiar piksela renderu w świecie, w płaszczyźnie ogniska (tam stoi gracz)
	var px := 2.0 * distance * tan(deg_to_rad(camera.fov) * 0.5) / float(view.render_height())
	# przyciągamy ognisko do siatki pikseli wzdłuż osi ekranu kamery
	var r := focus.dot(cam_basis.x) / px
	var u := focus.dot(cam_basis.y) / px
	var fr := r - roundf(r)
	var fu := u - roundf(u)
	var snapped_focus := focus - cam_basis.x * (fr * px) - cam_basis.y * (fu * px)
	var shake := Vector3.ZERO
	if _shake > 0.0:
		# wstrząs o całe piksele, żeby nie psuć siatki
		shake = (cam_basis.x * roundf(randf_range(-2.0, 2.0)) + cam_basis.y * roundf(randf_range(-2.0, 2.0))) * px * _shake
	camera.global_transform = Transform3D(cam_basis, snapped_focus + cam_basis.z * distance + shake)
	# brakujący ułamek piksela oddajemy przesunięciem gotowego obrazu
	view.set_subpixel(Vector2(-fr, fu))


## Krótki wstrząs kamery (np. przy ciosie kończącym combo).
func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


func _process(delta: float) -> void:
	_shake = maxf(_shake - delta * 6.0, 0.0)
	if target:
		global_position = global_position.lerp(target.global_position, 1.0 - exp(-6.0 * delta))
	rotation.y = lerp_angle(rotation.y, yaw_target, 1.0 - exp(-8.0 * delta))
	distance = lerpf(distance, distance_target, 1.0 - exp(-8.0 * delta))
	_update_camera()


## Krok przybliżenia (-1) lub oddalenia (1).
func zoom(step: int) -> void:
	distance_target = clampf(distance_target + 3.0 * step, 18.0, 80.0)


func mouse_to_ground(screen_pos: Vector2):
	var p: Vector2 = view.to_render(screen_pos)
	var origin := camera.project_ray_origin(p)
	var dir := camera.project_ray_normal(p)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			attack_clicked.emit(mouse_to_ground(mb.position))
		# samo kółko zmienia broń (main.gd), z Ctrl przybliża i oddala
		elif mb.pressed and mb.ctrl_pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.ctrl_pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("zoom_in", true):
		zoom(-1)
	elif event.is_action_pressed("zoom_out", true):
		zoom(1)
	elif event.is_action_pressed("rotate_left"):
		yaw_target += PI / 4.0
	elif event.is_action_pressed("rotate_right"):
		yaw_target -= PI / 4.0
