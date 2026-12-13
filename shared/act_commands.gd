extends RefCounted
## The act's command vocabulary: one stable id per act command. Pure data: no scene, no service,
## no settings read, no file and no clock. `shared/pose_specs.gd` builds each pose's control
## profile from these ids, and the act's input part emits the ones a pose's profile allows.

const THRUST := "thrust"
const LEAN := "lean"
const CARESS := "caress"
const KISS := "kiss"
const ORAL := "oral"
const HOLE := "hole"
const END := "end"
