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

type kind = Planet | Small | Lunar

(* bodies: oracle name, emitted name, cadence (days), heliocentric limits in arcsec (longitude,
   latitude), kind, perturbers. Limits: 0.9.0's demonstrated geocentric precision (its precision limits)
   × Δ_min/r, the factor by which a heliocentric angle maps to geocentric. Earth's error enters
   every body amplified by r⊕/Δ: Venus at inferior conjunction (Δ ≈ 0.28) is the binding case,
   0.61″ × 0.28 and 0.47″ × 0.28. Small bodies: 200″, Chiron 3000″ (main's are Keplerian, degrees off: Chiron 21000″; its
   period wanders with its Saturn and Uranus encounters beyond what degree-4 mean elements follow). The
   truncation tolerance is a fraction of the limit: 3% for the planets, 10% for Pluto and the small
   bodies, whose limits are loose against their dense spectra. *)
let inner_perts = [ "Mercury"; "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system";
                    "asteroid-1"; "asteroid-2"; "asteroid-4"; "asteroid-10" ]
let outer_perts = [ "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system"; "Pluto-system" ]
(* main-belt bodies: the inner planets pass close enough to leave lines above the target too, and
   the large asteroids perturb each other *)
let belt_perts = [ "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system";
                   "asteroid-1"; "asteroid-2"; "asteroid-4" ]
(* The small bodies (Chiron, Ceres, Pallas, Juno, Vesta) over 1800–2200, main's `precise` span:
   heliocentric limits that put their geocentric error under main's precise Chebyshev model
   (model max 0.70–0.83″, scripts/chiron/ASTEROIDS.md on main), with the degree of the mean-element
   polynomials per body. Measured 2026-12-14: Chiron's eccentric, Saturn-crossing orbit needs degree
   12 (degree 4 left 1.4″ of slow residual); degree 8 made Ceres and Vesta worse. Longer spans
   leave broadband residual the series cannot follow (1600–2500: Pallas 6.3″, Juno 5.2″, Chiron
   3.2″ at the same targets). *)
let small_deg = function "chiron" -> 12 | _ -> 4
let small_lim = function "chiron" -> 0.35 | "pallas" | "juno" -> 0.12 | _ -> 0.25
let small_span = (-73050.0, 73050.0)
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
    ("Chiron", "chiron", 20.0, (small_lim "chiron", small_lim "chiron"), Small, outer_perts);
    (* the Moon, geocentric: a quarter of main's precision (8″/1.4″, Meeus) as the limit *)
    ("Moon", "moon", 1.0, (2.0, 0.35), Lunar, [ "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system" ]);
    ("asteroid-1", "ceres", 20.0, (small_lim "ceres", small_lim "ceres"), Small, belt_perts);
    ("asteroid-2", "pallas", 20.0, (small_lim "pallas", small_lim "pallas"), Small, belt_perts);
    ("asteroid-3", "juno", 20.0, (small_lim "juno", small_lim "juno"), Small, belt_perts);
    ("asteroid-4", "vesta", 20.0, (small_lim "vesta", small_lim "vesta"), Small, belt_perts) ]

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

(* Shared term layout (ocaml/lib/ephemeris_types.ml): [comps.(c)] lists (entries, coefficients)
   per term of component c, entries [j·64 + m + 32] of the argument combination and the
   coefficients c₀ s₀ c₁ s₁ … (order = length/2 − 1). Each distinct combination becomes one header
   [count + Σ_c (order_c + 1)·2^(4 + 3c)], its entries, then the coefficients of each component
   that has it, in order of first appearance. *)
let merge_terms (comps : (int list * int array) array array) =
  let table = Hashtbl.create 512 and order = ref [] in
  Array.iteri (fun c terms ->
    Array.iter (fun (ents, ints) ->
      let slot = match Hashtbl.find_opt table ents with
        | Some s -> s
        | None -> let s = Array.make 3 None in Hashtbl.add table ents s; order := ents :: !order; s in
      assert (slot.(c) = None);
      slot.(c) <- Some ints) terms) comps;
  let terms = ref [] and coef = ref [] in
  List.iter (fun ents ->
    let slot = Hashtbl.find table ents in
    let cnt = List.length ents in
    assert (cnt < 16);
    let h = ref cnt in
    Array.iteri (fun c -> function
      | Some ints -> h := !h lor (((Array.length ints / 2)) lsl (4 + (3 * c))); coef := List.rev_append (Array.to_list ints) !coef
      | None -> ()) slot;
    terms := List.rev_append (!h :: ents) !terms) (List.rev !order);
  (Array.of_list (List.rev !terms), Array.of_list (List.rev !coef))

