(* Stage D of module 5 (Spec.Ephemeris): derives, from the oracle of Spec.Dynamics, a random-access
   representation of every heliocentric body in the mean ecliptic and equinox of J2000:
     position = |K| e^ρ (cos β (cos ℓ u + sin ℓ v) + sin β w)        (Spec.Ephemeris.curvilinear)
   K = Kepler orbit (Spec.Orbit.state) of polynomial mean equinoctial elements; u, v, w its radial,
   along-track and normal unit vectors; ρ, ℓ, β = polynomial + Σ (A + A'T/10) cos θ + (B + B'T/10) sin θ,
   θ = Σ m_j λ_j an integer combination of mean longitudes.

   Which θ appear is physics: first-order perturbation theory of the body by each perturber (Gauss
   rates on the two mean Kepler orbits, 2-D Fourier transform over the mean longitudes, integrated
   term by term) names the arguments and their sidebands ±λ, ±2λ in the orbit frame; the Moon's
   Delaunay arguments carry Earth's lunar reflex. The amplitudes are least squares against the
   oracle, so second-order and three-body effects land in them; lines left in the residual are
   identified as low-order integer combinations (or sidebands of present arguments by slow ones)
   and added. Terms below a tolerance (a fraction of main's demonstrated precision, mapped to
   heliocentric) are dropped; coefficients are quantized to tolerance/20 and the shipped
   representation is re-measured on every sample. Deterministic in the inputs; reads no reference
   data. Emits ephemeris_data.ml. *)

module D = Celestine_oracle.Dynamics
module Orb = Celestine_core.Orbit
module F = Celestine_gen.Fit
module N = Celestine_gen.Naff

let arcsec = Float.pi /. 648000.0
let log fmt = Printf.eprintf (fmt ^^ "\n%!")
let deg = 4 (* Legendre degree of mean elements and residual polynomials, in u = T/10 *)
let small_deg = 4
let frac = try float_of_string (Sys.getenv "EPH_FRAC") with Not_found -> 0.03
let rounds = 3

let horner c t = Array.fold_right (fun a acc -> a +. (t *. acc)) c 0.0

