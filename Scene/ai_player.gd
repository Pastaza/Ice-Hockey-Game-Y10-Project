extends CharacterBody3D

const MAX_SPEED = 8.0              # Slightly slower than the player
const ACCELERATION = 5.0
const GLIDE_DECELERATION = 1.5
const BRAKING_DECELERATION = 12.0
const LATERAL_FRICTION = 4.0

# AI tuning
const PUCK_CHASE_DISTANCE = 2.0    # Distance at which AI starts trying to hit puck
const DEFEND_Z = -7.0              # Z position where AI starts defending its goal
const ATTACK_GOAL_Z = 10.5         # The goal the AI wants to score on (player's goal)
const OWN_GOAL_Z = -10.5           # The goal the AI defends

var stick_bob_time : float = 0.0
var stick_swing_time : float = 0.0
var default_stick_transform : Transform3D

# Reference to the puck (set by rink.gd)
var puck : RigidBody3D = null

func _ready() -> void:
	# Save default stick transform for animation blending
	default_stick_transform = $MeshInstance3D/Stick.transform

func _physics_process(delta: float) -> void:
	# Add gravity
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Find the puck if we don't have a reference
	if puck == null:
		var parent := get_parent()
		if parent:
			for child in parent.get_children():
				if child is RigidBody3D:
					puck = child as RigidBody3D
					break

	# Get horizontal velocity
	var horizontal_velocity := Vector3(velocity.x, 0, velocity.z)

	# AI Decision Making
	var direction := Vector3.ZERO

	if puck:
		var puck_pos := puck.global_position
		var my_pos := global_position
		var to_puck := puck_pos - my_pos
		to_puck.y = 0.0
		var dist_to_puck := to_puck.length()

		# Decide behavior based on puck position
		if puck_pos.z < DEFEND_Z:
			# Puck is near our goal - defend! Get between puck and goal
			var defend_pos := Vector3(
				clamp(puck_pos.x, -3.0, 3.0),
				my_pos.y,
				OWN_GOAL_Z + 2.0  # Stay in front of our goal
			)
			direction = (defend_pos - my_pos)
			direction.y = 0.0
			if direction.length() > 0.1:
				direction = direction.normalized()
		elif dist_to_puck < PUCK_CHASE_DISTANCE:
			# We're close to the puck - aim towards the player's goal
			var goal_dir := Vector3(0.0, 0.0, ATTACK_GOAL_Z) - puck_pos
			goal_dir.y = 0.0
			goal_dir = goal_dir.normalized()

			# Approach the puck from behind (relative to the goal we want to score on)
			# so we hit it towards the opponent's goal
			var approach_pos := puck_pos - goal_dir * 1.0
			direction = (approach_pos - my_pos)
			direction.y = 0.0
			if direction.length() > 0.3:
				direction = direction.normalized()
			else:
				# We're behind the puck, charge towards it to push it goalward
				direction = goal_dir
		else:
			# Chase the puck
			direction = to_puck.normalized()

	# Apply movement (same physics as player)
	var lean_target := 0.0

	if direction.length() > 0.1:
		var speed_along_input := horizontal_velocity.dot(direction)
		var velocity_along_input := direction * speed_along_input
		var lateral_velocity := horizontal_velocity - velocity_along_input

		if speed_along_input < 0:
			speed_along_input += BRAKING_DECELERATION * delta
		else:
			speed_along_input += ACCELERATION * delta

		speed_along_input = clamp(speed_along_input, -MAX_SPEED, MAX_SPEED)
		velocity_along_input = direction * speed_along_input

		lateral_velocity = lateral_velocity.move_toward(Vector3.ZERO, LATERAL_FRICTION * delta)

		horizontal_velocity = velocity_along_input + lateral_velocity

		# Calculate leaning
		if horizontal_velocity.length() > 0.1:
			var turn_sign = -direction.cross(horizontal_velocity.normalized()).y
			var speed_ratio = horizontal_velocity.length() / MAX_SPEED
			lean_target = turn_sign * speed_ratio * 0.35
	else:
		horizontal_velocity = horizontal_velocity.move_toward(Vector3.ZERO, GLIDE_DECELERATION * delta)

	# Apply horizontal velocity
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	# Rotate the mesh to face movement direction
	if horizontal_velocity.length() > 0.1:
		var target_angle := atan2(-horizontal_velocity.x, -horizontal_velocity.z)
		$MeshInstance3D.rotation.y = lerp_angle($MeshInstance3D.rotation.y, target_angle, 8.0 * delta)

	# Apply leaning
	$MeshInstance3D.rotation.z = lerp_angle($MeshInstance3D.rotation.z, lean_target, 5.0 * delta)

	move_and_slide()

	# Push the puck when close
	if puck:
		var to_puck : Vector3 = puck.global_position - global_position
		to_puck.y = 0.0
		var distance : float = to_puck.length()

		if distance < 1.2:
			var push_dir : Vector3 = to_puck.normalized()

			var speed : float = velocity.length()
			var force : float = clamp(2.0 + speed * 0.3, 2.0, 5.0)

			# Bias the push direction towards the player's goal
			var to_goal := Vector3(0.0, 0.0, ATTACK_GOAL_Z) - puck.global_position
			to_goal.y = 0.0
			to_goal = to_goal.normalized()
			push_dir = (push_dir + to_goal * 0.6).normalized()

			var impulse : Vector3 = push_dir * force
			puck.apply_central_impulse(impulse)

			# Trigger stick swing animation
			if stick_swing_time <= 0.0:
				stick_swing_time = 0.3

	# Stick animation (same as player)
	var stick : Node3D = $MeshInstance3D/Stick as Node3D
	if stick:
		var swing_offset_pitch : float = 0.0
		var swing_offset_yaw : float = 0.0
		if stick_swing_time > 0.0:
			stick_swing_time -= delta
			var progress : float = (0.3 - stick_swing_time) / 0.3
			if progress < 0.3:
				swing_offset_pitch = lerp(0.0, -0.4, progress / 0.3)
				swing_offset_yaw = lerp(0.0, 0.2, progress / 0.3)
			else:
				swing_offset_pitch = lerp(-0.4, 0.3, (progress - 0.3) / 0.7)
				swing_offset_yaw = lerp(0.2, -0.2, (progress - 0.3) / 0.7)

		var bob_offset_y : float = 0.0
		var bob_offset_yaw : float = 0.0
		var current_speed : float = horizontal_velocity.length()
		if current_speed > 0.1:
			stick_bob_time += delta * current_speed * 1.5
			bob_offset_yaw = sin(stick_bob_time) * 0.08
			bob_offset_y = cos(stick_bob_time * 2.0) * 0.03
		else:
			stick_bob_time += delta * 2.0
			bob_offset_y = sin(stick_bob_time) * 0.01
			bob_offset_yaw = cos(stick_bob_time * 0.5) * 0.02

		var new_transform : Transform3D = default_stick_transform
		new_transform.origin.y += bob_offset_y

		var base_euler : Vector3 = default_stick_transform.basis.get_euler()
		var new_euler : Vector3 = Vector3(
			base_euler.x + swing_offset_pitch,
			base_euler.y + bob_offset_yaw + swing_offset_yaw,
			base_euler.z
		)
		new_transform.basis = Basis.from_euler(new_euler)
		stick.transform = stick.transform.interpolate_with(new_transform, 15.0 * delta)
