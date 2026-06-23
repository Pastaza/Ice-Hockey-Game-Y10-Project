extends CharacterBody3D

const MAX_SPEED = 10.0              # Max skating speed
const ACCELERATION = 6.0            # How fast you build up speed
const GLIDE_DECELERATION = 1.0      # How slowly you slide to a stop when letting go of controls
const BRAKING_DECELERATION = 14.0   # How fast you stop when pressing the opposite direction
const LATERAL_FRICTION = 4.0        # How much drift/skid you have when turning (lower = more drift, higher = more grip)
const JUMP_VELOCITY = 4.5

var camera_yaw : float = 0.0
var camera_pitch : float = 0.0
const MOUSE_SENSITIVITY = 0.003

var stick_bob_time : float = 0.0
var stick_swing_time : float = 0.0
var default_stick_transform : Transform3D

func _ready() -> void:
	# Capture the mouse for mouse look
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	# Initial camera angles (facing forward and slightly down)
	camera_yaw = 0.0
	camera_pitch = deg_to_rad(25.0)
	
	var offset := Vector3(
		sin(camera_yaw) * cos(camera_pitch),
		sin(camera_pitch),
		cos(camera_yaw) * cos(camera_pitch)
	) * 3.2
	
	var target_pos : Vector3 = global_position + Vector3(0, 0.8, 0) + offset
	$Camera3D.global_position = target_pos
	$Camera3D.look_at(global_position + Vector3(0, 0.8, 0), Vector3.UP)
	$Camera3D.make_current()
	
	# Save default stick transform for animation blending
	default_stick_transform = $MeshInstance3D/Stick.transform

func _input(event: InputEvent) -> void:
	# Toggle mouse capture with Escape key
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			
	# Rotate camera with mouse movement
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_yaw -= event.relative.x * MOUSE_SENSITIVITY
		camera_pitch -= event.relative.y * MOUSE_SENSITIVITY
		# Limit camera pitch to prevent flipping upside down (-75 to 45 degrees)
		camera_pitch = clamp(camera_pitch, deg_to_rad(-75.0), deg_to_rad(45.0))

