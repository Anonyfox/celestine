(* GridError.reduction, step_residual and rotation bound both components. *)
(* Reduce to the nearest 1/1024 turn. The tabulated ordinate and slope
   rotate the small residual by the angle addition formulas. *)
(* Binary64 values of pi/512 and 512/pi, rounded once. *)
let radians_per_step = 0x1.921fb54442d18p-8
let steps_per_radian = 0x1.45f306dc9c883p+7

(* Publication is atomic across native domains. Concurrent cold readers
   may build equivalent copies. Reading the grid never acquires a mutex. *)
let published : float array option Atomic.t = Atomic.make None

let table () =
  match Atomic.get published with
  | Some grid -> grid
  | None ->
      let values = Array.create_float 1024 in
      for i = 0 to 256 do
        let s = sin (float_of_int i *. radians_per_step) in
        Array.unsafe_set values i s;
        Array.unsafe_set values (512 - i) s;
        Array.unsafe_set values (512 + i) (-.s);
        Array.unsafe_set values ((1024 - i) land 1023) (-.s)
      done;
      Atomic.set published (Some values);
      values

(* Local to a single harmonic evaluation. A flat record lets native OCaml
   return both values to a series loop without allocating a tuple per term. *)
type rotation = { mutable s : float; mutable c : float }

let[@inline always] rotate phase_table rotation i r =
  let s = Array.unsafe_get phase_table (i land 1023)
  and c = Array.unsafe_get phase_table ((i + 256) land 1023) in
  let z = r *. r in
  let sr = r *. (1. +. (z *. ((-1. /. 6.) +. (z *. (1. /. 120.))))) in
  let cr = 1. +. (z *. (-0.5 +. (z *. (1. /. 24.)))) in
  rotation.s <- (s *. cr) +. (c *. sr);
  rotation.c <- (c *. cr) -. (s *. sr)

let[@inline always] evaluate phase_table rotation angle =
  if abs_float angle > 1048576. then (
    rotation.s <- sin angle;
    rotation.c <- cos angle)
  else
    let n = (angle *. steps_per_radian) +. 6755399441055744. -. 6755399441055744. in
    let i = int_of_float n in
    let r =
      angle -. (n *. (3.141592025756836 /. 512.)) -. (n *. (6.278329573009626e-07 /. 512.))
    in
    rotate phase_table rotation i r

(* A phase already expressed in grid steps has an exact integer period. *)
let[@inline always] evaluate_steps table rotation steps =
  let n = floor steps in
  (* PhaseGrid.whole_turn: at this magnitude every binary64 is a multiple of 1024 steps. *)
  let i = if abs_float n >= 0x1p62 then 0 else int_of_float n in
  rotate table rotation i ((steps -. n) *. radians_per_step)

let sin_cos phase_table angle =
  let rotation = { s = 0.; c = 0. } in
  evaluate phase_table rotation angle;
  (rotation.s, rotation.c)
