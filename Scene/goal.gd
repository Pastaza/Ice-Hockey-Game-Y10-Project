extends Node3D

signal goal_scored

## "ATTACK" = the goal the player should score on, "DEFEND" = the player's own goal
var team : String = ""

func _ready() -> void:
	$GoalDetector.body_entered.connect(_on_goal_detector_body_entered)

func _on_goal_detector_body_entered(body: Node3D) -> void:
	# Since the puck is the only RigidBody3D, any colliding RigidBody3D is the puck
	if body is RigidBody3D:
		goal_scored.emit()

## Recolour the goal posts/crossbar so the player can tell them apart at a glance.
func set_post_color(color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.3
	# Apply to posts and crossbar
	for child_name in ["LeftPost", "RightPost", "Crossbar"]:
		var mesh_node : MeshInstance3D = get_node_or_null(child_name) as MeshInstance3D
		if mesh_node:
			mesh_node.material_override = mat
