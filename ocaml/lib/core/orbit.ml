(* Two-body orbits in equinoctial elements. Spec: formal/Spec/Orbit.lean (Spec.Orbit).
   Elements: a (semi-major axis), h = e sin ϖ, k = e cos ϖ, p = tan(i/2) sin Ω, q = tan(i/2) cos Ω,
   λ (mean longitude). No singularity at e = 0 or i = 0. Positions/velocities in the frame of the
   elements; μ in the same length/time units. *)

(** Unit vectors f̂, ĝ of the equinoctial frame ([Spec.Orbit.basis]) written to [b.(0..5)]. *)
let[@inline] basis p q (b : float array) =
  let s = 1.0 /. (1.0 +. (p *. p) +. (q *. q)) in
  Array.unsafe_set b 0 (s *. (1.0 -. (p *. p) +. (q *. q)));
  Array.unsafe_set b 1 (s *. 2.0 *. p *. q);
  Array.unsafe_set b 2 (s *. -2.0 *. p);
  Array.unsafe_set b 3 (s *. 2.0 *. p *. q);
  Array.unsafe_set b 4 (s *. (1.0 +. (p *. p) -. (q *. q)));
  Array.unsafe_set b 5 (s *. 2.0 *. q)

(** Eccentric longitude F solving λ = F + h cos F − k sin F ([Spec.Orbit.kepler_eq]) by Newton from
    the first-order starter F₀ = λ + k sin λ − h cos λ; [iters] steps ([Spec.Orbit.newton_step]). *)
let eccentric_longitude lam h k iters =
  let f = ref (lam +. (k *. Float.sin lam) -. (h *. Float.cos lam)) in
  for _ = 1 to iters do
    let s = Float.sin !f and c = Float.cos !f in
    let g = !f +. (h *. c) -. (k *. s) -. lam in
    f := !f -. (g /. (1.0 -. (k *. c) -. (h *. s)))
  done;
  !f

(** Position and velocity ([out.(0..5)]) from elements and μ; [Spec.Orbit.state]. *)
let state mu a h k p q lam iters (out : float array) =
  let f = eccentric_longitude lam h k iters in
  let sf = Float.sin f and cf = Float.cos f in
  let e2 = (h *. h) +. (k *. k) in
  let beta = 1.0 /. (1.0 +. Float.sqrt (1.0 -. e2)) in
  let x1 = a *. (((1.0 -. (h *. h *. beta)) *. cf) +. (h *. k *. beta *. sf) -. k) in
  let y1 = a *. (((1.0 -. (k *. k *. beta)) *. sf) +. (h *. k *. beta *. cf) -. h) in
  let n = Float.sqrt (mu /. (a *. a *. a)) in
  let r = a *. (1.0 -. (k *. cf) -. (h *. sf)) in
  let w = n *. a *. a /. r in
  let vx1 = w *. ((h *. k *. beta *. cf) -. ((1.0 -. (h *. h *. beta)) *. sf)) in
  let vy1 = w *. (((1.0 -. (k *. k *. beta)) *. cf) -. (h *. k *. beta *. sf)) in
  let s = 1.0 /. (1.0 +. (p *. p) +. (q *. q)) in
  let fx = s *. (1.0 -. (p *. p) +. (q *. q)) and fy = s *. 2.0 *. p *. q and fz = s *. -2.0 *. p in
  let gx = s *. 2.0 *. p *. q and gy = s *. (1.0 +. (p *. p) -. (q *. q)) and gz = s *. 2.0 *. q in
  Array.unsafe_set out 0 ((x1 *. fx) +. (y1 *. gx));
  Array.unsafe_set out 1 ((x1 *. fy) +. (y1 *. gy));
  Array.unsafe_set out 2 ((x1 *. fz) +. (y1 *. gz));
  Array.unsafe_set out 3 ((vx1 *. fx) +. (vy1 *. gx));
  Array.unsafe_set out 4 ((vx1 *. fy) +. (vy1 *. gy));
  Array.unsafe_set out 5 ((vx1 *. fz) +. (vy1 *. gz))

(** Equinoctial elements [| a; h; k; p; q; λ |] of a state ([Spec.Orbit.elements_of_state]). *)
let elements_of_state mu (s : float array) =
  let x = s.(0) and y = s.(1) and z = s.(2) and vx = s.(3) and vy = s.(4) and vz = s.(5) in
  let r = Float.sqrt ((x *. x) +. (y *. y) +. (z *. z)) in
  let v2 = (vx *. vx) +. (vy *. vy) +. (vz *. vz) in
  let a = 1.0 /. ((2.0 /. r) -. (v2 /. mu)) in
  let hx = (y *. vz) -. (z *. vy) and hy = (z *. vx) -. (x *. vz) and hz = (x *. vy) -. (y *. vx) in
  let hn = Float.sqrt ((hx *. hx) +. (hy *. hy) +. (hz *. hz)) in
  let wx = hx /. hn and wy = hy /. hn and wz = hz /. hn in
  let p = wx /. (1.0 +. wz) and q = -.wy /. (1.0 +. wz) in
  let b = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  basis p q b;
  (* eccentricity vector (v × h)/μ − r/|r| *)
  let ex = (((vy *. hz) -. (vz *. hy)) /. mu) -. (x /. r)
  and ey = (((vz *. hx) -. (vx *. hz)) /. mu) -. (y /. r)
  and ez = (((vx *. hy) -. (vy *. hx)) /. mu) -. (z /. r) in
  let k = (ex *. b.(0)) +. (ey *. b.(1)) +. (ez *. b.(2)) in
  let h = (ex *. b.(3)) +. (ey *. b.(4)) +. (ez *. b.(5)) in
  let x1 = (x *. b.(0)) +. (y *. b.(1)) +. (z *. b.(2)) in
  let y1 = (x *. b.(3)) +. (y *. b.(4)) +. (z *. b.(5)) in
  let e2 = (h *. h) +. (k *. k) in
  let beta = 1.0 /. (1.0 +. Float.sqrt (1.0 -. e2)) in
  let den = a *. Float.sqrt (1.0 -. e2) in
  let sf = h +. ((((1.0 -. (h *. h *. beta)) *. y1) -. (h *. k *. beta *. x1)) /. den) in
  let cf = k +. ((((1.0 -. (k *. k *. beta)) *. x1) -. (h *. k *. beta *. y1)) /. den) in
  let f = Float.atan2 sf cf in
  let lam = f +. (h *. Float.cos f) -. (k *. Float.sin f) in
  [| a; h; k; p; q; lam |]
