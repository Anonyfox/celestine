(* Heliocentric spherical coordinates of date. Radians, AU, and Julian days. *)
type spherical = { lon : float; lat : float; r : float }

let millennium = 365250.
let tau jd = (jd -. Time_constants.j2000_epoch) /. millennium
