(* Stage D of module 4 (Spec.Frames): derives the precession, obliquity, nutation and sidereal-time
   polynomials and series from the oracle of Spec.Dynamics. Deterministic in the inputs; reads no
   reference data. Emits frames_data.ml on stdout and a derivation log on stderr.

   1. Pass 1 (±60 years, axis = ICRF pole) measures the nutation offset of the spin axis at J2000;
      pass 2 (±1000 years) starts the axis on the true pole whose mean pole is the J2000 mean pole
      (ICRF pole displaced by the IERS frame bias), so the mean pole of date is consistent.
   2. Mean ecliptic pole Ē(t): polynomial part of the Earth–Moon barycentre's barycentric orbital
      angular momentum direction (IAU 2006 definition of the ecliptic).
   3. Fundamental arguments l, l′, F, D, Ω: polynomial parts of the oracle's osculating lunar and
      solar elements measured in the mean ecliptic and equinox of date.
   4. True pole angles ψ, ε (Fukushima–Williams, from GCRS pole p, J2000 ecliptic pole e, Ē and the
      true pole k): polynomial (precession ψ̄, ε_A) + periodic terms in the arguments (nutation
      Δψ, Δε), lines found by FFT and identified as integer argument combinations, fitted jointly.
   5. GMST − ERA: the equation of the origins along the oracle's true pole (CIO locator s by
      integration) plus the equation of the equinoxes; its polynomial part.
   6. Non-rigid Earth: each nutation term (rigid Earth, angular momentum axis) is split into its
      prograde and retrograde circular motions, taken to the rigid figure axis and through the
      transfer function of Mathews, Herring & Buffett (2002, eq. 42) to the real Earth's figure
      axis, and recombined (Spec.Frames.circular, figureFromMomentum, transfer,
      recombine_circular). *)

module D = Celestine_oracle.Dynamics
module F = Celestine_gen.Fit
module I = Celestine_inputs.Earth_rotation

let arcsec = Float.pi /. 648000.0
let log fmt = Printf.eprintf (fmt ^^ "\n%!")
let dot a b = (a.(0) *. b.(0)) +. (a.(1) *. b.(1)) +. (a.(2) *. b.(2))
let cross a b = [| (a.(1) *. b.(2)) -. (a.(2) *. b.(1)); (a.(2) *. b.(0)) -. (a.(0) *. b.(2)); (a.(0) *. b.(1)) -. (a.(1) *. b.(0)) |]
let unit a = let n = Float.sqrt (dot a a) in Array.map (fun x -> x /. n) a

(* signed angle at vertex [a] from [b] to [c], about [a] *)
let vertex a b c = Float.atan2 (dot a (cross b c)) (dot b c -. (dot a b *. dot a c))
let arc a b = Float.atan2 (Float.sqrt (dot (cross a b) (cross a b))) (dot a b)

type samples = {
  t : float array; (* TDB days from J2000 *)
  k : float array array; (* true spin axis *)
  n : float array array; (* EMB barycentric orbital angular momentum direction *)
  moon : float array array; (* geocentric r, v of the Moon *)
  emb : float array array; (* heliocentric r, v of the EMB *)
}

let sample sys ~axis ~years ~every =
  let h = 0.0625 in
  let steps = int_of_float (years *. 365.25 /. h) in
  let per = int_of_float (every /. h) in
  let earth = D.index sys "Earth" and moon = D.index sys "Moon" in
  let fe = sys.D.gm.(earth) /. (sys.D.gm.(earth) +. sys.D.gm.(moon)) in
  let rows = ref [] in
  let visit h s p v k =
    if s mod per = 0 && not (s = 0 && h < 0.0) then begin
      let g i = p.((3 * moon) + i) -. p.((3 * earth) + i) and gv i = v.((3 * moon) + i) -. v.((3 * earth) + i) in
      let br i = (fe *. p.((3 * earth) + i)) +. ((1.0 -. fe) *. p.((3 * moon) + i)) in
      let bv i = (fe *. v.((3 * earth) + i)) +. ((1.0 -. fe) *. v.((3 * moon) + i)) in
      let r = Array.init 3 br and u = Array.init 3 bv in
      let hr = Array.init 3 (fun i -> br i -. p.(i)) and hv = Array.init 3 (fun i -> bv i -. v.(i)) in
      rows :=
        ( float_of_int s *. h,
          Array.copy k,
          unit (cross r u),
          Array.init 6 (fun i -> if i < 3 then g i else gv (i - 3)),
          Array.append hr hv )
        :: !rows
    end
  in
  D.integrate ~axis sys ~h ~steps (visit h);
  D.integrate ~axis sys ~h:(-.h) ~steps (visit (-.h));
  let rows = Array.of_list !rows in
  Array.sort (fun (a, _, _, _, _) (b, _, _, _, _) -> compare a b) rows;
  {
    t = Array.map (fun (t, _, _, _, _) -> t) rows;
    k = Array.map (fun (_, k, _, _, _) -> k) rows;
    n = Array.map (fun (_, _, n, _, _) -> n) rows;
    moon = Array.map (fun (_, _, _, m, _) -> m) rows;
    emb = Array.map (fun (_, _, _, _, e) -> e) rows;
  }

