## Prosta proceduralna sylwetka: płaszcz, głowa, opcjonalnie parasol.
extends RefCounted

static func mat(color: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func build(coat: Color, umbrella_color = null, hat := false) -> Node3D:
	var root := Node3D.new()

	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	var legs := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.17
	lm.bottom_radius = 0.14
	lm.height = 0.6
	legs.mesh = lm
	legs.position.y = 0.3
	legs.material_override = mat(Color(0.05, 0.05, 0.06), 0.6)
	body.add_child(legs)

	var torso := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.2
	tm.bottom_radius = 0.33
	tm.height = 1.0
	torso.mesh = tm
	torso.position.y = 1.0
	torso.material_override = mat(coat, 0.35)
	body.add_child(torso)

	var shoulders := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.3
	shoulders.mesh = sm
	shoulders.position.y = 1.48
	shoulders.material_override = torso.material_override
	body.add_child(shoulders)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.14
	hm.height = 0.3
	head.mesh = hm
	head.position.y = 1.72
	head.material_override = mat(Color(0.75, 0.58, 0.47), 0.6)
	body.add_child(head)

	if hat:
		var brim := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.28
		bm.bottom_radius = 0.28
		bm.height = 0.03
		brim.mesh = bm
		brim.position.y = 1.82
		brim.material_override = mat(Color(0.08, 0.07, 0.06), 0.3)
		body.add_child(brim)
		var crown := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.13
		cm.bottom_radius = 0.16
		cm.height = 0.16
		crown.mesh = cm
		crown.position.y = 1.9
		crown.material_override = brim.material_override
		body.add_child(crown)

	if umbrella_color != null:
		var umb := Node3D.new()
		umb.name = "Umbrella"
		umb.position = Vector3(0.12, 2.15, 0.05)
		body.add_child(umb)
		var canopy := MeshInstance3D.new()
		var um := CylinderMesh.new()
		um.top_radius = 0.03
		um.bottom_radius = 0.72
		um.height = 0.28
		um.radial_segments = 8
		um.cap_bottom = false
		canopy.mesh = um
		var cmat := mat(umbrella_color, 0.15)
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		canopy.material_override = cmat
		umb.add_child(canopy)
		var stick := MeshInstance3D.new()
		var stm := CylinderMesh.new()
		stm.top_radius = 0.012
		stm.bottom_radius = 0.012
		stm.height = 0.8
		stick.mesh = stm
		stick.position.y = -0.35
		stick.material_override = mat(Color(0.1, 0.1, 0.1), 0.4, 0.6)
		umb.add_child(stick)

	return root


## Animacja chodu: kołysanie ciała i parasola. Zwraca nową fazę.
static func animate(figure: Node3D, phase: float, speed: float, delta: float) -> float:
	var body := figure.get_node("Body") as Node3D
	var moving := speed > 0.2
	if moving:
		phase += delta * (6.0 + speed * 1.3)
	var amount := clampf(speed / 4.0, 0.0, 1.0)
	body.position.y = lerpf(body.position.y, absf(sin(phase)) * 0.06 * amount, 12.0 * delta)
	body.rotation.z = lerpf(body.rotation.z, sin(phase) * 0.05 * amount, 10.0 * delta)
	body.rotation.x = lerpf(body.rotation.x, 0.08 * amount, 6.0 * delta)
	var umb := body.get_node_or_null("Umbrella") as Node3D
	if umb:
		umb.rotation.z = lerpf(umb.rotation.z, sin(phase * 0.5) * 0.08 * amount, 6.0 * delta)
	return phase