let () =
  let sys = D.read Sys.argv.(1) in
  let years = try float_of_string Sys.argv.(2) with _ -> 1000.0 in
  let only = match Sys.getenv_opt "EPH_ONLY" with Some l -> Some (String.split_on_char ',' l) | None -> None in
  let gm name = if name = "Earth" then sys.D.gm.(D.index sys "Earth") +. sys.D.gm.(D.index sys "Moon") else sys.D.gm.(D.index sys name) in
  let gsun = sys.D.gm.(0) in
  (* the Moon orbits Earth: μ = G(M⊕ + M☾); everything else the Sun *)
  let mu_of name = if name = "Moon" then gm "Earth" else gsun +. gm name in
  let h = 0.0625 in
  let steps = int_of_float (years *. 365.25 /. h) in
  (* sampled heliocentric J2000-ecliptic states: every body and every perturber *)
  let names = List.sort_uniq compare (List.concat_map (fun (n, _, _, _, _, p) -> n :: p) bodies) in
  let cad name = match List.find_opt (fun (n, _, _, _, _, _) -> n = name) bodies with Some (_, _, c, _, _, _) -> c | None -> 10.0 in
  let store = Hashtbl.create 32 in
  List.iter (fun n -> Hashtbl.replace store n (ref [])) names;
  let idx = List.map (fun n -> (n, D.index sys n, (if n = "Moon" then D.index sys "Earth" else 0), int_of_float (cad n /. h))) names in
  let visit dir s p v _ =
    if not (s = 0 && dir < 0.0) then
      List.iter (fun (n, b, c, per) ->
        if s mod per = 0 then begin
          let x, y, z = to_ecliptic (p.(3 * b) -. p.(3 * c), p.((3 * b) + 1) -. p.((3 * c) + 1), p.((3 * b) + 2) -. p.((3 * c) + 2)) in
          let vx, vy, vz = to_ecliptic (v.(3 * b) -. v.(3 * c), v.((3 * b) + 1) -. v.((3 * c) + 1), v.((3 * b) + 2) -. v.((3 * c) + 2)) in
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
    | Some (_, _, _, _, Small, _) -> small_span | _ -> (-.years *. 365.25, years *. 365.25) in
  (* mean-element polynomials are Legendre in u = t/uscale: T/10 over two millennia, T/5 over the
     small bodies' 900 years *)
  let is_small n = match List.find_opt (fun (m, _, _, _, _, _) -> m = n) bodies with Some (_, _, _, _, Small, _) -> true | _ -> false in
  let uscale n = if is_small n then 182625.0 else 365250.0 in
  (* Two sets of mean elements for a small body: over 1600–2500 at degree 4, for the perturbation
     arguments of the bodies it perturbs (they span 1000–3000; a short fit extrapolates badly),
     and over its own span at its own degree, as the base orbit of its series ([base]). *)
  let fit_means ~own = Hashtbl.create 32 |> fun means -> List.iter (fun n ->
    if own && not (is_small n) then () else
    let lo, hi = if own then span_of n else if is_small n then (-146100.0, 182625.0) else span_of n in
    let r = Array.of_list (List.filter (fun (t, _) -> t >= lo && t <= hi) (Array.to_list (Hashtbl.find rows n))) in
    let ts = Array.map fst r in
    let els = Array.map (fun (_, s) -> Orb.elements_of_state (mu_of n) s) r in
    let lam = F.unwrap (Array.map (fun e -> e.(5)) els) in
    let deg = match List.find_opt (fun (m, _, _, _, _, _) -> m = n) bodies with
      | Some (_, out, _, _, Small, _) -> if own then small_deg out else 4 | _ -> deg in
    let sc = uscale n in
    let fit ys = F.least_squares (deg + 1) (fun t o -> F.legendre deg (t /. sc) o 0) ts ys in
    if n = "Moon" then begin
      (* the Moon's base orbit: a circle in the J2000 ecliptic at the mean distance and mean
         longitude, so ρ, ℓ, β are the classical lunar series in distance, longitude, latitude *)
      let lon = F.unwrap (Array.map (fun (_, s) -> Float.atan2 s.(1) s.(0)) r) in
      let dist = Array.map (fun (_, s) -> Float.sqrt ((s.(0) *. s.(0)) +. (s.(1) *. s.(1)) +. (s.(2) *. s.(2)))) r in
      let a0 = Array.fold_left ( +. ) 0.0 dist /. float_of_int (Array.length dist) in
      let zero = Array.make (deg + 1) 0.0 in
      Hashtbl.replace means n [| Array.init (deg + 1) (fun i -> if i = 0 then a0 else 0.0); zero; zero; zero; zero; fit lon |]
    end else
    Hashtbl.replace means n (Array.init 6 (fun e ->
      fit (if e = 5 then lam else Array.map (fun x -> x.(e)) els)))) names; means in
  let means = fit_means ~own:false and bases = fit_means ~own:true in
  let mean n = Hashtbl.find means n in
  let base n = match Hashtbl.find_opt bases n with Some b -> b | None -> mean n in
  let nmean_of m n = let c = (m n).(5) and sc = uscale n in (leg_eval c (1.0 /. sc) -. leg_eval c (-1.0 /. sc)) /. 2.0 in
  let nmean = nmean_of mean and el_at n u = Array.map (fun c -> leg_eval c u) (mean n) in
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
    let lunar_args = name = "Earth" || kind = Lunar in
    let arg_names = Array.of_list ((name :: perts) @ (if lunar_args then Array.to_list (Array.map fst lunar) else [])) in
    let mod2pi c = let c = Array.copy c in c.(0) <- c.(0) -. (2.0 *. Float.pi *. Float.round (c.(0) /. (2.0 *. Float.pi))); c in
    let arg_polys = Array.of_list
      ((List.map (fun (n, m) -> let c = (m n).(5) in mod2pi (F.legendre_to_power (Array.length c - 1) (uscale n /. 36525.0) c))
          ((name, base) :: List.map (fun p -> (p, mean)) perts))
       @ (if lunar_args then Array.to_list (Array.map (fun (_, c) -> Array.map (fun x -> x *. arcsec) c) lunar) else [])) in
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
      let e x = leg_eval (base name).(x) (ts.(j) /. uscale name) in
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
      | "moon" -> 0.05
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
    let e0 = Array.map (fun c -> leg_eval c 0.0) (base name) in
    let ecc = Float.sqrt ((e0.(1) *. e0.(1)) +. (e0.(2) *. e0.(2))) in
    if kind <> Lunar then begin
    for j = 1 to 4 do let v = Array.make na 0 in v.(0) <- j; add v infinity done;
    List.iteri (fun pi p ->
      let terms = theory ~n:64 ~mu_i:mu ~ei:e0 ~ni:(nmean_of base name) ~gk:(gm p) ~mu_k:(mu_of p) ~ek:(el_at p 0.0) ~nk:(nmean p) in
      List.iter (fun (ps, qs, s) ->
        for j = -2 to 2 do
          let sz = if abs j = 2 then s *. ecc else s in
          if sz > 2.0 *. tol.(0) then begin let v = Array.make na 0 in v.(0) <- ps + j; v.(pi + 1) <- qs; add v sz end
        done) terms) perts
    end;
    (* at most max_seeds theory seeds, the largest (the identification rounds add what is missing) *)
    let max_seeds = if kind = Small || name = "Pluto-system" then 150 else 300 in
    if Hashtbl.length args > max_seeds then begin
      let l = List.sort (fun (_, a) (_, b) -> compare b a) (Hashtbl.fold (fun v s acc -> (v, s) :: acc) args []) in
      Hashtbl.reset args;
      List.iteri (fun i (v, s) -> if i < max_seeds then Hashtbl.replace args v s) l
    end;
    if lunar_args then begin
      let id = 1 + List.length perts in
      let order = if kind = Lunar then 4 else 3 in
      for kd = -4 to 4 do for kl = -3 to 3 do for klp = -2 to 2 do for kf = -2 to 2 do
        if abs kd + abs kl + abs klp + abs kf <= order then begin
          let v = Array.make na 0 in v.(id) <- kd; v.(id + 1) <- kl; v.(id + 2) <- klp; v.(id + 3) <- kf; add v (2.0 *. tmin) end
      done done done done
    end;
    let freq v = let s = ref 0.0 in Array.iteri (fun j m -> if m <> 0 then s := !s +. (float_of_int m *. rates.(j))) v; Float.abs !s in
    let theta v j = let s = ref 0.0 in Array.iteri (fun a m -> if m <> 0 then s := !s +. (float_of_int m *. argtab.(a).(j))) v; !s in
    let vname v = String.concat "" (List.filter (fun s -> s <> "") (Array.to_list (Array.mapi (fun a m ->
      if m = 0 then "" else Printf.sprintf "%+d%s" m (short arg_names.(a))) v))) in
    (* joint least squares of the three components on a shared basis: Legendre polynomial, then
       per argument uᵏ cos, uᵏ sin for k = 0 … the term's modulation degree: 1 above mod_thr; for
       the Moon's largest inequalities (≥ 10×, ≥ 100× mod_thr) 2 and 3, since over 2000 years
       their amplitudes and phases drift by more than a linear term follows *)
    let mdeg s =
      if kind = Lunar then (if s > 100.0 *. mod_thr then 3 else if s > 10.0 *. mod_thr then 2 else if s > mod_thr then 1 else 0)
      else if s > mod_thr then 1 else 0 in
    let solve ?(only : (int array * int) array option) () =
      let al = match only with
        | Some a -> a
        | None -> Hashtbl.fold (fun v s acc -> (v, mdeg s) :: acc) args [] |> List.sort compare |> Array.of_list in
      let col = Array.make (Array.length al) 0 in
      let m = ref (deg + 1) in
      Array.iteri (fun a (_, md) -> col.(a) <- !m; m := !m + (2 * (md + 1))) al;
      let m = !m in
      let basis x o =
        let j = int_of_float x in
        let u = us.(j) in
        F.legendre deg u o 0;
        Array.iteri (fun a (v, md) ->
          let th = theta v j in
          let c = cos th and s = sin th and b = col.(a) in
          let uk = ref 1.0 in
          for k = 0 to md do
            o.(b + (2 * k)) <- !uk *. c; o.(b + (2 * k) + 1) <- !uk *. s; uk := !uk *. u
          done) al in
      (al, col, m, basis) in
    (* the Moon's 730 000 daily samples: least squares on a fixed pseudo-random 60 000 of them
       (irregular, so no aliasing); residual spectra still use the whole uniform grid *)
    let fitset =
      if kind <> Lunar then Array.init ns Fun.id
      else Array.of_list (List.filter (fun j -> ((j * 2654435761) land 0xfffff) < 0xfffff * 60000 / ns) (List.init ns Fun.id)) in
    let fitall (al, col, m, basis) ys =
      let t1 = Unix.gettimeofday () in
      let c = F.least_squares_multi ~ridge:1e-8 ~ridge_from:(deg + 1) m basis (Array.map float_of_int fitset)
        (Array.map (fun y -> Array.map (fun j -> y.(j)) fitset) ys) in
      log "ephemeris: %s solve %d columns × %d samples: %.1f s" out m (Array.length fitset) (Unix.gettimeofday () -. t1);
      (al, col, m, basis, c) in
    let resid (_, _, m, basis, coefs) ys =
      let o = Array.make m 0.0 in
      Array.mapi (fun c y -> Array.init ns (fun j ->
        basis (float_of_int j) o;
        let s = ref 0.0 in Array.iteri (fun b x -> s := !s +. (x *. o.(b))) coefs.(c); y.(j) -. !s)) ys in
    let impact (al, col, _, _, coefs) a c =
      let b = col.(a) and md = snd al.(a) in
      let cf = coefs.(c) in
      let s = ref 0.0 in
      for k = 0 to md do s := !s +. Float.sqrt ((cf.(b + (2 * k)) ** 2.0) +. (cf.(b + (2 * k) + 1) ** 2.0)) done;
      !s in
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
    (* the Moon's spectrum is dense: more rounds, and half a frequency bin to match (neighbouring
       lines shift a peak estimate by a fraction of a bin) *)
    (* dense spectra: the Moon's, and the small bodies' at their sub-arcsecond targets *)
    let rounds = match kind with Lunar -> 6 | Small -> 16 | Planet -> rounds in
    let npeaks = if kind = Lunar then 16 else 6 in
    let window = if kind = Lunar then 0.5 else 0.25 in
    for round = 1 to rounds do
      let rr = resid !fit res in
      let found = ref 0 in
      Array.iteri (fun c rc ->
        let peaks, _ = N.spectrum_peaks ~dt:(ts.(1) -. ts.(0)) rc ~count:npeaks in
        List.iter (fun (nu, amp) ->
          if amp > tol.(c) then begin
            let best = ref (max_int, 1e9, [||]) in
            let nearest = ref (1e9, [||]) in
            let consider v =
              let d = Float.abs (freq v -. nu) in
              if d < fst !nearest then nearest := (d, Array.copy v);
              if d < window *. resolution then begin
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
            (* lunar inequalities: Delaunay combinations up to order 8 *)
            if lunar_args then begin
              let id = 1 + List.length perts in
              let v = Array.make na 0 in
              for kd = -6 to 6 do for kl = -4 to 4 do for klp = -3 to 3 do for kf = -4 to 4 do
                if abs kd + abs kl + abs klp + abs kf <= 8 then begin
                  v.(id) <- kd; v.(id + 1) <- kl; v.(id + 2) <- klp; v.(id + 3) <- kf; consider v end
              done done done done;
              (* planetary near-commensurabilities a λ_P1 + b λ_P2 (|a|, |b| ≤ 20, period over 30
                 years), each with low-order Delaunay arguments: the great Venus term 18♀ − 16⊕ − l *)
              if kind = Lunar then begin
                let v = Array.make na 0 in
                List.iter (fun k1 -> List.iter (fun k2 -> if k2 > k1 && k2 < id then
                  for a = 1 to 20 do for b = -20 to 20 do
                    if b <> 0 then begin
                      v.(k1) <- a; v.(k2) <- b;
                      for kd = -2 to 2 do for kl = -2 to 2 do for klp = -1 to 1 do for kf = -2 to 2 do
                        if abs kd + abs kl + abs klp + abs kf <= 2 then begin
                          v.(id) <- kd; v.(id + 1) <- kl; v.(id + 2) <- klp; v.(id + 3) <- kf; consider v end
                      done done done done;
                      v.(k1) <- 0; v.(k2) <- 0
                    end done done) others) (List.filter (fun k -> k < id) others)
              end
            end;
            let cur = Hashtbl.fold (fun v e acc -> (v, e) :: acc) args [] in
            let slow = List.filter (fun (v, _) -> freq v < 2.0 *. Float.pi /. (100.0 *. 365.25)) cur in
            List.iter (fun (va, _) -> List.iter (fun (vs, _) ->
              consider (Array.map2 ( + ) va vs); consider (Array.map2 ( - ) va vs)) slow) cur;
            let (bo, bd, v) = !best in
            log "ephemeris: %s round %d peak %.2f d %.4f″ in %s: %s" out round (2.0 *. Float.pi /. nu) (amp /. arcsec) [| "ρ"; "ℓ"; "β" |].(c)
              (if bo = max_int then Printf.sprintf "unidentified (nearest %s off %.1e, limit %.1e, ν %.3e)" (vname (snd !nearest)) (fst !nearest) (window *. resolution) nu else Printf.sprintf "%s (off %.1e%s)" (vname v) bd (if Hashtbl.mem args (canon v) then ", present" else ""));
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
        let w = 2 * (md + 1) in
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
          let uk = ref 1.0 in
          for k = 0 to (Array.length ints / 2) - 1 do
            x := !x +. (q *. !uk *. ((float_of_int ints.(2 * k) *. cs) +. (float_of_int ints.((2 * k) + 1) *. sn)));
            uk := !uk *. tc /. 10.0
          done) terms;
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
    (* the components share one term list: each distinct argument combination once, with the
       coefficients of every component that has it (Ephemeris_types layout) *)
    let comp_rec (poly, q, _) = Printf.sprintf "{ poly = %s; q = %s }" (parr (q /. 10.0) poly) (lit q) in
    let entries v =
      List.filter_map (fun (j, x) -> if x = 0 then None else Some ((remap.(j) * 64) + x + 32)) (List.mapi (fun j x -> (j, x)) (Array.to_list v)) in
    let (shared_terms, shared_coef) = merge_terms (Array.map (fun (_, _, t) -> Array.map (fun (v, ints) -> (entries v, ints)) t) qcomps) in
    let ebuf = Buffer.create 65536 in
    Printf.bprintf ebuf "let %s_domain = (%s, %s)\n" out (lit lo) (lit hi);
    Printf.bprintf ebuf "let %s : Ephemeris_types.body = {\n  mu = %s;\n  el = [|%s|];\n  args = [|%s|];\n  kmax = %s;\n  comps = [|%s;\n    %s;\n    %s|];\n  terms = %s;\n  coef = %s;\n}\n\n"
      out (lit mu)
      (String.concat ";" (Array.to_list ((fun e c -> let pc = F.legendre_to_power (Array.length c - 1) (uscale name /. 36525.0) c in
        parr (if e = 0 then 1e-11 *. Float.abs pc.(0) else 1e-11) (if e = 5 then mod2pi pc else pc)) |> fun f -> Array.mapi f (base name))))
      (String.concat ";" (Array.to_list (Array.map (fun j -> parr 1e-11 arg_polys.(j)) kept)))
      (iarr (Array.map (fun j -> used.(j)) kept)) (comp_rec qcomps.(0)) (comp_rec qcomps.(1)) (comp_rec qcomps.(2))
      (iarr shared_terms) (iarr shared_coef);
    (Buffer.contents buf, Buffer.contents ebuf) in
  (* The true (osculating) lunar node and apogee as series of the two vectors that define them, in
     the mean ecliptic and equinox of date: the orbit normal's ecliptic components
     (k_x, k_y) = sin i (sin Ω, −cos Ω) and the eccentricity vector (e_x, e_y), from the oracle's
     geocentric Moon (h = r × v, e = (v × h)/μ − r̂, Spec.Moon). Arguments: Ω + θ for k and
     ϖ + θ = (F + Ω − l) + θ for e, θ a Delaunay combination; amplitudes by least squares on the
     Moon's daily samples; residual lines identified within the same families. The runtime takes
     the longitudes by atan2 and the rates from the series' derivative. *)
  let derive_points () =
    let tstart = Unix.gettimeofday () in
    let r = Hashtbl.find rows "Moon" in
    let ts = Array.map fst r in
    let ns = Array.length ts in
    let mu = mu_of "Moon" in
    (* J2000 ecliptic → ICRF → mean ecliptic and equinox of date (module 4's angles) *)
    let g0 = Frames_data.fw_gamma.(0) *. arcsec and p0 = Frames_data.fw_phi.(0) *. arcsec and s0 = Frames_data.fw_psi.(0) *. arcsec in
    let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
    let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
    let to_date t v =
      let tc = t /. 36525.0 in
      let g = horner Frames_data.fw_gamma tc *. arcsec and p = horner Frames_data.fw_phi tc *. arcsec
      and q = horner Frames_data.fw_psi tc *. arcsec in
      r3 (-.q) (r1 p (r3 g (r3 (-.g0) (r1 (-.p0) (r3 s0 v))))) in
    let kx = Array.make ns 0.0 and ky = Array.make ns 0.0 and ex = Array.make ns 0.0 and ey = Array.make ns 0.0 in
    Array.iteri (fun j (t, st) ->
      let rx = st.(0) and ry = st.(1) and rz = st.(2) and vx = st.(3) and vy = st.(4) and vz = st.(5) in
      let hx = (ry *. vz) -. (rz *. vy) and hy = (rz *. vx) -. (rx *. vz) and hz = (rx *. vy) -. (ry *. vx) in
      let hn = Float.sqrt ((hx *. hx) +. (hy *. hy) +. (hz *. hz)) in
      let rn = Float.sqrt ((rx *. rx) +. (ry *. ry) +. (rz *. rz)) in
      let cx = (vy *. hz) -. (vz *. hy) and cy = (vz *. hx) -. (vx *. hz) and cz = (vx *. hy) -. (vy *. hx) in
      let (a, b, _) = to_date t (hx /. hn, hy /. hn, hz /. hn) in
      let (c, d, _) = to_date t ((cx /. mu) -. (rx /. rn), (cy /. mu) -. (ry /. rn), (cz /. mu) -. (rz /. rn)) in
      kx.(j) <- a; ky.(j) <- b; ex.(j) <- c; ey.(j) <- d) r;
    let polys = [| Frames_data.arg_d; Frames_data.arg_l; Frames_data.arg_lp; Frames_data.arg_f; Frames_data.arg_om |] in
    let polys = Array.map (Array.map (fun x -> x *. arcsec)) polys in
    let argtab = Array.map (fun c -> Array.map (fun t -> horner c (t /. 36525.0)) ts) polys in
    let rates = Array.map (fun c -> (horner c (ts.(ns - 1) /. 36525.0) -. horner c (ts.(0) /. 36525.0)) /. (ts.(ns - 1) -. ts.(0))) polys in
    let us = Array.map (fun t -> t /. 365250.0) ts in
    let fitset = Array.of_list (List.filter (fun j -> ((j * 2654435761) land 0xfffff) < 0xfffff * 60000 / ns) (List.init ns Fun.id)) in
    let resolution = 2.0 *. Float.pi /. (ts.(ns - 1) -. ts.(0)) in
    let theta v j = let s = ref 0.0 in Array.iteri (fun a m -> if m <> 0 then s := !s +. (float_of_int m *. argtab.(a).(j))) v; !s in
    let freq v = let s = ref 0.0 in Array.iteri (fun a m -> if m <> 0 then s := !s +. (float_of_int m *. rates.(a))) v; Float.abs !s in
    (* one vector: family base (Ω or ϖ), targets (x, y), tolerance on the vector *)
    let series name (base : int array) (xs : float array) (ys : float array) tol =
      (* value: the term's size (its modulation degree grows with it, as for the Moon) *)
      let args = Hashtbl.create 512 in
      let add ?(size = 0.0) v = if Array.exists (fun x -> x <> 0) v then
        Hashtbl.replace args (Array.copy v) (Float.max size (Option.value (Hashtbl.find_opt args v) ~default:0.0)) in
      let mdeg s = if s > 3000.0 *. tol then 3 else if s > 300.0 *. tol then 2 else if s > 30.0 *. tol then 1 else 0 in
      let comb kd kl klp kf = Array.mapi (fun a b -> b + (match a with 0 -> kd | 1 -> kl | 2 -> klp | 3 -> kf | _ -> 0)) base in
      for kd = -4 to 4 do for kl = -3 to 3 do for klp = -2 to 2 do for kf = -2 to 2 do
        if abs kd + abs kl + abs klp + abs kf <= 3 then add ~size:(if (kd, kl, klp, kf) = (0, 0, 0, 0) then infinity else 0.0) (comb kd kl klp kf)
      done done done done;
      let deg = 4 in
      let fit () =
        let al = Hashtbl.fold (fun v s acc -> (v, mdeg s) :: acc) args [] |> List.sort compare |> Array.of_list in
        let col = Array.make (Array.length al) 0 in
        let m = ref (deg + 1) in
        Array.iteri (fun a (_, md) -> col.(a) <- !m; m := !m + (2 * (md + 1))) al;
        let m = !m in
        let basis x o =
          let j = int_of_float x in
          let u = us.(j) in
          F.legendre deg u o 0;
          Array.iteri (fun a (v, md) ->
            let th = theta v j in
            let c = cos th and s = sin th and b = col.(a) in
            let uk = ref 1.0 in
            for k = 0 to md do o.(b + (2 * k)) <- !uk *. c; o.(b + (2 * k) + 1) <- !uk *. s; uk := !uk *. u done) al in
        let c = F.least_squares_multi ~ridge:1e-8 ~ridge_from:(deg + 1) m basis (Array.map float_of_int fitset)
          [| Array.map (fun j -> xs.(j)) fitset; Array.map (fun j -> ys.(j)) fitset |] in
        (al, col, m, basis, c) in
      let impact (al, col, _, _, c) a =
        let b = col.(a) and md = snd al.(a) in
        Array.fold_left (fun acc cf ->
          let s = ref 0.0 in
          for k = 0 to md do s := !s +. Float.sqrt ((cf.(b + (2 * k)) ** 2.0) +. (cf.(b + (2 * k) + 1) ** 2.0)) done;
          Float.max acc !s) 0.0 c in
      let prune f = let (al, _, _, _, _) = f in
        Array.iteri (fun a (v, _) -> let i = impact f a in if i < tol then Hashtbl.remove args v else Hashtbl.replace args v i) al; fit () in
      let f = ref (prune (fit ())) in
      for round = 1 to 4 do
        let (_, _, m, basis, c) = !f in
        let o = Array.make m 0.0 in
        let res = Array.init 2 (fun k -> let y = if k = 0 then xs else ys in Array.init ns (fun j ->
          basis (float_of_int j) o; let s = ref 0.0 in Array.iteri (fun b x -> s := !s +. (x *. o.(b))) c.(k); y.(j) -. !s)) in
        let found = ref 0 in
        Array.iter (fun rc ->
          let peaks, _ = N.spectrum_peaks ~dt:(ts.(1) -. ts.(0)) rc ~count:10 in
          List.iter (fun (nu, amp) ->
            if amp > tol then begin
              let best = ref (max_int, [||]) in
              for kd = -6 to 6 do for kl = -4 to 4 do for klp = -3 to 3 do for kf = -4 to 4 do
                if abs kd + abs kl + abs klp + abs kf <= 7 then begin
                  let v = comb kd kl klp kf in
                  if Float.abs (freq v -. nu) < 0.5 *. resolution then begin
                    let o = abs kd + abs kl + abs klp + abs kf in
                    if o < fst !best then best := (o, v) end end
              done done done done;
              if fst !best < max_int && not (Hashtbl.mem args (snd !best)) then (add (snd !best); incr found)
            end) peaks) res;
        log "ephemeris: %s round %d: %d lines added" name round !found;
        if !found > 0 then f := prune (fit ())
      done;
      (* quantized emission and its own check: the longitude from atan2 of the series *)
      let (al, col, _, _, c) = !f in
      let q = tol /. 8.0 in
      let comp k =
        let cf = c.(k) in
        let poly = F.legendre_to_power deg 10.0 (Array.sub cf 0 (deg + 1)) in
        let terms = Array.mapi (fun a (v, md) -> (v, Array.init (2 * (md + 1)) (fun x -> Float.to_int (Float.round (cf.(col.(a) + x) /. q))))) al in
        (poly, terms) in
      let cx = comp 0 and cy = comp 1 in
      let ev (poly, terms) j =
        let tc = ts.(j) /. 36525.0 in
        let x = ref (horner poly tc) in
        Array.iter (fun (v, i) -> let th = theta v j in let cs = cos th and sn = sin th in
          let uk = ref 1.0 in
          for k = 0 to (Array.length i / 2) - 1 do
            x := !x +. (q *. !uk *. ((float_of_int i.(2 * k) *. cs) +. (float_of_int i.((2 * k) + 1) *. sn))); uk := !uk *. tc /. 10.0
          done) terms;
        !x in
      (cx, cy, q, al, ev) in
    (* each vector in its own mean frame: S = z e^{−iφ̄}, φ̄ the mean node Ω̄ or the mean perigee
       ϖ̄ = F + Ω − l (module 4), z = −k_y + i k_x (node) or e_x + i e_y (perigee). S varies slowly;
       its terms are Delaunay combinations only, and the longitude is φ̄ + arg S exactly. *)
    let mean_of c = Array.map (fun t -> horner c (t /. 36525.0)) ts in
    let omega = mean_of polys.(4) in
    let varpi = Array.map2 ( +. ) (mean_of polys.(3)) (Array.map2 ( -. ) omega (mean_of polys.(1))) in
    let rotated zr zi phi = (Array.init ns (fun j -> (zr j *. cos phi.(j)) +. (zi j *. sin phi.(j))),
                             Array.init ns (fun j -> (zi j *. cos phi.(j)) -. (zr j *. sin phi.(j)))) in
    let (nre, nim) = rotated (fun j -> -.ky.(j)) (fun j -> kx.(j)) omega in
    let (are, aim) = rotated (fun j -> ex.(j)) (fun j -> ey.(j)) varpi in
    let zero = [| 0; 0; 0; 0; 0 |] in
    let (nx, ny, nq, nal, nev) = series "true node" zero nre nim (0.0898 *. 9.0 *. arcsec) in
    let (ax, ay, aq, aal, aev) = series "true apogee" zero are aim (0.0549 *. 170.0 *. arcsec) in
    let wn = ref 0.0 and wa = ref 0.0 and jn = ref 0 and ja = ref 0 and wn2 = ref 0.0 and wa2 = ref 0.0 in
    for j = 0 to ns - 1 do
      let node = omega.(j) +. Float.atan2 (nev ny j) (nev nx j) and node0 = Float.atan2 kx.(j) (-.ky.(j)) in
      let apo = varpi.(j) +. Float.atan2 (aev ay j) (aev ax j) +. Float.pi and apo0 = Float.atan2 (-.ey.(j)) (-.ex.(j)) in
      let en = Float.abs (wrap (node -. node0)) and ea = Float.abs (wrap (apo -. apo0)) in
      if en > !wn then (wn := en; jn := j);
      if ea > !wa then (wa := ea; ja := j);
      if Float.abs ts.(j) < 73050.0 then (wn2 := Float.max !wn2 en; wa2 := Float.max !wa2 ea)
    done;
    let yr j = 2000.0 +. (ts.(j) /. 365.25) in
    log "ephemeris: true node %d terms, max %.2f″ (year %.0f; 1800–2200 %.2f″); true apogee %d terms, max %.2f″ (year %.0f; 1800–2200 %.2f″) vs the oracle's osculating values; %.0f s"
      (Array.length nal) (!wn /. arcsec) (yr !jn) (!wn2 /. arcsec) (Array.length aal) (!wa /. arcsec) (yr !ja) (!wa2 /. arcsec)
      (Unix.gettimeofday () -. tstart);
    let lit x = Printf.sprintf "%.17g" x in
    let iarr a = "[|" ^ String.concat ";" (Array.to_list (Array.map string_of_int a)) ^ "|]" in
    let rec_of q (poly, terms) =
      let hdr = List.concat_map (fun (v, ints) ->
        let nz = List.filter (fun (_, x) -> x <> 0) (List.mapi (fun j x -> (j, x)) (Array.to_list v)) in
        ((Array.length ints / 2) - 1 + (8 * List.length nz)) :: List.map (fun (j, x) -> (j * 64) + x + 32) nz) (Array.to_list terms) in
      Printf.sprintf "{ poly = [|%s|]; q = %s; terms = %s; coef = %s }" (String.concat ";" (Array.to_list (Array.map lit poly)))
        (lit q) (iarr (Array.of_list hdr)) (iarr (Array.concat (List.map snd (Array.to_list terms)))) in
    let kmax al = Array.init 5 (fun a -> Array.fold_left (fun m (v, _) -> max m (abs v.(a))) 0 al) in
    let args = "[|" ^ String.concat ";" (Array.to_list (Array.map (fun c -> "[|" ^ String.concat ";" (Array.to_list (Array.map lit c)) ^ "|]") polys)) ^ "|]" in
    ignore rec_of;
    (* one term list, x and y coefficients per term (the series are fitted jointly on the same args) *)
    let vec name q al (px, tx) (py, ty) =
      let hdr = List.concat_map (fun ((v, _), (_, ints)) ->
        let nz = List.filter (fun (_, x) -> x <> 0) (List.mapi (fun j x -> (j, x)) (Array.to_list v)) in
        ((Array.length ints / 2) - 1 + (8 * List.length nz)) :: List.map (fun (j, x) -> (j * 64) + x + 32) nz)
        (List.combine (Array.to_list al) (Array.to_list tx)) in
      let flat t = Array.concat (List.map snd (Array.to_list t)) in
      let parr a = "[|" ^ String.concat ";" (Array.to_list (Array.map lit a)) ^ "|]" in
      Printf.sprintf "let %s : Ephemeris_types.vec2 = {\n  v_args = %s;\n  v_kmax = %s;\n  v_px = %s;\n  v_py = %s;\n  v_q = %s;\n  v_terms = %s;\n  v_cx = %s;\n  v_cy = %s;\n}\n\n"
        name args (iarr (kmax al)) (parr px) (parr py) (lit q) (iarr (Array.of_list hdr)) (iarr (flat tx)) (iarr (flat ty)) in
    vec "moon_node" nq nal nx ny ^ vec "moon_apse" aq aal ax ay in
  let chosen = match only with None -> bodies | Some l -> List.filter (fun (_, o, _, _, _, _) -> List.mem o l) bodies in
  let ds = List.map (fun b -> Domain.spawn (fun () -> derive b)) chosen in
  print_string "(* Generated by ocaml/gen/ephemeris_gen.ml from the oracle of Spec.Dynamics (Spec.Ephemeris).\n   Do not edit. Heliocentric, mean ecliptic and equinox of J2000; see ephemeris_types.ml. *)\n\n";
  let pts = match only with
    | None -> Some (Domain.spawn derive_points)
    | Some l when List.mem "moon" l || List.mem "points" l -> Some (Domain.spawn derive_points)
    | Some _ -> None in
  List.iter (fun d -> let (l, e) = Domain.join d in prerr_string l; print_string e) ds;
  Option.iter (fun d -> print_string (Domain.join d)) pts;
  (* the nutation in longitude (module 4's series) in the same component format, so one evaluator
     serves both: Δψ = Σ (c₀ + c₁T) sin θ + c₂ cos θ (arcsec), θ over l, l′, F, D, Ω; degrees,
     quantized to 1e-6″ *)
  let nt = Frames_data.nutation_terms in
  let mul = Frames_data.nutation_multipliers and cf = Frames_data.nutation_coefficients in
  let q = 1e-6 in
  let hdr = ref [] and ints = ref [] and eints = ref [] and kmax = Array.make 5 0 in
  for i = 0 to nt - 1 do
    let m = Array.sub mul (5 * i) 5 in
    let nz = List.filter (fun (_, x) -> x <> 0) (List.mapi (fun j x -> (j, x)) (Array.to_list m)) in
    Array.iteri (fun j x -> kmax.(j) <- max kmax.(j) (abs x)) m;
    hdr := !hdr @ ((1 + (8 * List.length nz)) :: List.map (fun (j, x) -> (j * 64) + x + 32) nz);
    let r x = Float.to_int (Float.round (x /. q)) in
    ints := !ints @ [ r cf.((6 * i) + 2); r cf.(6 * i); 0; r (10.0 *. cf.((6 * i) + 1)) ];
    (* Δε = Σ (c₃ + c₄T) cos θ + c₅ sin θ *)
    eints := !eints @ [ r cf.((6 * i) + 3); r cf.((6 * i) + 5); r (10.0 *. cf.((6 * i) + 4)); 0 ]
  done;
  let lit x = Printf.sprintf "%.17g" x in
  let polys = [| Frames_data.arg_l; Frames_data.arg_lp; Frames_data.arg_f; Frames_data.arg_d; Frames_data.arg_om |] in
  (* back into (entries, coefficients) per term, then the shared layout *)
  let split hdr ints =
    let h = Array.of_list hdr and c = Array.of_list ints in
    let out = ref [] and p = ref 0 and q = ref 0 in
    while !p < Array.length h do
      let ord = h.(!p) land 7 and cnt = h.(!p) lsr 3 in
      out := (Array.to_list (Array.sub h (!p + 1) cnt), Array.sub c !q (2 * (ord + 1))) :: !out;
      p := !p + cnt + 1; q := !q + (2 * (ord + 1))
    done;
    Array.of_list (List.rev !out) in
  let (nterms, ncoef) = merge_terms [| split !hdr !ints; split !hdr !eints |] in
  let iarr a = String.concat ";" (Array.to_list (Array.map string_of_int a)) in
  Printf.printf "let nutation : Ephemeris_types.nut = {\n  n_args = [|%s|];\n  n_kmax = [|%s|];\n  n_comps = [|{ poly = [|0.|]; q = %s };\n    { poly = [|0.|]; q = %s }|];\n  n_terms = [|%s|];\n  n_coef = [|%s|];\n}\n"
    (String.concat ";" (Array.to_list (Array.map (fun c -> "[|" ^ String.concat ";" (Array.to_list (Array.map (fun x -> lit (x *. arcsec)) c)) ^ "|]") polys)))
    (String.concat ";" (Array.to_list (Array.map string_of_int kmax)))
    (lit (q /. 3600.0)) (lit (q /. 3600.0)) (iarr nterms) (iarr ncoef);
  log "ephemeris: done in %.0f s" (Unix.gettimeofday () -. t0)