(* polynomial (Legendre on T/scale, degree d) least squares; returns power coefficients in T *)
let poly_fit ~d ~scale ts ys =
  let c = F.least_squares (d + 1) (fun t out -> F.legendre d (t /. 36525.0 /. scale) out 0) ts ys in
  F.legendre_to_power d scale c

let centuries t = t /. 36525.0

(* osculating elements in a frame with pole z and origin x: (λ mean longitude, ϖ, Ω) *)
let elements mu (rv : float array) z x =
  let y = cross z x in
  let r = [| dot [| rv.(0); rv.(1); rv.(2) |] x; dot [| rv.(0); rv.(1); rv.(2) |] y; dot [| rv.(0); rv.(1); rv.(2) |] z |] in
  let v = [| dot [| rv.(3); rv.(4); rv.(5) |] x; dot [| rv.(3); rv.(4); rv.(5) |] y; dot [| rv.(3); rv.(4); rv.(5) |] z |] in
  let h = cross r v in
  let node = Float.atan2 h.(0) (-.h.(1)) in
  let rn = Float.sqrt (dot r r) in
  let vh = cross v h in
  let e = Array.init 3 (fun i -> (vh.(i) /. mu) -. (r.(i) /. rn)) in
  let ecc = Float.sqrt (dot e e) in
  let hu = unit h in
  (* longitude of perihelion: node + argument of perihelion, measured in the plane *)
  let nvec = [| Float.cos node; Float.sin node; 0.0 |] in
  let omega = Float.atan2 (dot hu (cross nvec e)) (dot nvec e) in
  let f = Float.atan2 (dot hu (cross e r)) (dot e r) in
  let ea = 2.0 *. Float.atan (Float.sqrt ((1.0 -. ecc) /. (1.0 +. ecc)) *. Float.tan (f /. 2.0)) in
  let m = ea -. (ecc *. Float.sin ea) in
  let varpi = node +. omega in
  (varpi +. m, varpi, node)

let multiplier_candidates () =
  let r = ref [] in
  for a = -4 to 4 do for b = -2 to 2 do for c = -4 to 4 do for d = -4 to 4 do for e = -4 to 4 do
    let s = abs a + abs b + abs c + abs d + abs e in
    if s > 0 && s <= 6 then r := [| a; b; c; d; e |] :: !r
  done done done done done;
  !r

let rate (args : float array array) m =
  let r = ref 0.0 in
  Array.iteri (fun i k -> r := !r +. (float_of_int k *. args.(i).(1))) m;
  !r

let angle (args : float array array) m tc =
  let r = ref 0.0 in
  Array.iteri (fun i k -> if k <> 0 then r := !r +. (float_of_int k *. F.horner args.(i) tc)) m;
  !r

(* FFT peak search on a uniformly sampled residual; returns (rate rad/cy, amplitude) of lines
   above [floor] *)
let peaks ~step_days ~floor (r : float array) =
  let n = Array.length r in
  let m = ref 1 in
  while !m < n do m := !m * 2 done;
  let re = Array.make !m 0.0 and im = Array.make !m 0.0 in
  let wsum = ref 0.0 in
  for i = 0 to n - 1 do
    let w = 0.5 -. (0.5 *. Float.cos (2.0 *. Float.pi *. float_of_int i /. float_of_int (n - 1))) in
    re.(i) <- r.(i) *. w;
    wsum := !wsum +. w
  done;
  F.fft re im;
  let mag j = Float.sqrt ((re.(j) *. re.(j)) +. (im.(j) *. im.(j))) *. 2.0 /. !wsum in
  let found = ref [] in
  for j = 2 to (!m / 2) - 2 do
    let a = mag j in
    if a > floor && a >= mag (j - 1) && a >= mag (j + 1) then
      found := (2.0 *. Float.pi *. float_of_int j /. (float_of_int !m *. step_days) *. 36525.0, a) :: !found
  done;
  (!found, 2.0 *. Float.pi /. (float_of_int !m *. step_days) *. 36525.0)

