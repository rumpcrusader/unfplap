extends RefCounted
## The body geometry the pose, the camera and the anatomy measure from: the known bodies' size and
## rear anchor, the shared mare anchor, and the queries over them. Data only: no node, no service,
## no class and no preload.

## A known body's `[rear_y, rear_z, size]`, keyed by the rig id a form carries.
const KNOWN := {
	"celestia": [0.853, 0.3329, 1.67],
	"luna": [0.596, 0.2265, 1.095],
}

## The shared mare body's rear anchor; every known body is measured from it.
const MARE_REAR_Y := 0.541
const MARE_REAR_Z := 0.2961


## True for the shared mare body: an empty or unknown id.
static func is_ordinary(rig_id: String) -> bool:
	return not KNOWN.has(rig_id)


## The size a known body's authored offsets are multiplied by; 1.0 for the ordinary body.
static func size_of(rig_id: String) -> float:
	var row: Variant = KNOWN.get(rig_id, [])
	return float(row[2]) if row is Array and (row as Array).size() >= 3 else 1.0


## The body's rear anchor in its own units on `Vector3(0, rear_y, rear_z)`; the mare anchor for the
## ordinary body.
static func rear_of(rig_id: String) -> Vector3:
	var row: Variant = KNOWN.get(rig_id, [])
	if row is Array and (row as Array).size() >= 3:
		return Vector3(0.0, float(row[0]), float(row[1]))
	return Vector3(0.0, MARE_REAR_Y, MARE_REAR_Z)