(* ICRF → mean ecliptic and equinox of J2000 (module 4's Fukushima–Williams angles at T = 0) *)
let to_ecliptic =
  let g = Frames_data.fw_gamma.(0) *. arcsec and p = Frames_data.fw_phi.(0) *. arcsec
  and s = Frames_data.fw_psi.(0) *. arcsec in
  let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
  let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
  fun v -> r3 (-.s) (r1 p (r3 g v))

type kind = Planet | Small

(* bodies: oracle name, emitted name, cadence (days), heliocentric limits in arcsec (longitude,
   latitude), kind, perturbers. Limits: main's demonstrated geocentric precision (budgets.json)
   × Δ_min/r, the factor by which a heliocentric angle maps to geocentric. Earth's error enters
   every body amplified by r⊕/Δ: Venus at inferior conjunction (Δ ≈ 0.28) is the binding case,
   0.61″ × 0.28 and 0.47″ × 0.28. Small bodies: 200″, Chiron 3000″ (main's are Keplerian, degrees off: Chiron 21000″; its
   period wanders with its Saturn and Uranus encounters beyond what degree-4 mean elements follow). The
   truncation tolerance is a fraction of the limit: 3% for the planets, 10% for Pluto and the small
   bodies, whose limits are loose against their dense spectra. *)
let inner_perts = [ "Mercury"; "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system";
                    "asteroid-1"; "asteroid-2"; "asteroid-4"; "asteroid-10" ]
let outer_perts = [ "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system"; "Pluto-system" ]
let bodies =
  [ ("Mercury", "mercury", 5.0, (0.97, 0.61), Planet, inner_perts);
    ("Venus", "venus", 5.0, (0.22, 0.17), Planet, inner_perts);
    ("Earth", "earth", 4.0, (0.17, 0.13), Planet, inner_perts);
    ("Mars-system", "mars", 10.0, (0.31, 0.18), Planet, inner_perts);
    ("Jupiter-system", "jupiter", 20.0, (1.14, 0.54), Planet, "Mars-system" :: outer_perts);
    ("Saturn-system", "saturn", 20.0, (1.62, 0.99), Planet, outer_perts);
    ("Uranus-system", "uranus", 20.0, (3.42, 0.67), Planet, outer_perts);
    ("Neptune-system", "neptune", 20.0, (4.75, 0.37), Planet, outer_perts);
    ("Pluto-system", "pluto", 40.0, (3.3, 0.36), Planet, outer_perts);
    ("Chiron", "chiron", 20.0, (3000.0, 3000.0), Small, outer_perts);
    ("asteroid-1", "ceres", 20.0, (200.0, 200.0), Small, "Mars-system" :: outer_perts);
    ("asteroid-2", "pallas", 20.0, (200.0, 200.0), Small, "Mars-system" :: outer_perts);
    ("asteroid-3", "juno", 20.0, (200.0, 200.0), Small, "Mars-system" :: outer_perts);
    ("asteroid-4", "vesta", 20.0, (200.0, 200.0), Small, "Mars-system" :: outer_perts) ]

let short = function
  | "Mercury" -> "Me" | "Venus" -> "V" | "Earth" -> "E" | "Mars-system" -> "Ma" | "Jupiter-system" -> "J"
  | "Saturn-system" -> "S" | "Uranus-system" -> "U" | "Neptune-system" -> "N" | "Pluto-system" -> "P"
  | "asteroid-1" -> "Ce" | "asteroid-2" -> "Pa" | "asteroid-4" -> "Ve" | "asteroid-10" -> "Hy" | s -> s

(* separable 2-D DFT on an n×n grid: c_pq = n⁻² Σ g e^{−i(pa + qb)2π/n} *)
let dft2 n (g : float array array) =
  let cs = Array.init n (fun j -> cos (2.0 *. Float.pi *. float_of_int j /. float_of_int n))
  and sn = Array.init n (fun j -> sin (2.0 *. Float.pi *. float_of_int j /. float_of_int n)) in
  let tr = Array.make_matrix n n 0.0 and ti = Array.make_matrix n n 0.0 in
  for a = 0 to n - 1 do for q = 0 to n - 1 do
    let sr = ref 0.0 and si = ref 0.0 in
    for b = 0 to n - 1 do let idx = (q * b) mod n in
      sr := !sr +. (g.(a).(b) *. cs.(idx)); si := !si -. (g.(a).(b) *. sn.(idx)) done;
    tr.(a).(q) <- !sr; ti.(a).(q) <- !si done done;
  let cr = Array.make_matrix n n 0.0 and ci = Array.make_matrix n n 0.0 in
  for p = 0 to n - 1 do for q = 0 to n - 1 do
    let sr = ref 0.0 and si = ref 0.0 in
    for a = 0 to n - 1 do let idx = (p * a) mod n in
      sr := !sr +. (tr.(a).(q) *. cs.(idx)) +. (ti.(a).(q) *. sn.(idx));
      si := !si +. (ti.(a).(q) *. cs.(idx)) -. (tr.(a).(q) *. sn.(idx)) done;
    cr.(p).(q) <- !sr /. float_of_int (n * n); ci.(p).(q) <- !si /. float_of_int (n * n) done done;
  (cr, ci)

let wrap x = x -. (2.0 *. Float.pi *. Float.round (x /. (2.0 *. Float.pi)))

(* First-order perturbations of body i (μ_i, mean elements ei, mean motion ni) by body k (GM gk,
   Kepler μ_k, ek, nk): Gauss rates dE/dt = (∂E/∂v)·F on the grid of (λ_i, λ_k), F the direct plus
   indirect acceleration; δE = c/(iν), δλ += (3/2)(n/a) c_a/ν². Returns (p, q, size): θ = p λ_i + q λ_k
   with size the largest element amplitude in radians of position. *)
let theory ~n ~mu_i ~ei ~ni ~gk ~mu_k ~ek ~nk =
  let half = n / 2 in
  let rr = Array.init 6 (fun _ -> Array.make_matrix n n 0.0) in
  let xs = Array.make 6 0.0 and ys = Array.make 6 0.0 in
  for a = 0 to n - 1 do
    let li = 2.0 *. Float.pi *. float_of_int a /. float_of_int n in
    Orb.state mu_i ei.(0) ei.(1) ei.(2) ei.(3) ei.(4) li 30 xs;
    for b = 0 to n - 1 do
      let lk = 2.0 *. Float.pi *. float_of_int b /. float_of_int n in
      Orb.state mu_k ek.(0) ek.(1) ek.(2) ek.(3) ek.(4) lk 30 ys;
      let dx = ys.(0) -. xs.(0) and dy = ys.(1) -. xs.(1) and dz = ys.(2) -. xs.(2) in
      let d3 = let d = Float.sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz)) in d *. d *. d in
      let r3 = let r = Float.sqrt ((ys.(0) *. ys.(0)) +. (ys.(1) *. ys.(1)) +. (ys.(2) *. ys.(2))) in r *. r *. r in
      let fo = [| gk *. ((dx /. d3) -. (ys.(0) /. r3)); gk *. ((dy /. d3) -. (ys.(1) /. r3)); gk *. ((dz /. d3) -. (ys.(2) /. r3)) |] in
      let vn = Float.sqrt ((xs.(3) *. xs.(3)) +. (xs.(4) *. xs.(4)) +. (xs.(5) *. xs.(5))) in
      let eps = 1e-6 *. vn in
      for j = 0 to 2 do
        let s = Array.copy xs in
        s.(3 + j) <- xs.(3 + j) +. eps;
        let ep = Orb.elements_of_state mu_i s in
        s.(3 + j) <- xs.(3 + j) -. eps;
        let em = Orb.elements_of_state mu_i s in
        for e = 0 to 5 do
          let d = if e = 5 then wrap (ep.(e) -. em.(e)) else ep.(e) -. em.(e) in
          rr.(e).(a).(b) <- rr.(e).(a).(b) +. (d /. (2.0 *. eps) *. fo.(j))
        done
      done
    done
  done;
  let spec = Array.map (dft2 n) rr in
  let signed j = if j >= half then j - n else j in
  let out = ref [] in
  let nu_min = 2.0 *. Float.pi /. (5000.0 *. 365.25) in
  for p = 0 to n - 1 do for q = 0 to n - 1 do
    let ps = signed p and qs = signed q in
    if (ps > 0 || (ps = 0 && qs > 0)) && abs ps < half && abs qs < half then begin
      let nu = (float_of_int ps *. ni) +. (float_of_int qs *. nk) in
      if Float.abs nu > nu_min then begin
        let size = ref 0.0 in
        for e = 0 to 5 do
          let cr, ci = spec.(e) in
          let x = ci.(p).(q) /. nu and y = -.cr.(p).(q) /. nu in
          let x, y = if e = 5 then begin
              let ar, ai = spec.(0) in
              let g = 1.5 *. ni /. ei.(0) /. (nu *. nu) in
              (x +. (g *. ar.(p).(q)), y +. (g *. ai.(p).(q))) end else (x, y) in
          size := Float.max !size (2.0 *. Float.sqrt ((x *. x) +. (y *. y)) /. (if e = 0 then ei.(0) else 1.0))
        done;
        out := (ps, qs, !size) :: !out
      end
    end done done;
  !out

