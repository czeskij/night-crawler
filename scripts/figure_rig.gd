## Typowane uchwyty do części sylwetki z figure.gd, żeby inne skrypty nie szukały węzłów
## po ścieżkach. Dostępne jako `Figure.Rig`; tworzy je `Figure.rig(figure)`.
extends RefCounted

var body: Node3D
var pelvis: Node3D
var chest: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var hand_l: Node3D
var hand_r: Node3D
## uchwyt broni w lewej dłoni (null, jeśli postać go nie ma, np. Cień)
var weapon_holder: Node3D
## null, jeśli postać nie ma parasola
var umbrella: Node3D

func _init(figure: Node3D) -> void:
	body = figure.get_node("Body")
	pelvis = body.get_node("Pelvis")
	chest = body.get_node("Chest")
	leg_l = pelvis.get_node("LegL")
	leg_r = pelvis.get_node("LegR")
	arm_l = chest.get_node("ArmL")
	arm_r = chest.get_node("ArmR")
	elbow_l = arm_l.get_node_or_null("End/Elbow")
	elbow_r = arm_r.get_node_or_null("End/Elbow")
	hand_l = arm_l.get_node_or_null("End/Elbow/Hand")
	hand_r = arm_r.get_node_or_null("End/Elbow/Hand")
	weapon_holder = arm_l.get_node_or_null("End/Elbow/Hand/Weapon")
	umbrella = body.get_node_or_null("Umbrella")

func arm(right: bool) -> Node3D:
	return arm_r if right else arm_l

func elbow(right: bool) -> Node3D:
	return elbow_r if right else elbow_l

func hand(right: bool) -> Node3D:
	return hand_r if right else hand_l

## Model broni trzymanej w dłoni albo null.
func weapon() -> Node3D:
	if weapon_holder == null or weapon_holder.get_child_count() == 0:
		return null
	return weapon_holder.get_child(weapon_holder.get_child_count() - 1) as Node3D
