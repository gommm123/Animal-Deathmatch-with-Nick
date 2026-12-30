class_name JointActions
extends RefCounted
## The full vocabulary of things a player, or the CPU, can ask a body to do.
## Every limb joint has its own pair of actions; nothing is merged.

## action -> [joint part id, direction (-1 = toward lo, +1 = toward hi)]
const JOINTS := {
	&"shoulder_l_up": [&"upper_arm_l", -1.0], &"shoulder_l_down": [&"upper_arm_l", 1.0],
	&"elbow_l_up": [&"forearm_l", -1.0], &"elbow_l_down": [&"forearm_l", 1.0],
	&"shoulder_r_up": [&"upper_arm_r", -1.0], &"shoulder_r_down": [&"upper_arm_r", 1.0],
	&"elbow_r_up": [&"forearm_r", -1.0], &"elbow_r_down": [&"forearm_r", 1.0],
	&"hip_l_up": [&"thigh_l", -1.0], &"hip_l_down": [&"thigh_l", 1.0],
	&"knee_l_up": [&"shin_l", 1.0], &"knee_l_down": [&"shin_l", -1.0],
	&"hip_r_up": [&"thigh_r", -1.0], &"hip_r_down": [&"thigh_r", 1.0],
	&"knee_r_up": [&"shin_r", 1.0], &"knee_r_down": [&"shin_r", -1.0],
	&"neck_up": [&"neck", -1.0], &"neck_down": [&"neck", 1.0],
	&"head_up": [&"head", -1.0], &"head_down": [&"head", 1.0],
	&"jaw_open": [&"jaw", 1.0],
}

const BODY: Array[StringName] = [&"torso_up", &"torso_down", &"walk_left", &"walk_right", &"tail_up", &"tail_down", &"leap", &"grab", &"turn", &"step_in", &"step_out"]

const LABELS := {
	&"shoulder_l_up": "Left shoulder: raise", &"shoulder_l_down": "Left shoulder: swing down",
	&"elbow_l_up": "Left elbow: curl", &"elbow_l_down": "Left elbow: extend",
	&"shoulder_r_up": "Right shoulder: raise", &"shoulder_r_down": "Right shoulder: swing down",
	&"elbow_r_up": "Right elbow: curl", &"elbow_r_down": "Right elbow: extend",
	&"hip_l_up": "Left hip: forward", &"hip_l_down": "Left hip: back",
	&"knee_l_up": "Left knee: bend", &"knee_l_down": "Left knee: extend",
	&"hip_r_up": "Right hip: forward", &"hip_r_down": "Right hip: back",
	&"knee_r_up": "Right knee: bend", &"knee_r_down": "Right knee: extend",
	&"neck_up": "Neck: up", &"neck_down": "Neck: down",
	&"head_up": "Head: tilt up", &"head_down": "Head: tilt down",
	&"jaw_open": "Jaw: hold to open, release to BITE",
	&"torso_up": "Torso: rear up", &"torso_down": "Torso: lean down",
	&"walk_left": "Shuffle left", &"walk_right": "Shuffle right",
	&"tail_up": "Tail: swing up", &"tail_down": "Tail: swing down",
	&"leap": "Leap: hold to crouch, release", &"grab": "Front paws: hold on", &"turn": "Turn around",
	&"step_in": "Sidestep: into the screen", &"step_out": "Sidestep: toward you",
}


static func all() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in JOINTS:
		out.append(k)
	out.append_array(BODY)
	return out