func _physics_process(delta: float) -> void:
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Get horizontal velocity
	var horizontal_velocity := Vector3(velocity.x, 0, velocity.z)

	# Get the input direction and handle the movement/deceleration.
	var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	
	# Calculate camera-relative movement direction
	var cam_basis : Basis = $Camera3D.global_transform.basis
	var cam_forward : Vector3 = -cam_basis.z
	cam_forward.y = 0.0
	cam_forward = cam_forward.normalized()
	
	var cam_right : Vector3 = cam_basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized()
	
	# Negative input_dir.y corresponds to pressing UP, so we move along cam_forward
	var direction : Vector3 = (cam_forward * -input_dir.y + cam_right * input_dir.x).normalized()

	var lean_target := 0.0

	if direction:
		# Project current horizontal velocity onto the input direction
		var speed_along_input := horizontal_velocity.dot(direction)
		var velocity_along_input := direction * speed_along_input
		var lateral_velocity := horizontal_velocity - velocity_along_input

		# If input is opposing our movement direction, apply braking deceleration, otherwise standard acceleration
		if speed_along_input < 0:
			speed_along_input += BRAKING_DECELERATION * delta
		else:
			speed_along_input += ACCELERATION * delta

		# Clamp speed along input direction to MAX_SPEED
		speed_along_input = clamp(speed_along_input, -MAX_SPEED, MAX_SPEED)
		velocity_along_input = direction * speed_along_input

		# Apply lateral friction to reduce sideways drift (skidding)
		lateral_velocity = lateral_velocity.move_toward(Vector3.ZERO, LATERAL_FRICTION * delta)

		# Combine components
		horizontal_velocity = velocity_along_input + lateral_velocity

		# Calculate leaning based on steering direction
		if horizontal_velocity.length() > 0.1:
			var turn_sign = -direction.cross(horizontal_velocity.normalized()).y
			var speed_ratio = horizontal_velocity.length() / MAX_SPEED
			lean_target = turn_sign * speed_ratio * 0.35 # Max ~20 degrees of lean
	else:
		# Glide to a stop when there is no input
		horizontal_velocity = horizontal_velocity.move_toward(Vector3.ZERO, GLIDE_DECELERATION * delta)

	# Apply horizontal velocity back
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	# Rotate the mesh to face the movement direction smoothly
	if horizontal_velocity.length() > 0.1:
		var target_angle := atan2(-horizontal_velocity.x, -horizontal_velocity.z)
		$MeshInstance3D.rotation.y = lerp_angle($MeshInstance3D.rotation.y, target_angle, 8.0 * delta)

	# Apply the leaning roll smoothly
	$MeshInstance3D.rotation.z = lerp_angle($MeshInstance3D.rotation.z, lean_target, 5.0 * delta)

	move_and_slide()

	# Push the puck when we get close to it
	var puck : RigidBody3D = null
	var parent := get_parent()
	if parent:
		for child in parent.get_children():
			if child is RigidBody3D:
				puck = child as RigidBody3D
				break

	if puck:
		var to_puck : Vector3 = puck.global_position - global_position
		to_puck.y = 0.0 # Ignore vertical distance
		var distance : float = to_puck.length()
		
		# Player capsule radius is 0.5, puck radius is 0.238.
		# With the new larger stick, we use 1.2m to represent stick reach.
		if distance < 1.2:
			var push_dir : Vector3 = to_puck.normalized()
			
			# Speed of player
			var speed : float = velocity.length()
			# Apply a force to push the puck away (impulse 2.0 = 12.5 m/s, impulse 5.0 = 31.25 m/s)
			var force : float = clamp(2.0 + speed * 0.3, 2.0, 5.0)
			var impulse : Vector3 = push_dir * force
			
			puck.apply_central_impulse(impulse)
			
			# Trigger stick swing animation if not already swinging
			if stick_swing_time <= 0.0:
				stick_swing_time = 0.3

	# Dynamic Stick Animation and Feel
	var stick : Node3D = $MeshInstance3D/Stick as Node3D
	if stick:
		# 1. Swing Animation when hitting the puck
		var swing_offset_pitch : float = 0.0
		var swing_offset_yaw : float = 0.0
		if stick_swing_time > 0.0:
			stick_swing_time -= delta
			var progress : float = (0.3 - stick_swing_time) / 0.3 # 0.0 to 1.0
			if progress < 0.3:
				# Wind-up: pull stick back
				swing_offset_pitch = lerp(0.0, -0.4, progress / 0.3)
				swing_offset_yaw = lerp(0.0, 0.2, progress / 0.3)
			else:
				# Follow-through: swing stick forward rapidly
				swing_offset_pitch = lerp(-0.4, 0.3, (progress - 0.3) / 0.7)
				swing_offset_yaw = lerp(0.2, -0.2, (progress - 0.3) / 0.7)
		
		# 2. Skating bobbing and swaying
		var bob_offset_y : float = 0.0
		var bob_offset_yaw : float = 0.0
		var current_speed : float = horizontal_velocity.length()
		if current_speed > 0.1:
			stick_bob_time += delta * current_speed * 1.5
			# Sway side-to-side
			bob_offset_yaw = sin(stick_bob_time) * 0.08
			# Bob up-and-down (frequency is double the stride)
			bob_offset_y = cos(stick_bob_time * 2.0) * 0.03
		else:
			# Idle breathing
			stick_bob_time += delta * 2.0
			bob_offset_y = sin(stick_bob_time) * 0.01
			bob_offset_yaw = cos(stick_bob_time * 0.5) * 0.02

		# Apply base transform
		var new_transform : Transform3D = default_stick_transform
		
		# Apply bob position offset
		new_transform.origin.y += bob_offset_y
		
		# Convert base transform to rotation + apply rotation offsets
		var base_euler : Vector3 = default_stick_transform.basis.get_euler()
		var new_euler : Vector3 = Vector3(
			base_euler.x + swing_offset_pitch,
			base_euler.y + bob_offset_yaw + swing_offset_yaw,
			base_euler.z
		)
		
		# Re-create basis from new Euler angles
		new_transform.basis = Basis.from_euler(new_euler)
		
		# Smoothly blend the stick's transform to prevent clipping
		stick.transform = stick.transform.interpolate_with(new_transform, 15.0 * delta)

	# Smoothly update camera position to follow the player on a sphere offset by mouse look angles
	var offset := Vector3(
		sin(camera_yaw) * cos(camera_pitch),
		sin(camera_pitch),
		cos(camera_yaw) * cos(camera_pitch)
	) * 3.2
	var target_pos : Vector3 = global_position + Vector3(0, 0.8, 0) + offset
	$Camera3D.global_position = $Camera3D.global_position.lerp(target_pos, 12.0 * delta)
	$Camera3D.look_at(global_position + Vector3(0, 0.8, 0), Vector3.UP)
