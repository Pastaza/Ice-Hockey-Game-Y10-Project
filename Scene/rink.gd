extends Node3D

var player_score : int = 0
var opponent_score : int = 0

var player_start_pos : Vector3
var ai_start_pos : Vector3
var puck_start_pos : Vector3

@onready var player : CharacterBody3D = $CharacterBody3D
@onready var puck : RigidBody3D = $RigidBody3D

var ai_player : CharacterBody3D = null

# UI elements
var canvas_layer : CanvasLayer
var score_label : Label
var goal_label : Label
var goal_timer : Timer

func _ready() -> void:
	# Save starting positions
	player_start_pos = player.global_position
	puck_start_pos = Vector3(0, 1.1, 0) # Center faceoff spot
	
	# Give the player a blue jersey so they stand out from the red AI
	var player_mat := StandardMaterial3D.new()
	player_mat.albedo_color = Color(0.15, 0.4, 0.85, 1)
	player_mat.roughness = 0.4
	var player_mesh : MeshInstance3D = player.get_node("MeshInstance3D") as MeshInstance3D
	if player_mesh:
		player_mesh.material_override = player_mat
	
	# Spawn AI opponent
	spawn_ai()
	
	# Set up Goals
	setup_goals()
	
	# Set up HUD
	setup_hud()

func spawn_ai() -> void:
	var ai_scene : PackedScene = load("res://Scene/AIPlayer.tscn") as PackedScene
	ai_player = ai_scene.instantiate() as CharacterBody3D
	ai_player.name = "AIPlayer"
	# Start the AI on the opposite side of the rink from the player (near the left goal)
	ai_start_pos = Vector3(0.5, 1.35, -5.0)
	ai_player.global_position = ai_start_pos
	add_child(ai_player)

func setup_goals() -> void:
	var goal_scene : PackedScene = load("res://Scene/Goal.tscn") as PackedScene
	
	# Left goal (at Z = -10.5, facing inward towards the center +Z)
	# This is the OPPONENT'S goal — the player scores here (ATTACK)
	var left_goal : Node3D = goal_scene.instantiate() as Node3D
	left_goal.name = "LeftGoal"
	left_goal.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -10.5))
	add_child(left_goal)
	left_goal.team = "ATTACK"
	# Colour the attack goal BLUE so the player knows to shoot here
	left_goal.set_post_color(Color(0.15, 0.4, 0.85))
	
	# Right goal (at Z = 10.5, rotated 180 degrees to face inward towards -Z)
	# This is the PLAYER'S goal — defend it (DEFEND)
	var right_goal : Node3D = goal_scene.instantiate() as Node3D
	right_goal.name = "RightGoal"
	right_goal.transform = Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI), Vector3(0.0, 0.0, 10.5))
	add_child(right_goal)
	right_goal.team = "DEFEND"
	# Colour the defend goal RED so the player knows to protect it
	right_goal.set_post_color(Color(0.85, 0.15, 0.15))
	
	# Connect signals:
	# Entering the Opponent's Net (Left, at Z = -10.5) -> Player scores
	# Entering the Player's Net (Right, at Z = 10.5) -> Opponent scores
	left_goal.goal_scored.connect(_on_player_goal_scored)
	right_goal.goal_scored.connect(_on_opponent_goal_scored)

func setup_hud() -> void:
	canvas_layer = CanvasLayer.new()
	add_child(canvas_layer)
	
	# Score Container (top center)
	var score_container : CenterContainer = CenterContainer.new()
	score_container.anchors_preset = Control.PRESET_TOP_LEFT
	score_container.anchor_left = 0.0
	score_container.anchor_right = 1.0
	score_container.offset_top = 20
	canvas_layer.add_child(score_container)
	
	score_label = Label.new()
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 36)
	score_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	score_label.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.15))
	score_label.add_theme_constant_override("outline_size", 8)
	score_container.add_child(score_label)
	
	update_score_ui()
	
	# Goal Announcement Container (centered)
	var goal_container : CenterContainer = CenterContainer.new()
	goal_container.anchors_preset = Control.PRESET_CENTER
	goal_container.anchor_left = 0.0
	goal_container.anchor_right = 1.0
	goal_container.anchor_top = 0.0
	goal_container.anchor_bottom = 1.0
	canvas_layer.add_child(goal_container)
	
	goal_label = Label.new()
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.add_theme_font_size_override("font_size", 72)
	goal_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0)) # Gold
	goal_label.add_theme_color_override("font_outline_color", Color(0.2, 0.1, 0.0))
	goal_label.add_theme_constant_override("outline_size", 16)
	goal_label.visible = false
	goal_container.add_child(goal_label)
	
	# Timer to hide goal announcement
	goal_timer = Timer.new()
	goal_timer.one_shot = true
	goal_timer.wait_time = 2.5
	goal_timer.timeout.connect(_on_goal_timer_timeout)
	add_child(goal_timer)
	
	# Hint label at the bottom telling the player which goal is which
	var hint_container : CenterContainer = CenterContainer.new()
	hint_container.anchors_preset = Control.PRESET_TOP_LEFT
	hint_container.anchor_left = 0.0
	hint_container.anchor_right = 1.0
	hint_container.anchor_top = 1.0
	hint_container.anchor_bottom = 1.0
	hint_container.offset_top = -60
	canvas_layer.add_child(hint_container)
	
	var hint_label : Label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.text = "BLUE Goal = SHOOT HERE  •  RED Goal = DEFEND"
	hint_label.add_theme_font_size_override("font_size", 22)
	hint_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9, 0.8))
	hint_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.1))
	hint_label.add_theme_constant_override("outline_size", 6)
	hint_container.add_child(hint_label)

func update_score_ui() -> void:
	score_label.text = "PLAYER  %d  -  %d  OPPONENT" % [player_score, opponent_score]

func announce_goal(message: String) -> void:
	goal_label.text = "GOAL!\n" + message
	goal_label.visible = true
	update_score_ui()
	goal_timer.start()

func _on_goal_timer_timeout() -> void:
	goal_label.visible = false

func _on_player_goal_scored() -> void:
	player_score += 1
	announce_goal("PLAYER SCORES!")
	reset_positions()

func _on_opponent_goal_scored() -> void:
	opponent_score += 1
	announce_goal("OPPONENT SCORES!")
	reset_positions()

func reset_positions() -> void:
	# Reset Player
	player.global_position = player_start_pos
	player.velocity = Vector3.ZERO
	
	# Reset AI
	if ai_player:
		ai_player.global_position = ai_start_pos
		ai_player.velocity = Vector3.ZERO
	
	# Reset Puck
	puck.global_position = puck_start_pos
	puck.linear_velocity = Vector3.ZERO
	puck.angular_velocity = Vector3.ZERO