let () =
  let sys = D.read Sys.argv.(1) in
  let years = try float_of_string Sys.argv.(2) with _ -> 1000.0 in
  let only = match Sys.getenv_opt "EPH_ONLY" with Some l -> Some (String.split_on_char ',' l) | None -> None in
  let gm name = if name = "Earth" then sys.D.gm.(D.index sys "Earth") +. sys.D.gm.(D.index sys "Moon") else sys.D.gm.(D.index sys name) in
  let gsun = sys.D.gm.(0) in
  let mu_of name = gsun +. gm name in
  let h = 0.0625 in
  let steps = int_of_float (years *. 365.25 /. h) in
  (* sampled heliocentric J2000-ecliptic states: every body and every perturber *)
  let names = List.sort_uniq compare (List.concat_map (fun (n, _, _, _, _, p) -> n :: p) bodies) in
  let cad name = match List.find_opt (fun (n, _, _, _, _, _) -> n = name) bodies with Some (_, _, c, _, _, _) -> c | None -> 10.0 in
  let store = Hashtbl.create 32 in
  List.iter (fun n -> Hashtbl.replace store n (ref [])) names;
  let idx = List.map (fun n -> (n, D.index sys n, int_of_float (cad n /. h))) names in
  let visit dir s p v _ =
    if not (s = 0 && dir < 0.0) then
      List.iter (fun (n, b, per) ->
        if s mod per = 0 then begin
          let x, y, z = to_ecliptic (p.(3 * b) -. p.(0), p.((3 * b) + 1) -. p.(1), p.((3 * b) + 2) -. p.(2)) in
          let vx, vy, vz = to_ecliptic (v.(3 * b) -. v.(0), v.((3 * b) + 1) -. v.(1), v.((3 * b) + 2) -. v.(2)) in
          let acc = Hashtbl.find store n in
          acc := (float_of_int s *. h *. dir, [| x; y; z; vx; vy; vz |]) :: !acc
        end) idx in
  let t0 = Unix.gettimeofday () in
  (* EPH_CACHE (development only): reuse the sampled oracle between runs *)
  let cache = Sys.getenv_opt "EPH_CACHE" in
  let rows : (string, (float * float array) array) Hashtbl.t =
    match cache with
    | Some f when Sys.file_exists f -> let ic = open_in_bin f in let r = Marshal.from_channel ic in close_in ic; r
    | _ ->
      let axis = Frames_data.initial_axis in
      D.integrate ~axis sys ~h ~steps (visit 1.0);
      D.integrate ~axis sys ~h:(-.h) ~steps (visit (-1.0));
      let rows = Hashtbl.create 32 in
      List.iter (fun n ->
        let a = Array.of_list !(Hashtbl.find store n) in
        Array.sort (fun (x, _) (y, _) -> compare x y) a;
        Hashtbl.replace rows n a) names;
      (match cache with Some f -> let oc = open_out_bin f in Marshal.to_channel oc rows []; close_out oc | None -> ());
      rows in
  log "ephemeris: oracle ±%.0f yr in %.0f s" years (Unix.gettimeofday () -. t0);
  (* mean equinoctial elements: Legendre polynomials (u = T/10) of the osculating elements *)
  let leg_eval c u = let o = Array.make (Array.length c) 0.0 in F.legendre (Array.length c - 1) u o 0;
    let s = ref 0.0 in Array.iteri (fun j x -> s := !s +. (x *. o.(j))) c; !s in
  let span_of name = match List.find_opt (fun (n, _, _, _, _, _) -> n = name) bodies with
    | Some (_, _, _, _, Small, _) -> (-146100.0, 182625.0) | _ -> (-.years *. 365.25, years *. 365.25) in
  (* mean-element polynomials are Legendre in u = t/uscale: T/10 over two millennia, T/5 over the
     small bodies' 900 years *)
  let uscale n = if fst (span_of n) > -.years *. 365.25 then 182625.0 else 365250.0 in
  let means = Hashtbl.create 32 in
  List.iter (fun n ->
    let lo, hi = span_of n in
    let r = Array.of_list (List.filter (fun (t, _) -> t >= lo && t <= hi) (Array.to_list (Hashtbl.find rows n))) in
    let ts = Array.map fst r in
    let els = Array.map (fun (_, s) -> Orb.elements_of_state (mu_of n) s) r in
    let lam = F.unwrap (Array.map (fun e -> e.(5)) els) in
    let deg = if fst (span_of n) > -.years *. 365.25 then small_deg else deg in
    let sc = uscale n in
    Hashtbl.replace means n (Array.init 6 (fun e ->
      F.least_squares (deg + 1) (fun t o -> F.legendre deg (t /. sc) o 0) ts
        (if e = 5 then lam else Array.map (fun x -> x.(e)) els)))) names;
  let mean n = Hashtbl.find means n in
  let nmean n = let c = (mean n).(5) and sc = uscale n in (leg_eval c (1.0 /. sc) -. leg_eval c (-1.0 /. sc)) /. 2.0 in
  let el_at n u = Array.map (fun c -> leg_eval c u) (mean n) in
  (* the Moon's Delaunay arguments (module 4, arcsec polynomials in T) for Earth's lunar reflex *)
  let lunar = [| ("D", Frames_data.arg_d); ("l", Frames_data.arg_l); ("l'", Frames_data.arg_lp); ("F", Frames_data.arg_f) |] in
  let derive (name, out, cad, (lim_lon, lim_lat), kind, perts) =
    let buf = Buffer.create 4096 in
    let blog fmt = Printf.bprintf buf (fmt ^^ "\n") in
    let tstart = Unix.gettimeofday () in
    let lo, hi = span_of name in
    let r = Array.of_list (List.filter (fun (t, _) -> t >= lo && t <= hi) (Array.to_list (Hashtbl.find rows name))) in
    let stride = max 1 (int_of_float (Float.round (cad /. (fst r.(1) -. fst r.(0))))) in
    let r = Array.init ((Array.length r + stride - 1) / stride) (fun j -> r.(j * stride)) in
    let ts = Array.map fst r in
    let ns = Array.length ts in
    let us = Array.map (fun t -> t /. 365250.0) ts in
    let mu = mu_of name in
    let perts = List.filter (fun p -> p <> name) perts in
    (* arguments: self λ, perturbers' λ, lunar (Earth) — power polynomials in T (rad) *)
    let arg_names = Array.of_list ((name :: perts) @ (if name = "Earth" then Array.to_list (Array.map fst lunar) else [])) in
    let mod2pi c = let c = Array.copy c in c.(0) <- c.(0) -. (2.0 *. Float.pi *. Float.round (c.(0) /. (2.0 *. Float.pi))); c in
    let arg_polys = Array.of_list
      ((List.map (fun n -> let c = (mean n).(5) in mod2pi (F.legendre_to_power (Array.length c - 1) (uscale n /. 36525.0) c)) (name :: perts))
       @ (if name = "Earth" then Array.to_list (Array.map (fun (_, c) -> Array.map (fun x -> x *. arcsec) c) lunar) else [])) in
    let na = Array.length arg_polys in
    let argtab = Array.map (fun c -> Array.map (fun t -> horner c (t /. 36525.0)) ts) arg_polys in
    (* average rates over the sampled span: what a spectral line's frequency measures (the slope at
       J2000 carries the long-period inequalities' own variation) *)
    let rates = Array.map (fun c -> (horner c (ts.(Array.length ts - 1) /. 36525.0) -. horner c (ts.(0) /. 36525.0))
                                   /. (ts.(Array.length ts - 1) -. ts.(0))) arg_polys in
    (* exact residual components of the oracle in the mean Kepler frame *)
    let res = Array.init 3 (fun _ -> Array.make ns 0.0) in
    let k = Array.make 6 0.0 in
    let kepler j =
      let e x = leg_eval (mean name).(x) (ts.(j) /. uscale name) in
      Orb.state mu (e 0) (e 1) (e 2) (e 3) (e 4) argtab.(0).(j) 30 k;
      let kn = Float.sqrt ((k.(0) *. k.(0)) +. (k.(1) *. k.(1)) +. (k.(2) *. k.(2))) in
      let ux = k.(0) /. kn and uy = k.(1) /. kn and uz = k.(2) /. kn in
      let wx = (k.(1) *. k.(5)) -. (k.(2) *. k.(4)) and wy = (k.(2) *. k.(3)) -. (k.(0) *. k.(5)) and wz = (k.(0) *. k.(4)) -. (k.(1) *. k.(3)) in
      let wn = Float.sqrt ((wx *. wx) +. (wy *. wy) +. (wz *. wz)) in
      let wx = wx /. wn and wy = wy /. wn and wz = wz /. wn in
      [| kn; ux; uy; uz; (wy *. uz) -. (wz *. uy); (wz *. ux) -. (wx *. uz); (wx *. uy) -. (wy *. ux); wx; wy; wz |] in
    let frames = Array.init ns kepler in
    Array.iteri (fun j (_, s) ->
      let f = frames.(j) in
      let pu = (s.(0) *. f.(1)) +. (s.(1) *. f.(2)) +. (s.(2) *. f.(3)) and pv = (s.(0) *. f.(4)) +. (s.(1) *. f.(5)) +. (s.(2) *. f.(6))
      and pw = (s.(0) *. f.(7)) +. (s.(1) *. f.(8)) +. (s.(2) *. f.(9)) in
      res.(0).(j) <- Float.log (Float.sqrt ((pu *. pu) +. (pv *. pv) +. (pw *. pw)) /. f.(0));
      res.(1).(j) <- Float.atan2 pv pu;
      res.(2).(j) <- Float.atan2 pw (Float.sqrt ((pu *. pu) +. (pv *. pv)))) r;
    (* truncation budget: 3% of the limit for the inner planets, Jupiter and Saturn (dropped terms
       add up: 10% put Mercury and Saturn over their limits); 10% for Uranus, Neptune and the small
       bodies, which sit far inside theirs; 7% for Pluto (its latitude is the tight side) *)
    let frac = match out with
      | "mercury" | "venus" | "earth" | "mars" | "jupiter" | "saturn" -> frac
      | "pluto" -> 0.07
      | _ -> Float.max frac 0.1 in
    let tol = [| frac *. lim_lon *. arcsec; frac *. lim_lon *. arcsec; frac *. lim_lat *. arcsec |] in
    let tmin = Array.fold_left Float.min infinity tol in
    let mod_thr = lim_lon *. arcsec /. 3.0 in
    (* seeds: theory arguments and their orbit-frame sidebands; self harmonics; lunar combinations *)
    let args = Hashtbl.create 1024 in
    let canon v =
      let first = ref 0 in (try Array.iter (fun x -> if x <> 0 then (first := x; raise Exit)) v with Exit -> ());
      if !first < 0 then Array.map (fun x -> -x) v else Array.copy v in
    let add v size =
      if Array.exists (fun x -> x <> 0) v && Array.for_all (fun x -> abs x <= 31) v then begin
        let v = canon v in
        Hashtbl.replace args v (Float.max size (Option.value (Hashtbl.find_opt args v) ~default:0.0))
      end in
    let e0 = el_at name 0.0 in
    let ecc = Float.sqrt ((e0.(1) *. e0.(1)) +. (e0.(2) *. e0.(2))) in
    for j = 1 to 4 do let v = Array.make na 0 in v.(0) <- j; add v infinity done;
    List.iteri (fun pi p ->
      let terms = theory ~n:64 ~mu_i:mu ~ei:e0 ~ni:(nmean name) ~gk:(gm p) ~mu_k:(mu_of p) ~ek:(el_at p 0.0) ~nk:(nmean p) in
      List.iter (fun (ps, qs, s) ->
        for j = -2 to 2 do
          let sz = if abs j = 2 then s *. ecc else s in
          if sz > 2.0 *. tol.(0) then begin let v = Array.make na 0 in v.(0) <- ps + j; v.(pi + 1) <- qs; add v sz end
        done) terms) perts;
    (* at most max_seeds theory seeds, the largest (the identification rounds add what is missing) *)
    let max_seeds = if kind = Small || name = "Pluto-system" then 150 else 300 in
    if Hashtbl.length args > max_seeds then begin
      let l = List.sort (fun (_, a) (_, b) -> compare b a) (Hashtbl.fold (fun v s acc -> (v, s) :: acc) args []) in
      Hashtbl.reset args;
      List.iteri (fun i (v, s) -> if i < max_seeds then Hashtbl.replace args v s) l
    end;
    if name = "Earth" then begin
      let id = 1 + List.length perts in
      for kd = -4 to 4 do for kl = -3 to 3 do for klp = -2 to 2 do for kf = -2 to 2 do
        if abs kd + abs kl + abs klp + abs kf <= 3 then begin
          let v = Array.make na 0 in v.(id) <- kd; v.(id + 1) <- kl; v.(id + 2) <- klp; v.(id + 3) <- kf; add v (2.0 *. tmin) end
      done done done done
    end;
    let freq v = let s = ref 0.0 in Array.iteri (fun j m -> if m <> 0 then s := !s +. (float_of_int m *. rates.(j))) v; Float.abs !s in
    let theta v j = let s = ref 0.0 in Array.iteri (fun a m -> if m <> 0 then s := !s +. (float_of_int m *. argtab.(a).(j))) v; !s in
    let vname v = String.concat "" (List.filter (fun s -> s <> "") (Array.to_list (Array.mapi (fun a m ->
      if m = 0 then "" else Printf.sprintf "%+d%s" m (short arg_names.(a))) v))) in
    (* joint least squares of the three components on a shared basis: Legendre polynomial, then
       per argument cos, sin (and u cos, u sin when the term is large) *)
    let solve ?(only : (int array * bool) array option) () =
      let al = match only with
        | Some a -> a
        | None -> Hashtbl.fold (fun v s acc -> (v, s > mod_thr) :: acc) args [] |> List.sort compare |> Array.of_list in
      let col = Array.make (Array.length al) 0 in
      let m = ref (deg + 1) in
      Array.iteri (fun a (_, md) -> col.(a) <- !m; m := !m + (if md then 4 else 2)) al;
      let m = !m in
      let basis x o =
        let j = int_of_float x in
        let u = us.(j) in
        F.legendre deg u o 0;
        Array.iteri (fun a (v, md) ->
          let th = theta v j in
          let c = cos th and s = sin th and b = col.(a) in
          o.(b) <- c; o.(b + 1) <- s;
          if md then (o.(b + 2) <- u *. c; o.(b + 3) <- u *. s)) al in
      (al, col, m, basis) in
    let fitall (al, col, m, basis) ys =
      let t1 = Unix.gettimeofday () in
      let c = F.least_squares_multi ~ridge:1e-8 ~ridge_from:(deg + 1) m basis (Array.init ns float_of_int) ys in
      log "ephemeris: %s solve %d columns × %d samples: %.1f s" out m ns (Unix.gettimeofday () -. t1);
      (al, col, m, basis, c) in
    let resid (_, _, m, basis, coefs) ys =
      let o = Array.make m 0.0 in
      Array.mapi (fun c y -> Array.init ns (fun j ->
        basis (float_of_int j) o;
        let s = ref 0.0 in Array.iteri (fun b x -> s := !s +. (x *. o.(b))) coefs.(c); y.(j) -. !s)) ys in
    let impact (al, col, _, _, coefs) a c =
      let b = col.(a) and md = snd al.(a) in
      let cf = coefs.(c) in
      Float.sqrt ((cf.(b) ** 2.0) +. (cf.(b + 1) ** 2.0))
      +. (if md then Float.sqrt ((cf.(b + 2) ** 2.0) +. (cf.(b + 3) ** 2.0)) else 0.0) in
    let prune fit =
      let (al, _, _, _, _) = fit in
      Array.iteri (fun a (v, _) ->
        let keep = ref false and big = ref 0.0 in
        for c = 0 to 2 do let i = impact fit a c in if i > tol.(c) then keep := true; big := Float.max !big i done;
        if !keep then Hashtbl.replace args v !big else Hashtbl.remove args v) al;
      fitall (solve ()) res in
    let fit = ref (prune (fitall (solve ()) res)) in
    let resolution = 2.0 *. Float.pi /. (ts.(ns - 1) -. ts.(0)) in
    let others = Array.init na Fun.id |> Array.to_list |> List.filter (fun a -> a > 0) in
    for round = 1 to rounds do
      let rr = resid !fit res in
      let found = ref 0 in
      Array.iteri (fun c rc ->
        let peaks, _ = N.spectrum_peaks ~dt:(ts.(1) -. ts.(0)) rc ~count:6 in
        List.iter (fun (nu, amp) ->
          if amp > tol.(c) then begin
            let best = ref (max_int, 1e9, [||]) in
            let nearest = ref (1e9, [||]) in
            let consider v =
              let d = Float.abs (freq v -. nu) in
              if d < fst !nearest then nearest := (d, Array.copy v);
              if d < 0.25 *. resolution then begin
                let o = Array.fold_left (fun n x -> n + abs x) 0 v in
                let (bo, bd, _) = !best in
                if o < bo || (o = bo && d < bd) then best := (o, d, Array.copy v)
              end in
            let v = Array.make na 0 in
            for p = -4 to 4 do
              v.(0) <- p;
              List.iter (fun k1 ->
                for q1 = -6 to 6 do
                  v.(k1) <- q1;
                  List.iter (fun k2 -> if k2 > k1 then begin
                    for q2 = -6 to 6 do
                      if abs p + abs q1 + abs q2 <= 9 then (v.(k2) <- q2; consider v)
                    done; v.(k2) <- 0 end) others
                done; v.(k1) <- 0) others
            done;
            let cur = Hashtbl.fold (fun v e acc -> (v, e) :: acc) args [] in
            let slow = List.filter (fun (v, _) -> freq v < 2.0 *. Float.pi /. (100.0 *. 365.25)) cur in
            List.iter (fun (va, _) -> List.iter (fun (vs, _) ->
              consider (Array.map2 ( + ) va vs); consider (Array.map2 ( - ) va vs)) slow) cur;
            let (bo, bd, v) = !best in
            log "ephemeris: %s round %d peak %.2f d %.4f″ in %s: %s" out round (2.0 *. Float.pi /. nu) (amp /. arcsec) [| "ρ"; "ℓ"; "β" |].(c)
              (if bo = max_int then Printf.sprintf "unidentified (nearest %s off %.1e, limit %.1e, ν %.3e)" (vname (snd !nearest)) (fst !nearest) (0.25 *. resolution) nu else Printf.sprintf "%s (off %.1e%s)" (vname v) bd (if Hashtbl.mem args (canon v) then ", present" else ""));
            if bo < max_int && not (Hashtbl.mem args (canon v)) then begin
              add v amp; incr found;
              blog "  %s round %d: line %.1f d %.4f″ in %s ≈ %s" out round (2.0 *. Float.pi /. nu) (amp /. arcsec) [| "ρ"; "ℓ"; "β" |].(c) (vname v)
            end
          end) peaks) rr;
      if !found > 0 then fit := prune (fitall (solve ()) res)
    done;
    (* per component: only its own significant terms, refitted *)
    let (al, _, _, _, _) = !fit in
    let comps = Array.init 3 (fun c ->
      let mine = Array.of_list (List.filteri (fun a _ -> impact !fit a c > tol.(c)) (Array.to_list al)) in
      let (al, col, m, basis, coefs) = fitall (solve ~only:mine ()) [| res.(c) |] in
      (al, col, m, basis, coefs.(0))) in
    (* quantize: P(T) = q Σ c_o (T/10)^o with q = tol/8 (u = T/10, so c_o = A_o/q): rounding stays
       below tol/16 per coefficient *)
    let qcomps = Array.mapi (fun c (al, col, _, _, cf) ->
      let q = tol.(c) /. 8.0 in
      let poly = F.legendre_to_power deg 10.0 (Array.sub cf 0 (deg + 1)) in
      let terms = Array.mapi (fun a (v, md) ->
        let b = col.(a) in
        let w = if md then 4 else 2 in
        (v, Array.init w (fun x -> Float.to_int (Float.round (cf.(b + x) /. q))))) al in
      (poly, q, terms)) comps in
    (* the shipped representation, re-measured on every sample (heliocentric angle and Δr/r) *)
    let worst = ref 0.0 and worst_mod = ref 0.0 and wr = ref 0.0 in
    Array.iteri (fun j (t, s) ->
      let tc = t /. 36525.0 in
      let ev c =
        let (poly, q, terms) = qcomps.(c) in
        let x = ref (horner poly tc) in
        Array.iter (fun (v, ints) ->
          let th = theta v j in
          let cs = cos th and sn = sin th in
          x := !x +. (q *. ((float_of_int ints.(0) *. cs) +. (float_of_int ints.(1) *. sn)));
          if Array.length ints = 4 then
            x := !x +. (q *. tc /. 10.0 *. ((float_of_int ints.(2) *. cs) +. (float_of_int ints.(3) *. sn)))) terms;
        !x in
      let rho = ev 0 and l = ev 1 and b = ev 2 in
      let f = frames.(j) in
      let rr = f.(0) *. exp rho in
      let ca = rr *. cos b *. cos l and cb = rr *. cos b *. sin l and cc = rr *. sin b in
      let x = (ca *. f.(1)) +. (cb *. f.(4)) +. (cc *. f.(7)) and y = (ca *. f.(2)) +. (cb *. f.(5)) +. (cc *. f.(8))
      and z = (ca *. f.(3)) +. (cb *. f.(6)) +. (cc *. f.(9)) in
      let cx = (y *. s.(2)) -. (z *. s.(1)) and cy = (z *. s.(0)) -. (x *. s.(2)) and cz = (x *. s.(1)) -. (y *. s.(0)) in
      let r1 = Float.sqrt ((x *. x) +. (y *. y) +. (z *. z)) and r2 = Float.sqrt ((s.(0) *. s.(0)) +. (s.(1) *. s.(1)) +. (s.(2) *. s.(2))) in
      let ang = Float.sqrt ((cx *. cx) +. (cy *. cy) +. (cz *. cz)) /. (r1 *. r2) in
      worst := Float.max !worst ang;
      if Float.abs t < 73050.0 then worst_mod := Float.max !worst_mod ang;
      wr := Float.max !wr (Float.abs (r1 -. r2) /. r2)) r;
    let nterms = Array.fold_left (fun n (_, _, t) -> n + Array.length t) 0 qcomps in
    blog "ephemeris: %-8s %4d args, %4d terms; max angle %.3f″ (1800–2200 %.3f″, limit %.2f″/%.2f″), max Δr/r %.3f″; %.0f s"
      out (Array.length al) nterms (!worst /. arcsec) (!worst_mod /. arcsec) lim_lon lim_lat (!wr /. arcsec) (Unix.gettimeofday () -. tstart);
    (* emission (types in ocaml/lib/ephemeris_types.ml) *)
    (* 14 significant digits: the largest products (Mercury's mean motion 2608 rad/cy over 10 cy)
       stay below 1e-4″ *)
    let lit x = let s = Printf.sprintf "%.14g" x in if String.contains s '.' || String.contains s 'e' || String.contains s 'n' then s else s ^ "." in
    (* a power polynomial in T with only its meaningful digits: the coefficient of Tᵒ rounded to
       eps/10ᵒ (|T| ≤ 10) and printed as integer × power of ten *)
    let parr eps (a : float array) =
      "[|" ^ String.concat ";" (Array.to_list (Array.mapi (fun o x ->
        let k = int_of_float (Float.floor (Float.log10 (eps /. (10.0 ** float_of_int o)))) in
        let n = Float.round (x /. (10.0 ** float_of_int k)) in
        if n = 0.0 then "0." else Printf.sprintf "%.0fe%d" n k) a)) ^ "|]" in
    let iarr a = "[|" ^ String.concat ";" (Array.to_list (Array.map string_of_int a)) ^ "|]" in
    let used = Array.make na 0 in
    Array.iter (fun (_, _, t) -> Array.iter (fun (v, _) -> Array.iteri (fun j x -> used.(j) <- max used.(j) (abs x)) v) t) qcomps;
    (* only the arguments some term uses are shipped, renumbered *)
    let remap = Array.make na (-1) and kept = ref [] in
    Array.iteri (fun j u -> if u > 0 then (remap.(j) <- List.length !kept; kept := j :: !kept)) used;
    let kept = Array.of_list (List.rev !kept) in
    let comp_rec (poly, q, terms) =
      let hdr = List.concat_map (fun (v, ints) ->
        let nz = List.filter (fun (_, x) -> x <> 0) (List.mapi (fun j x -> (j, x)) (Array.to_list v)) in
        ((Array.length ints / 2) - 1 + (8 * List.length nz)) :: List.map (fun (j, x) -> (remap.(j) * 64) + x + 32) nz) (Array.to_list terms) in
      Printf.sprintf "{ poly = %s; q = %s; terms = %s; coef = %s }" (parr (q /. 10.0) poly) (lit q) (iarr (Array.of_list hdr))
        (iarr (Array.concat (List.map snd (Array.to_list terms)))) in
    let ebuf = Buffer.create 65536 in
    Printf.bprintf ebuf "let %s_domain = (%s, %s)\n" out (lit lo) (lit hi);
    Printf.bprintf ebuf "let %s : Ephemeris_types.body = {\n  mu = %s;\n  el = [|%s|];\n  args = [|%s|];\n  kmax = %s;\n  comps = [|%s;\n%s;\n%s|];\n}\n\n"
      out (lit mu)
      (String.concat ";" (Array.to_list ((fun e c -> let pc = F.legendre_to_power (Array.length c - 1) (uscale name /. 36525.0) c in
        parr (if e = 0 then 1e-11 *. Float.abs pc.(0) else 1e-11) (if e = 5 then mod2pi pc else pc)) |> fun f -> Array.mapi f (mean name))))
      (String.concat ";" (Array.to_list (Array.map (fun j -> parr 1e-11 arg_polys.(j)) kept)))
      (iarr (Array.map (fun j -> used.(j)) kept)) (comp_rec qcomps.(0)) (comp_rec qcomps.(1)) (comp_rec qcomps.(2));
    (Buffer.contents buf, Buffer.contents ebuf) in
  let chosen = match only with None -> bodies | Some l -> List.filter (fun (_, o, _, _, _, _) -> List.mem o l) bodies in
  let ds = List.map (fun b -> Domain.spawn (fun () -> derive b)) chosen in
  print_string "(* Generated by ocaml/gen/ephemeris_gen.ml from the oracle of Spec.Dynamics (Spec.Ephemeris).\n   Do not edit. Heliocentric, mean ecliptic and equinox of J2000; see ephemeris_types.ml. *)\n\n";
  List.iter (fun d -> let (l, e) = Domain.join d in prerr_string l; print_string e) ds;
  (* the nutation in longitude (module 4's series) in the same component format, so one evaluator
     serves both: Δψ = Σ (c₀ + c₁T) sin θ + c₂ cos θ (arcsec), θ over l, l′, F, D, Ω; degrees,
     quantized to 1e-6″ *)
  let nt = Frames_data.nutation_terms in
  let mul = Frames_data.nutation_multipliers and cf = Frames_data.nutation_coefficients in
  let q = 1e-6 in
  let hdr = ref [] and ints = ref [] and kmax = Array.make 5 0 in
  for i = 0 to nt - 1 do
    let m = Array.sub mul (5 * i) 5 in
    let nz = List.filter (fun (_, x) -> x <> 0) (List.mapi (fun j x -> (j, x)) (Array.to_list m)) in
    Array.iteri (fun j x -> kmax.(j) <- max kmax.(j) (abs x)) m;
    hdr := !hdr @ ((1 + (8 * List.length nz)) :: List.map (fun (j, x) -> (j * 64) + x + 32) nz);
    let r x = Float.to_int (Float.round (x /. q)) in
    ints := !ints @ [ r cf.((6 * i) + 2); r cf.(6 * i); 0; r (10.0 *. cf.((6 * i) + 1)) ]
  done;
  let lit x = Printf.sprintf "%.17g" x in
  let polys = [| Frames_data.arg_l; Frames_data.arg_lp; Frames_data.arg_f; Frames_data.arg_d; Frames_data.arg_om |] in
  Printf.printf "let nutation : Ephemeris_types.nut = {\n  n_args = [|%s|];\n  n_kmax = [|%s|];\n  n_comps = [|{ poly = [|0.|]; q = %s; terms = [|%s|]; coef = [|%s|] }|];\n}\n"
    (String.concat ";" (Array.to_list (Array.map (fun c -> "[|" ^ String.concat ";" (Array.to_list (Array.map (fun x -> lit (x *. arcsec)) c)) ^ "|]") polys)))
    (String.concat ";" (Array.to_list (Array.map string_of_int kmax)))
    (lit (q /. 3600.0))
    (String.concat ";" (List.map string_of_int !hdr)) (String.concat ";" (List.map string_of_int !ints));
  log "ephemeris: done in %.0f s" (Unix.gettimeofday () -. t0)