(* |Σ r(t) e^{−iωt} w(t)| over uniformly spaced samples (Hann window), by the rotation recurrence *)
let projection ~step_days (r : float array) w =
  let n = Array.length r in
  let a = w /. 36525.0 *. step_days in
  let cr = Float.cos a and ci = -.Float.sin a in
  let zr = ref 1.0 and zi = ref 0.0 and sr = ref 0.0 and si = ref 0.0 in
  for i = 0 to n - 1 do
    let h = 0.5 -. (0.5 *. Float.cos (2.0 *. Float.pi *. float_of_int i /. float_of_int (n - 1))) in
    sr := !sr +. (h *. r.(i) *. !zr);
    si := !si +. (h *. r.(i) *. !zi);
    let nr = (!zr *. cr) -. (!zi *. ci) in
    zi := (!zr *. ci) +. (!zi *. cr);
    zr := nr
  done;
  Float.sqrt ((!sr *. !sr) +. (!si *. !si))

(* refine a line's rate within ±1 bin by golden-section maximisation of the projection *)
let refine ~step_days r (w, a) bin =
  let f x = projection ~step_days r x in
  let g = (Float.sqrt 5.0 -. 1.0) /. 2.0 in
  let lo = ref (w -. bin) and hi = ref (w +. bin) in
  for _ = 1 to 30 do
    let x1 = !hi -. (g *. (!hi -. !lo)) and x2 = !lo +. (g *. (!hi -. !lo)) in
    if f x1 > f x2 then hi := x2 else lo := x1
  done;
  (0.5 *. (!lo +. !hi), a)

(* identify a line with the candidate whose |rate| is nearest, within [tol] *)
let identify args candidates (w, _) tol =
  let best = ref None in
  List.iter
    (fun m ->
      let r = rate args m in
      let d = Float.abs (Float.abs r -. w) in
      if d <= tol then begin
        let m = if r < 0.0 then Array.map (fun k -> -k) m else m in
        match !best with
        | Some (_, bd) when bd <= d -> ()
        | _ -> best := Some (m, d)
      end)
    candidates;
  Option.map fst !best

type analysis = {
  ebar : float array array;
  args : float array array; (* l, l', F, D, Ω: power coefficients, radians, in T *)
  psi : float array;
  eps : float array;
  gam : float array;
  phi : float array;
  terms : (int array * float array) list; (* [ps; pst; pc; ec; ect; es] radians *)
  kbar0 : float array;
  k0 : float array;
  gmst : float array; (* GMST − ERA, radians, in T *)
  psi_residual : float; (* max |fit residual| of ψ, ε (radians) *)
  eps_residual : float;
  gmst_residual : float;
}

let analyse ~d ~mu_moon ~mu_emb ~floor s =
  let n = Array.length s.t in
  let ts = s.t in
  let step_days = ts.(1) -. ts.(0) in
  let p = [| 0.0; 0.0; 1.0 |] in
  let ebar = Array.init 3 (fun i -> poly_fit ~d ~scale:10.0 ts (Array.map (fun v -> v.(i)) s.n)) in
  let ebar_at t = unit (Array.init 3 (fun i -> F.horner ebar.(i) (centuries t))) in
  let kpoly = Array.init 3 (fun i -> poly_fit ~d ~scale:10.0 ts (Array.map (fun v -> v.(i)) s.k)) in
  let kbar_at t = unit (Array.init 3 (fun i -> F.horner kpoly.(i) (centuries t))) in
  (* arguments *)
  let lm = Array.make n 0.0 and pm = Array.make n 0.0 and om = Array.make n 0.0 in
  let le = Array.make n 0.0 and pe = Array.make n 0.0 in
  Array.iteri
    (fun i t ->
      let z = ebar_at t in
      let x = unit (cross (kbar_at t) z) in
      let a, b, c = elements mu_moon s.moon.(i) z x in
      lm.(i) <- a; pm.(i) <- b; om.(i) <- c;
      let a, b, _ = elements mu_emb s.emb.(i) z x in
      le.(i) <- a; pe.(i) <- b)
    ts;
  let fit_angle a = poly_fit ~d:4 ~scale:10.0 ts (F.unwrap a) in
  let lm = fit_angle lm and pm = fit_angle pm and om = fit_angle om in
  let le = fit_angle le and pe = fit_angle pe in
  let sub a b = Array.mapi (fun i x -> x -. b.(i)) a in
  let lsun = Array.mapi (fun i x -> if i = 0 then x +. Float.pi else x) le in
  let args = [| sub lm pm; sub le pe; sub lm om; sub lm lsun; om |] in
  (* Fukushima–Williams angles of the true pole *)
  let psi_t = Array.make n 0.0 and eps_t = Array.make n 0.0 in
  let gam = Array.make n 0.0 and phi = Array.make n 0.0 in
  Array.iteri
    (fun i t ->
      let e = ebar_at t in
      (* γ̄: right ascension (from the GCRS x-axis) of the node of the ecliptic of date on the
         GCRS equator, the axis R3(γ̄) brings to x before R1(φ̄) *)
      let node = cross p e in
      gam.(i) <- Float.atan2 node.(1) node.(0);
      phi.(i) <- arc p e;
      (* Fukushima–Williams ψ: from the pole p to the pole of date, measured at Ē, positive in the
         direction of precession *)
      psi_t.(i) <- vertex e s.k.(i) p;
      eps_t.(i) <- arc e s.k.(i))
    ts;
  let psi_t = F.unwrap psi_t in
  let gam_c = poly_fit ~d ~scale:10.0 ts gam and phi_c = poly_fit ~d ~scale:10.0 ts phi in
  (* polynomial + periodic fit with FFT line search, two rounds *)
  let candidates = multiplier_candidates () in
  let fit_series terms =
    let m = List.length terms in
    let nb = d + 1 + (3 * m) in
    let basis (kind : [ `Psi | `Eps ]) t out =
      let tc = centuries t in
      F.legendre d (tc /. 10.0) out 0;
      List.iteri
        (fun j mult ->
          let th = angle args mult tc in
          let o = d + 1 + (3 * j) in
          match kind with
          | `Psi -> out.(o) <- Float.sin th; out.(o + 1) <- tc *. Float.sin th; out.(o + 2) <- Float.cos th
          | `Eps -> out.(o) <- Float.cos th; out.(o + 1) <- tc *. Float.cos th; out.(o + 2) <- Float.sin th)
        terms
    in
    let cp = F.least_squares nb (basis `Psi) ts psi_t in
    let ce = F.least_squares nb (basis `Eps) ts eps_t in
    let eval kind c t =
      let out = Array.make nb 0.0 in
      basis kind t out;
      let r = ref 0.0 in
      Array.iteri (fun i v -> r := !r +. (v *. c.(i))) out;
      !r
    in
    let rp = Array.mapi (fun i t -> psi_t.(i) -. eval `Psi cp t) ts in
    let re = Array.mapi (fun i t -> eps_t.(i) -. eval `Eps ce t) ts in
    (cp, ce, rp, re)
  in
  let terms = ref [] in
  let result = ref (fit_series []) in
  for round = 1 to 4 do
    let _, _, rp, re = !result in
    let lp, bin = peaks ~step_days ~floor rp in
    let le, _ = peaks ~step_days ~floor re in
    let lp = List.map (fun l -> refine ~step_days rp l bin) lp in
    let le = List.map (fun l -> refine ~step_days re l bin) le in
    let added = ref 0 in
    List.iter
      (fun line ->
        match identify args candidates line (0.25 *. bin) with
        | Some m when not (List.exists (fun x -> x = m) !terms) -> terms := !terms @ [ m ]; incr added
        | _ -> ())
      (List.sort (fun (_, a) (_, b) -> compare b a) (lp @ le));
    log "frames: round %d: %d lines, %d new terms (total %d)" round (List.length lp + List.length le) !added
      (List.length !terms);
    if !added > 0 then result := fit_series !terms
  done;
  let cp, ce, rp, re = !result in
  let maxabs a = Array.fold_left (fun m x -> Float.max m (Float.abs x)) 0.0 a in
  (* diagnostics: where the residual lives and which lines remain *)
  let worst = ref 0 in
  Array.iteri (fun i x -> if Float.abs x > Float.abs rp.(!worst) then worst := i) rp;
  log "frames: max ψ residual %.4f″ at year %.1f" (rp.(!worst) /. arcsec) (2000.0 +. (ts.(!worst) /. 365.25));
  let lp, bin = peaks ~step_days ~floor rp in
  List.iteri
    (fun i (w, a) ->
      if i < 8 then
        log "frames:   remaining line %.3f rad/cy (period %.2f d) amplitude %.4f″ identified=%b" w
          (2.0 *. Float.pi /. w *. 36525.0) (a /. arcsec)
          (identify args candidates (w, a) (1.5 *. bin) <> None))
    (List.sort (fun (_, a) (_, b) -> compare b a) lp);
  let psi = F.legendre_to_power d 10.0 (Array.sub cp 0 (d + 1)) in
  let eps = F.legendre_to_power d 10.0 (Array.sub ce 0 (d + 1)) in
  let terms =
    List.mapi
      (fun j m ->
        let o = d + 1 + (3 * j) in
        (m, [| cp.(o); cp.(o + 1); cp.(o + 2); ce.(o); ce.(o + 1); ce.(o + 2) |]))
      !terms
  in
  (* mean pole at J2000 from ψ̄(0), ε_A(0) about Ē(0) *)
  let place e psi eps =
    let u1 = unit (Array.init 3 (fun i -> p.(i) -. (dot p e *. e.(i)))) in
    let u2 = cross e u1 in
    Array.init 3 (fun i -> (Float.cos eps *. e.(i)) +. (Float.sin eps *. ((Float.cos psi *. u1.(i)) +. (Float.sin psi *. u2.(i)))))
  in
  (* psi_t is measured from the pole of date to p, so place the mean pole at −ψ̄ *)
  let kbar0 = place (ebar_at 0.0) (-.F.horner psi 0.0) (F.horner eps 0.0) in
  let i0 = ref 0 in
  Array.iteri (fun i t -> if Float.abs t < Float.abs ts.(!i0) then i0 := i) ts;
  (* GMST − ERA = −EO − EE along the true pole *)
  let xs = Array.map (fun k -> k.(0)) s.k and ys = Array.map (fun k -> k.(1)) s.k in
  let sdot = Array.init n (fun i ->
    let j0 = max 0 (i - 1) and j1 = min (n - 1) (i + 1) in
    let dt = ts.(j1) -. ts.(j0) in
    let xd = (xs.(j1) -. xs.(j0)) /. dt and yd = (ys.(j1) -. ys.(j0)) /. dt in
    -.((xs.(i) *. yd) -. (ys.(i) *. xd)) /. (1.0 +. s.k.(i).(2))) in
  let sloc = Array.make n 0.0 in
  let s0 = 94e-6 *. arcsec in
  sloc.(!i0) <- s0;
  for i = !i0 + 1 to n - 1 do sloc.(i) <- sloc.(i - 1) +. (0.5 *. (sdot.(i) +. sdot.(i - 1)) *. (ts.(i) -. ts.(i - 1))) done;
  for i = !i0 - 1 downto 0 do sloc.(i) <- sloc.(i + 1) -. (0.5 *. (sdot.(i) +. sdot.(i + 1)) *. (ts.(i + 1) -. ts.(i))) done;
  let q = Array.mapi
    (fun i t ->
      let k = s.k.(i) in
      let e = ebar_at t in
      let x = unit (cross k e) in
      let y = cross k x in
      let rnpb r c = (match r with 0 -> x | 1 -> y | _ -> k).(c) in
      let xx = rnpb 2 0 in
      let ax = xx /. (1.0 +. rnpb 2 2) in
      let xs' = 1.0 -. (ax *. xx) and ys' = -.(ax *. rnpb 2 1) and zs' = -.xx in
      let pp = (rnpb 0 0 *. xs') +. (rnpb 0 1 *. ys') +. (rnpb 0 2 *. zs') in
      let qq = (rnpb 1 0 *. xs') +. (rnpb 1 1 *. ys') +. (rnpb 1 2 *. zs') in
      let eo = sloc.(i) -. Float.atan2 qq pp in
      let tc = centuries t in
      let dpsi = psi_t.(i) -. F.horner psi tc in
      -.eo -. (dpsi *. Float.cos (F.horner eps tc)))
    ts in
  let q = F.unwrap q in
  let gmst = poly_fit ~d ~scale:10.0 ts q in
  let gres = maxabs (Array.mapi (fun i t -> q.(i) -. F.horner gmst (centuries t)) ts) in
  { ebar; args; psi; eps; gam = gam_c; phi = phi_c; terms; kbar0; k0 = s.k.(!i0); gmst;
    psi_residual = maxabs rp; eps_residual = maxabs re; gmst_residual = gres }

let () =
  let sys = D.read Sys.argv.(1) in
  let mu_moon = sys.D.gm.(D.index sys "Earth") +. sys.D.gm.(D.index sys "Moon") in
  let mu_emb = sys.D.gm.(0) +. mu_moon in
  let target = unit [| I.frame_bias_xi0 *. arcsec; I.frame_bias_eta0 *. arcsec; 1.0 |] in
  (* pass 1 *)
  let s1 = sample sys ~axis:[| 0.0; 0.0; 1.0 |] ~years:200.0 ~every:2.0 in
  let a1 = analyse ~d:4 ~mu_moon ~mu_emb ~floor:(2e-4 *. arcsec) s1 in
  let axis = unit (Array.init 3 (fun i -> a1.k0.(i) +. target.(i) -. a1.kbar0.(i))) in
  log "frames: pass 1 mean pole offset from target %.4f″; true-minus-mean at J2000 %.3f″"
    (arc a1.kbar0 target /. arcsec) (arc a1.k0 a1.kbar0 /. arcsec);
  (* pass 2 *)
  let years = try float_of_string Sys.argv.(2) with _ -> 1000.0 in
  let s2 = sample sys ~axis ~years ~every:2.0 in
  let a = analyse ~d:6 ~mu_moon ~mu_emb ~floor:(3e-4 *. arcsec) s2 in
  log "frames: pass 2 mean pole offset from target %.4f″; %d nutation terms; residual ψ %.4f″ ε %.4f″ GMST %.4f″"
    (arc a.kbar0 target /. arcsec) (List.length a.terms) (a.psi_residual /. arcsec)
    (a.eps_residual /. arcsec) (a.gmst_residual /. arcsec);
  (* 6. non-rigid Earth (Spec.Frames.transfer). The oracle integrates the angular momentum axis of
     a rigid Earth whose ellipticity is the real Earth's (H from VLBI, e_R = H/(1 − H) = (C − A)/A),
     so N₀ = H_d/H_dR is MHB's e/(1 + e) over our H, one to 1e-8. Per circular component of
     frequency ω (cycles per sidereal day in space, positive prograde): figure axis = momentum
     axis / (1 − (A/C) ω) (Spec.Frames.figureFromMomentum), then × T(ω − 1). *)
  let h = I.earth_dynamical_ellipticity in
  let e_r = h /. (1.0 -. h) and ac = 1.0 -. h in
  let n0 = I.mhb_ellipticity /. (1.0 +. I.mhb_ellipticity) /. h in
  let cmul (a, b) (c, d) = ((a *. c) -. (b *. d), (a *. d) +. (b *. c)) in
  let cdiv (a, b) (c, d) = let n = (c *. c) +. (d *. d) in (((a *. c) +. (b *. d)) /. n, ((b *. c) -. (a *. d)) /. n) in
  let transfer sigma =
    let rho = Array.fold_left (fun (r, i) ((sr, si), q) -> let (a, b) = cdiv q (sigma -. sr, -.si) in (r +. a, i +. b))
        I.mhb_q0 (Array.map2 (fun s q -> (s, q)) I.mhb_s I.mhb_q) in
    let k = (e_r -. sigma) /. (e_r +. 1.0) *. n0 in
    (k *. (1.0 +. ((1.0 +. sigma) *. fst rho)), k *. (1.0 +. sigma) *. snd rho)
  in
  let factor w = let (fr, fi) = transfer (w -. 1.0) in (fr /. (1.0 -. (ac *. w)), fi /. (1.0 -. (ac *. w))) in
  let sin_eps = Float.sin a.eps.(0) in
  let spin_per_century = I.earth_spin *. 86400.0 *. 36525.0 in
  let dropped_quadrature = ref 0.0 in
  let terms =
    List.map
      (fun (m, c) ->
        let w = rate a.args m /. spin_per_century in
        let fp = factor w and fm = factor (-.w) in
        (* Spec.Frames.prograde, retrograde, recombine *)
        let go ps pc ec es =
          let pp = cmul fp ((es +. (sin_eps *. pc)) /. 2.0, (ec -. (sin_eps *. ps)) /. 2.0) in
          let pm = cmul fm (((sin_eps *. pc) -. es) /. 2.0, ((sin_eps *. ps) +. ec) /. 2.0) in
          ((snd pm -. snd pp) /. sin_eps, (fst pp +. fst pm) /. sin_eps, snd pp +. snd pm, fst pp -. fst pm)
        in
        let ps, pc, ec, es = go c.(0) c.(2) c.(3) c.(5) in
        (* the T-modulated parts are in phase; their (sub-µas) quadrature parts are dropped *)
        let pst, pct, ect, est = go c.(1) 0.0 c.(4) 0.0 in
        dropped_quadrature := Float.max !dropped_quadrature (10.0 *. Float.max (Float.abs pct) (Float.abs est));
        (m, [| ps; pst; pc; ec; ect; es |]))
      a.terms
  in
  let show (m, c) = Printf.sprintf "[%s] Δψ %.4f″ Δε %.4f″" (String.concat " " (Array.to_list (Array.map string_of_int m))) (c.(0) /. arcsec) (c.(3) /. arcsec) in
  (match (a.terms, terms) with
   | r :: _, n :: _ -> log "frames: non-rigid (N₀ − 1 = %.2e): largest term rigid %s → %s" (n0 -. 1.0) (show r) (show n)
   | _ -> ());
  log "frames: dropped quadrature of T-modulated terms at |T| = 10: %.2e″" (!dropped_quadrature /. arcsec);
  let a = { a with terms } in
  (* truncation by the proven bound (Spec.Frames.truncation_bound): keep terms, largest first,
     until the dropped amplitudes (T-terms at |T| = 10) sum below the tolerance in Δψ and Δε *)
  let tol = 0.003 *. arcsec in
  let size (_, c) = Float.max (Float.abs c.(0) +. (10.0 *. Float.abs c.(1)) +. Float.abs c.(2))
                              (Float.abs c.(3) +. (10.0 *. Float.abs c.(4)) +. Float.abs c.(5)) in
  let sorted = List.sort (fun a b -> compare (size b) (size a)) a.terms in
  let dropped_psi = ref 0.0 and dropped_eps = ref 0.0 in
  let rev = List.rev sorted in
  let dropped = ref [] in
  List.iter
    (fun ((_, c) as t) ->
      let dp = Float.abs c.(0) +. (10.0 *. Float.abs c.(1)) +. Float.abs c.(2)
      and de = Float.abs c.(3) +. (10.0 *. Float.abs c.(4)) +. Float.abs c.(5) in
      if !dropped_psi +. dp <= tol && !dropped_eps +. de <= tol then begin
        dropped_psi := !dropped_psi +. dp; dropped_eps := !dropped_eps +. de; dropped := t :: !dropped
      end)
    rev;
  let kept = List.filter (fun t -> not (List.memq t !dropped)) sorted in
  log "frames: kept %d of %d nutation terms; truncation bound Δψ %.4f″ Δε %.4f″" (List.length kept)
    (List.length sorted) (!dropped_psi /. arcsec) (!dropped_eps /. arcsec);
  let a = { a with terms = kept } in
  let lit x =
    let s = Printf.sprintf "%.17g" x in
    if String.contains s '.' || String.contains s 'e' || String.contains s 'n' then s else s ^ "."
  in
  let arr name c =
    Printf.printf "let %s = [| %s |]\n" name (String.concat "; " (Array.to_list (Array.map (fun x -> lit (x /. arcsec)) c)))
  in
  print_string "(* Generated by ocaml/gen/frames_gen.ml from the oracle of Spec.Dynamics (Spec.Frames). Do not\n   edit. Polynomials: ascending powers of T (Julian centuries TDB from J2000), arcseconds. *)\n\n";
  Printf.printf "(* spin axis at J2000 used for the oracle run (true pole whose mean pole is the J2000 mean pole) *)\nlet initial_axis = [| %s |]\n" (String.concat "; " (Array.to_list (Array.map (Printf.sprintf "%.17g") axis)));
  arr "obliquity" a.eps;
  arr "fw_gamma" a.gam;
  arr "fw_phi" a.phi;
  arr "fw_psi" a.psi;
  arr "gmst" a.gmst;
  (* constant terms reduced modulo one turn *)
  let turn = 2.0 *. Float.pi in
  Array.iteri
    (fun i c ->
      let c = Array.copy c in
      c.(0) <- Float.rem c.(0) turn;
      if c.(0) < 0.0 then c.(0) <- c.(0) +. turn;
      arr (List.nth [ "arg_l"; "arg_lp"; "arg_f"; "arg_d"; "arg_om" ] i) c)
    a.args;
  Printf.printf "let truncation_psi = %s\nlet truncation_eps = %s\nlet fit_residual_psi = %s\nlet fit_residual_eps = %s\nlet fit_residual_gmst = %s\n"
    (lit (!dropped_psi /. arcsec)) (lit (!dropped_eps /. arcsec)) (lit (a.psi_residual /. arcsec))
    (lit (a.eps_residual /. arcsec)) (lit (a.gmst_residual /. arcsec));
  (* polynomials as straight-line functions with literal coefficients in their output units
     (degrees or radians), Estrin's scheme (Spec.Numerics.horner_eq) *)
  let poly_fun name scale (c : float array) =
    let k i = lit (c.(i) /. arcsec *. scale) in
    let d = Array.length c - 1 in
    if d = 6 then
      Printf.printf "let %s t =\n  let t2 = t *. t in\n  let t4 = t2 *. t2 in\n  (%s +. (%s *. t)) +. (t2 *. (%s +. (%s *. t))) +. (t4 *. (%s +. (%s *. t) +. (%s *. t2)))\n"
        name (k 0) (k 1) (k 2) (k 3) (k 4) (k 5) (k 6)
    else if d = 4 then
      Printf.printf "let %s t =\n  let t2 = t *. t in\n  (%s +. (%s *. t)) +. (t2 *. (%s +. (%s *. t) +. (%s *. t2)))\n"
        name (k 0) (k 1) (k 2) (k 3) (k 4)
    else failwith "poly_fun degree"
  in
  let deg = 1.0 /. 3600.0 and rad = Float.pi /. 648000.0 in
  poly_fun "obliquity_deg" deg a.eps;
  poly_fun "gmst_minus_era_deg" deg a.gmst;
  Array.iteri (fun i c ->
    let c = Array.copy c in
    c.(0) <- Float.rem c.(0) (2.0 *. Float.pi);
    poly_fun (List.nth [ "arg_l_rad"; "arg_lp_rad"; "arg_f_rad"; "arg_d_rad"; "arg_om_rad" ] i) rad c) a.args;
  (* straight-line evaluation of the kept series: powers of e^{i a_j} by products, each term by a
     chain of complex products (Spec.Numerics.sinCosMul, Spec.Frames.combination); no loops *)
  let names = [| "l"; "lp"; "f"; "d"; "om" |] in
  let buf = Buffer.create 65536 in
  let pr fmt = Printf.bprintf buf fmt in
  pr "\n(* Generated straight-line nutation series: sines and cosines of l, l', F, D, Omega and T in;\n   Delta psi and Delta epsilon (arcsec) out. *)\ntype series = { dpsi : float; deps : float }\n\n";
  pr "let nutation_series t sl cl slp clp sf cf sd cd som com =\n";
  let needed = Array.make_matrix 5 5 false in
  List.iter (fun (m, _) -> Array.iteri (fun j k -> if k <> 0 then needed.(j).(abs k) <- true) m) a.terms;
  Array.iteri
    (fun j nm ->
      let maxk = ref 0 in
      Array.iteri (fun k b -> if b then maxk := k) needed.(j);
      if !maxk >= 2 then pr "  let s%s2 = 2.0 *. s%s *. c%s and c%s2 = (c%s *. c%s) -. (s%s *. s%s) in\n" nm nm nm nm nm nm nm nm;
      if !maxk >= 3 then pr "  let s%s3 = (s%s2 *. c%s) +. (c%s2 *. s%s) and c%s3 = (c%s2 *. c%s) -. (s%s2 *. s%s) in\n" nm nm nm nm nm nm nm nm nm nm;
      if !maxk >= 4 then pr "  let s%s4 = 2.0 *. s%s2 *. c%s2 and c%s4 = (c%s2 *. c%s2) -. (s%s2 *. s%s2) in\n" nm nm nm nm nm nm nm nm)
    names;
  let base j k = let nm = names.(j) in if k = 1 then ("s" ^ nm, "c" ^ nm) else (Printf.sprintf "s%s%d" nm k, Printf.sprintf "c%s%d" nm k) in
  let psi_terms = Buffer.create 4096 and eps_terms = Buffer.create 4096 in
  List.iteri
    (fun i (m, c) ->
      let first = ref true in
      Array.iteri
        (fun j k ->
          if k <> 0 then begin
            let bs, bc = base j (abs k) in
            let bs = if k < 0 then "(-." ^ bs ^ ")" else bs in
            if !first then (pr "  let s%d = %s and c%d = %s in\n" i bs i bc; first := false)
            else pr "  let s%d = (s%d *. %s) +. (c%d *. %s) and c%d = (c%d *. %s) -. (s%d *. %s) in\n" i i bc i bs i i bc i bs
          end)
        m;
      let f x = lit (x /. arcsec) in
      Printf.bprintf psi_terms "    +. ((%s +. (%s *. t)) *. s%d) +. (%s *. c%d)\n" (f c.(0)) (f c.(1)) i (f c.(2)) i;
      Printf.bprintf eps_terms "    +. ((%s +. (%s *. t)) *. c%d) +. (%s *. s%d)\n" (f c.(3)) (f c.(4)) i (f c.(5)) i)
    a.terms;
  pr "  { dpsi = 0.0\n%s;\n    deps = 0.0\n%s }\n" (Buffer.contents psi_terms) (Buffer.contents eps_terms);
  Printf.printf "let nutation_terms = %d\n" (List.length a.terms);
  print_string (Buffer.contents buf);
  Printf.printf "let nutation_multipliers = [| %s |]\n"
    (String.concat "; " (List.concat_map (fun (m, _) -> Array.to_list (Array.map string_of_int m)) a.terms));
  Printf.printf "let nutation_coefficients = [| %s |]\n"
    (String.concat "; " (List.concat_map (fun (_, c) -> Array.to_list (Array.map (fun x -> lit (x /. arcsec)) c)) a.terms))
