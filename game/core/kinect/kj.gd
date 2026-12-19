class_name KJ
## Kinect v2 joint indices (JointType order) and helpers.

const SPINE_BASE := 0
const SPINE_MID := 1
const NECK := 2
const HEAD := 3
const SHOULDER_L := 4
const ELBOW_L := 5
const WRIST_L := 6
const HAND_L := 7
const SHOULDER_R := 8
const ELBOW_R := 9
const WRIST_R := 10
const HAND_R := 11
const HIP_L := 12
const KNEE_L := 13
const ANKLE_L := 14
const FOOT_L := 15
const HIP_R := 16
const KNEE_R := 17
const ANKLE_R := 18
const FOOT_R := 19
const SPINE_SHOULDER := 20
const HANDTIP_L := 21
const THUMB_L := 22
const HANDTIP_R := 23
const THUMB_R := 24
const COUNT := 25

## Joint tracking states.
const NOT_TRACKED := 0
const INFERRED := 1
const TRACKED := 2

## Hand states.
const HAND_UNKNOWN := 0
const HAND_NOT_TRACKED := 1
const HAND_OPEN := 2
const HAND_CLOSED := 3
const HAND_LASSO := 4

## Bone list used for drawing skeletons: pairs of joint indices.
const BONES: Array[Vector2i] = [
	Vector2i(HEAD, NECK), Vector2i(NECK, SPINE_SHOULDER), Vector2i(SPINE_SHOULDER, SPINE_MID),
	Vector2i(SPINE_MID, SPINE_BASE), Vector2i(SPINE_SHOULDER, SHOULDER_L), Vector2i(SPINE_SHOULDER, SHOULDER_R),
	Vector2i(SHOULDER_L, ELBOW_L), Vector2i(ELBOW_L, WRIST_L), Vector2i(WRIST_L, HAND_L),
	Vector2i(SHOULDER_R, ELBOW_R), Vector2i(ELBOW_R, WRIST_R), Vector2i(WRIST_R, HAND_R),
	Vector2i(SPINE_BASE, HIP_L), Vector2i(SPINE_BASE, HIP_R),
	Vector2i(HIP_L, KNEE_L), Vector2i(KNEE_L, ANKLE_L), Vector2i(ANKLE_L, FOOT_L),
	Vector2i(HIP_R, KNEE_R), Vector2i(KNEE_R, ANKLE_R), Vector2i(ANKLE_R, FOOT_R),
]
