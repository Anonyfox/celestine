(* Frequency analysis of a uniformly sampled function of our own model (Laskar's NAFF, stage D):
   repeatedly take the strongest spectral line (Hann-windowed FFT), refine its frequency far below
   one bin by maximising the windowed projection (golden section, rotation recurrence), fit its
   amplitude locally (optionally with linear-in-T modulation), subtract, and repeat; then re-fit
   every line against the residual of all others. The represented function is
     Σ (c₀ + c₁ T) cos(ν t) + (s₀ + s₁ T) sin(ν t),   t in days from J2000, T = t/36525.
   No observation data enters. *)

type line = { nu : float; (* rad/day *) c0 : float; s0 : float; c1 : float; s1 : float }

let eval_line l t =
  let tc = t /. 36525.0 in
  let a = l.nu *. t in
  ((l.c0 +. (l.c1 *. tc)) *. cos a) +. ((l.s0 +. (l.s1 *. tc)) *. sin a)

(* windowed |Σ r e^{−iνt}| over uniform samples t₀ + i·dt *)
let projection ~t0 ~dt (r : float array) nu =
  let n = Array.length r in
  let a = nu *. dt in
  let cr = cos a and ci = -.sin a in
  let a0 = nu *. t0 in
  let zr = ref (cos a0) and zi = ref (-.sin a0) and sr = ref 0.0 and si = ref 0.0 in
  let k = 2.0 *. Float.pi /. float_of_int (n - 1) in
  for i = 0 to n - 1 do
    let h = 0.5 -. (0.5 *. cos (k *. float_of_int i)) in
    let v = h *. r.(i) in
    sr := !sr +. (v *. !zr);
    si := !si +. (v *. !zi);
    let nr = (!zr *. cr) -. (!zi *. ci) in
    zi := (!zr *. ci) +. (!zi *. cr);
    zr := nr
  done;
  Float.sqrt ((!sr *. !sr) +. (!si *. !si))

let golden f lo hi iters =
  let g = (Float.sqrt 5.0 -. 1.0) /. 2.0 in
  let lo = ref lo and hi = ref hi in
  let x1 = ref (!hi -. (g *. (!hi -. !lo))) and x2 = ref (!lo +. (g *. (!hi -. !lo))) in
  let f1 = ref (f !x1) and f2 = ref (f !x2) in
  for _ = 1 to iters do
    if !f1 > !f2 then begin
      hi := !x2; x2 := !x1; f2 := !f1;
      x1 := !hi -. (g *. (!hi -. !lo)); f1 := f !x1
    end
    else begin
      lo := !x1; x1 := !x2; f1 := !f2;
      x2 := !lo +. (g *. (!hi -. !lo)); f2 := f !x2
    end
  done;
  0.5 *. (!lo +. !hi)

(* strongest lines of the Hann-windowed spectrum: (ν rad/day, approximate amplitude) *)
let spectrum_peaks ~dt (r : float array) ~count =
  let n = Array.length r in
  let m = ref 1 in
  while !m < n do m := !m * 2 done;
  let re = Array.make !m 0.0 and im = Array.make !m 0.0 in
  let wsum = ref 0.0 in
  for i = 0 to n - 1 do
    let w = 0.5 -. (0.5 *. cos (2.0 *. Float.pi *. float_of_int i /. float_of_int (n - 1))) in
    re.(i) <- r.(i) *. w;
    wsum := !wsum +. w
  done;
  Fit.fft re im;
  let mag j = Float.sqrt ((re.(j) *. re.(j)) +. (im.(j) *. im.(j))) *. 2.0 /. !wsum in
  let peaks = ref [] in
  for j = 1 to (!m / 2) - 2 do
    let a = mag j in
    if a >= mag (j - 1) && a >= mag (j + 1) then peaks := (j, a) :: !peaks
  done;
  let sorted = List.sort (fun (_, a) (_, b) -> compare b a) !peaks in
  let bin = 2.0 *. Float.pi /. (float_of_int !m *. dt) in
  (List.filteri (fun i _ -> i < count) (List.map (fun (j, a) -> (float_of_int j *. bin, a)) sorted), bin)

(* local least squares of r on {cos, sin[, T cos, T sin]} at frequency ν *)
let local_fit ~ts (r : float array) nu ~poisson =
  let m = if poisson then 4 else 2 in
  let c = Fit.least_squares m
      (fun t out ->
        let a = nu *. t and tc = t /. 36525.0 in
        out.(0) <- cos a; out.(1) <- sin a;
        if poisson then (out.(2) <- tc *. cos a; out.(3) <- tc *. sin a))
      ts r in
  if poisson then { nu; c0 = c.(0); s0 = c.(1); c1 = c.(2); s1 = c.(3) }
  else { nu; c0 = c.(0); s0 = c.(1); c1 = 0.0; s1 = 0.0 }

let subtract ts (r : float array) l sign =
  Array.iteri (fun i t -> r.(i) <- r.(i) -. (sign *. eval_line l t)) ts

let maxabs a = Array.fold_left (fun m x -> Float.max m (Float.abs x)) 0.0 a

(** Lines of [r] (modified in place to the final residual) until its max |value| is below [tol] or
    [max_lines] are taken. Lines whose amplitude × span exceeds [poisson_above] get T-modulation. *)
let analyse ~ts ~dt ~tol ~max_lines ~poisson_above (r : float array) =
  let t0 = ts.(0) in
  let lines = ref [] in
  let continue = ref true in
  while !continue do
    let peaks, bin = spectrum_peaks ~dt r ~count:8 in
    let taken = ref 0 in
    List.iter
      (fun (nu, a) ->
        if List.length !lines < max_lines && a > tol *. 0.25 then begin
          let nu = golden (projection ~t0 ~dt r) (nu -. bin) (nu +. bin) 28 in
          let l = local_fit ~ts r nu ~poisson:(a > poisson_above) in
          subtract ts r l 1.0;
          lines := l :: !lines;
          incr taken
        end)
      peaks;
    if !taken = 0 || maxabs r < tol || List.length !lines >= max_lines then continue := false
  done;
  (* re-fit sweeps: each line against the residual of all others *)
  for _ = 1 to 2 do
    lines :=
      List.map
        (fun l ->
          subtract ts r l (-1.0);
          let l' = local_fit ~ts r l.nu ~poisson:(l.c1 <> 0.0 || l.s1 <> 0.0) in
          subtract ts r l' 1.0;
          l')
        !lines
  done;
  List.rev !lines
