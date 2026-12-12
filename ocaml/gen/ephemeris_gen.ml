(* Stage D of module 5 (Spec.Ephemeris): derives, from the oracle of Spec.Dynamics, a random-access
   representation of every heliocentric body in the mean ecliptic and equinox of date:
     position(t) = K(t) + |K| (a(t) u + b(t) v + c(t) w)
   K = Kepler orbit (Spec.Orbit.state) of polynomial mean equinoctial elements; u, v, w the radial,
   along-track and normal unit vectors of K. Curvilinear residual (Spec.Ephemeris.curvilinear):
     position = |K| e^ρ (cos β (cos λ u + sin λ v) + sin β w),
   ρ, λ, β = polynomial + dictionary terms in the mean longitudes (Spec.Ephemeris).
   The date frame is module 4's derived precession (Frames_data: R3(−ψ̄)·R1(φ̄)·R3(γ̄)).
   Deterministic in the inputs; reads no reference data. Emits ephemeris_data.ml. *)

module D = Celestine_oracle.Dynamics
module Orb = Celestine_core.Orbit
module F = Celestine_gen.Fit
module N = Celestine_gen.Naff
module Dc = Celestine_gen.Dict

let arcsec = Float.pi /. 648000.0
let log fmt = Printf.eprintf (fmt ^^ "\n%!")
let poly_deg = try int_of_string (Sys.getenv "EPH_POLY_DEG") with Not_found -> 12
let el_deg = try int_of_string (Sys.getenv "EPH_EL_DEG") with Not_found -> 6
(* mean longitudes keep the long-period inequalities (≈ 900-year great inequality): degree 12 *)
let lam_deg = try int_of_string (Sys.getenv "EPH_LAM_DEG") with Not_found -> 12

(* ecliptic-of-date rotation from Frames_data (arcsec polynomials) *)
let horner c t = Array.fold_right (fun a acc -> a +. (t *. acc)) c 0.0
let rot t =
  let tc = t /. 36525.0 in
  let g = horner Frames_data.fw_gamma tc *. arcsec and p = horner Frames_data.fw_phi tc *. arcsec
  and s = horner Frames_data.fw_psi tc *. arcsec in
  fun (x, y, z) ->
    let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
    let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
    r3 (-.s) (r1 p (r3 g (x, y, z)))

(* bodies: oracle name, emitted name, sampling cadence (days), tolerance factor (min geocentric /
   heliocentric distance, so a heliocentric angle error maps to ≤ target geocentric) *)
(* representation tolerance (geocentric arcsec): half of main's precision budget per body
   (budgets.json: Sun 0.33″ → Earth 0.15, Mercury 1.21, Venus 0.61, Mars 1.24, Jupiter 1.43,
   Saturn 1.8, Uranus 3.6, Neptune 4.9, Pluto 3.4); small bodies 0.5″ (main's precise module is
   ≈ 1″). Applied over 1000–3000 where main's budgets only cover 1800–2200. *)
let bodies =
  [ ("Mercury", "mercury", 2.0, 1.0, 0.6); ("Venus", "venus", 2.0, 0.36, 0.3); ("Earth", "earth", 2.0, 1.0, 0.15);
    ("Mars-system", "mars", 4.0, 0.25, 0.6); ("Jupiter-system", "jupiter", 8.0, 0.8, 0.7);
    ("Saturn-system", "saturn", 8.0, 0.9, 0.9); ("Uranus-system", "uranus", 8.0, 0.95, 1.8);
    ("Neptune-system", "neptune", 8.0, 0.97, 2.4); ("Pluto-system", "pluto", 8.0, 0.97, 1.7);
    ("Chiron", "chiron", 4.0, 0.9, 0.5); ("asteroid-1", "ceres", 4.0, 0.6, 0.5); ("asteroid-2", "pallas", 4.0, 0.5, 0.5);
    ("asteroid-3", "juno", 4.0, 0.5, 0.5); ("asteroid-4", "vesta", 4.0, 0.5, 0.5) ]

let () =
  let sys = D.read Sys.argv.(1) in
  let only = match Sys.argv with [| _; _ |] -> None | a when a.(2) = "" || a.(2) = "all" -> None | a -> Some (String.split_on_char ',' a.(2)) in
  let years = try float_of_string Sys.argv.(3) with _ -> 1000.0 in
  let target = (try float_of_string Sys.argv.(4) with _ -> 0.05) *. arcsec in
  let bodies = match only with None -> bodies | Some l -> List.filter (fun (_, n, _, _, _) -> List.mem n l) bodies in
  let h = 0.0625 in
  let steps = int_of_float (years *. 365.25 /. h) in
  (* collect raw heliocentric ICRF states at every cadence point *)
  let store = Hashtbl.create 16 in
  let all = [ ("Mercury", 2.0); ("Venus", 2.0); ("Earth", 2.0); ("Mars-system", 4.0); ("Jupiter-system", 8.0);
              ("Saturn-system", 8.0); ("Uranus-system", 8.0); ("Neptune-system", 8.0); ("Pluto-system", 8.0) ] in
  List.iter (fun (name, cad) -> Hashtbl.replace store name (cad, ref [])) all;
  List.iter (fun (name, _, cad, _, _) -> if not (Hashtbl.mem store name) then Hashtbl.replace store name (cad, ref [])) bodies;
  let visit dir s p v _k =
    if not (s = 0 && dir < 0.0) then begin
      let t = float_of_int s *. h *. dir in
      Hashtbl.iter
        (fun name (cad, acc) ->
          let per = int_of_float (cad /. h) in
          if s mod per = 0 then begin
            let b = D.index sys name in
            acc := (t, Array.init 6 (fun i -> if i < 3 then p.((3 * b) + i) -. p.(i) else v.((3 * b) + i - 3) -. v.(i - 3))) :: !acc
          end)
        store
    end
  in
  let axis = Frames_data.initial_axis in
  D.integrate ~axis sys ~h ~steps (visit 1.0);
  D.integrate ~axis sys ~h:(-.h) ~steps (visit (-1.0));
  let buf = Buffer.create (1 lsl 20) in
  let pr fmt = Printf.bprintf buf fmt in
  let lit x = let s = Printf.sprintf "%.17g" x in if String.contains s '.' || String.contains s 'e' || String.contains s 'n' then s else s ^ "." in
  let arr a = "[| " ^ String.concat "; " (Array.to_list (Array.map lit a)) ^ " |]" in
  pr "(* Generated by ocaml/gen/ephemeris_gen.ml from the oracle of Spec.Dynamics (Spec.Ephemeris). Do\n   not edit. Mean elements: polynomials in T (Julian centuries TDB from J2000) of a (AU), h, k,\n   p, q, λ (rad). Residual components a, b, c: polynomial in T + lines (ν rad/day; c₀, s₀, c₁, s₁),\n   relative to |K|. *)\n\n";
  (* phase 1: date-frame states and mean equinoctial elements (degree el_deg) of every body *)
  let prepared = Hashtbl.create 16 in
  let prepare name =
    match Hashtbl.find_opt prepared name with
    | Some x -> x
    | None ->
        let _, acc = Hashtbl.find store name in
        let rows = Array.of_list !acc in
        Array.sort (fun (a, _) (b, _) -> compare a b) rows;
        let ts = Array.map fst rows in
        let mu = sys.D.gm.(0) +. sys.D.gm.(D.index sys name) in
        let states = Array.map (fun (t, s) ->
          let r = rot t and rp = rot (t +. 0.5) and rm = rot (t -. 0.5) in
          let x, y, z = r (s.(0), s.(1), s.(2)) in
          let vx, vy, vz = r (s.(3), s.(4), s.(5)) in
          let (xp, yp, zp) = rp (s.(0), s.(1), s.(2)) and (xm, ym, zm) = rm (s.(0), s.(1), s.(2)) in
          [| x; y; z; vx +. (xp -. xm); vy +. (yp -. ym); vz +. (zp -. zm) |]) rows in
        let els = Array.map (Orb.elements_of_state mu) states in
        let lam = F.unwrap (Array.map (fun e -> e.(5)) els) in
        let fit i =
          let d = if i = 5 then lam_deg else el_deg in
          F.legendre_to_power d 10.0
            (F.least_squares (d + 1) (fun t o -> F.legendre d (t /. 36525.0 /. 10.0) o 0) ts
               (if i = 5 then lam else Array.map (fun e -> e.(i)) els)) in
        let mean = Array.init 6 fit in
        if Sys.getenv_opt "EPH_ELDEBUG" <> None then
          Array.iteri (fun i nm ->
            let raw = if i = 5 then lam else Array.map (fun e -> e.(i)) els in
            let r = Array.mapi (fun j t -> raw.(j) -. horner mean.(i) (t /. 36525.0)) ts in
            let peaks, _ = N.spectrum_peaks ~dt:(ts.(1) -. ts.(0)) r ~count:4 in
            log "  elements %s %s: max dev %.3e; lines %s" name nm (N.maxabs r)
              (String.concat ", " (List.map (fun (nu, a) -> Printf.sprintf "%.3e rad/d (%.0f d) %.2e" nu (2.0 *. Float.pi /. nu) a) peaks)))
            [| "a"; "h"; "k"; "p"; "q"; "lambda" |];
        let x = (ts, states, mu, mean) in
        Hashtbl.replace prepared name x;
        x
  in
  let mean_lambda name = let _, _, _, m = prepare name in m.(5) in
  let planets = [| "Mercury"; "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system"; "Pluto-system" |] in
  (* perturbers whose mean longitudes enter each body's dictionary *)
  let perturbers name =
    match name with
    | "Mercury" -> [ "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system" ]
    | "Venus" -> [ "Mercury"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system" ]
    | "Earth" -> [ "Mercury"; "Venus"; "Mars-system"; "Jupiter-system"; "Saturn-system" ]
    | "Mars-system" -> [ "Earth"; "Jupiter-system"; "Saturn-system"; "Venus"; "Mercury" ]
    | "Jupiter-system" -> [ "Saturn-system"; "Uranus-system"; "Neptune-system" ]
    | "Saturn-system" -> [ "Jupiter-system"; "Uranus-system"; "Neptune-system" ]
    | "Uranus-system" -> [ "Jupiter-system"; "Saturn-system"; "Neptune-system" ]
    | "Neptune-system" -> [ "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Pluto-system" ]
    | "Pluto-system" -> [ "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system" ]
    | _ -> [ "Jupiter-system"; "Saturn-system"; "Mars-system"; "Uranus-system" ]
  in
  ignore planets;
  (* mean elements of every planet first (shared, read-only afterwards), then the bodies in parallel *)
  Array.iter (fun nm -> ignore (prepare nm)) [| "Mercury"; "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system"; "Pluto-system" |];
  List.iter (fun (nm, _, _, _, _) -> ignore (prepare nm)) bodies;
  let derive (name, out, cad, factor, body_tol) =
      let buf = Buffer.create (1 lsl 18) in
      let pr fmt = Printf.bprintf buf fmt in
      let ts, states, mu, mean = prepare name in
      (* small bodies: derived over 1600–2500 (their reference span; mutual asteroid encounters make
         their motion far from quasi-periodic over two millennia) *)
      let small = not (List.mem name [ "Mercury"; "Venus"; "Earth"; "Mars-system"; "Jupiter-system"; "Saturn-system"; "Uranus-system"; "Neptune-system"; "Pluto-system" ]) in
      let ts, states, mean =
        if not small then (ts, states, mean)
        else begin
          let keep = Array.of_list (List.filter (fun i -> ts.(i) >= -146100.0 && ts.(i) <= 182625.0) (List.init (Array.length ts) Fun.id)) in
          let ts = Array.map (fun i -> ts.(i)) keep and states = Array.map (fun i -> states.(i)) keep in
          let els = Array.map (Orb.elements_of_state mu) states in
          let lam = F.unwrap (Array.map (fun e -> e.(5)) els) in
          let fit i =
            let d = if i = 5 then lam_deg else el_deg in
            F.legendre_to_power d 10.0
              (F.least_squares (d + 1) (fun t o -> F.legendre d (t /. 36525.0 /. 10.0) o 0) ts
                 (if i = 5 then lam else Array.map (fun e -> e.(i)) els)) in
          (ts, states, Array.init 6 fit)
        end
      in
      let n = Array.length ts in
      (* arguments: self λ, perturbers' λ, and D (lunar elongation, module 4) for Earth *)
      (* arguments: self λ, perturbers' λ, D (lunar elongation, module 4) for Earth, and the body's
         slow near-resonant combinations (great inequality etc.), whose multiples ±1..±3 are
         combined with every ordinary candidate *)
      let lam = mean_lambda in
      let comb terms = List.fold_left (fun acc (k, nm) -> Array.mapi (fun i x -> x +. (float_of_int k *. (lam nm).(i))) acc) (Array.make (lam_deg + 1) 0.0) terms in
      let slow =
        match name with
        | "Jupiter-system" | "Saturn-system" -> [ comb [ (2, "Jupiter-system"); (-5, "Saturn-system") ] ]
        | "Uranus-system" | "Neptune-system" -> [ comb [ (1, "Uranus-system"); (-2, "Neptune-system") ] ]
        | "Pluto-system" -> [ comb [ (3, "Pluto-system"); (-2, "Neptune-system") ] ]
        | "Venus" | "Earth" -> [ comb [ (13, "Earth"); (-8, "Venus") ] ]
        | _ -> []
      in
      let arg_polys =
        Array.of_list
          ((mean.(5) :: List.map mean_lambda (perturbers name))
           @ (if name = "Earth" then List.map (fun a -> Array.map (fun c -> c *. arcsec) a)
                [ Frames_data.arg_d; Frames_data.arg_l; Frames_data.arg_f ] else [])
           @ slow) in
      let args = Array.map (fun c -> Array.map (fun t -> horner c (t /. 36525.0)) ts) arg_polys in
      let na = Array.length args in
      let nslow = List.length slow in
      let nreg = na - nslow in
      (* candidate multipliers: self ±ks with one perturber ±kp, or two perturbers ±k2; then each
         with ±1..±3 of every slow argument *)
      let ks, kp, k2 = match name with
        | "Jupiter-system" | "Saturn-system" -> (8, 8, 3)
        | "Uranus-system" | "Neptune-system" | "Pluto-system" -> (6, 6, 3)
        | _ -> (6, 6, 2) in
      let kmax = max ks kp in
      let base = ref [] in
      for s0 = -ks to ks do
        for j = 1 to nreg - 1 do
          for a = -kp to kp do
            if a <> 0 then begin let k = Array.make na 0 in k.(0) <- s0; k.(j) <- a; base := k :: !base end
          done
        done;
        (let k = Array.make na 0 in k.(0) <- s0; base := k :: !base);
        for j1 = 1 to nreg - 1 do for j2 = j1 + 1 to nreg - 1 do
          for a = -k2 to k2 do for b = -k2 to k2 do
            if a <> 0 && b <> 0 && abs s0 <= k2 then begin
              let k = Array.make na 0 in k.(0) <- s0; k.(j1) <- a; k.(j2) <- b; base := k :: !base end
          done done done done
      done;
      let cands = ref [] in
      List.iter (fun k ->
        cands := k :: !cands;
        for si = 0 to nslow - 1 do
          for m = -3 to 3 do
            if m <> 0 then begin let k' = Array.copy k in k'.(nreg + si) <- m; cands := k' :: !cands end
          done
        done) !base;
      let cands = List.filter (fun k -> Array.exists (fun x -> x <> 0) k) !cands in
      (* keep one of each ±k pair (cos/sin both fitted) *)
      let canon k = let first = Array.fold_left (fun acc x -> if acc = 0 then x else acc) 0 k in if first < 0 then Array.map (fun x -> -x) k else k in
      let seen = Hashtbl.create 4096 in
      let cands = Array.of_list (List.filter_map (fun k -> let c = canon k in if Hashtbl.mem seen c then None else (Hashtbl.replace seen c (); Some c)) cands) in
      (* residuals in K's local frame, relative to |K| *)
      let ra = Array.make n 0.0 and rb = Array.make n 0.0 and rc = Array.make n 0.0 in
      let k = Array.make 6 0.0 in
      Array.iteri (fun i t ->
        let tc = t /. 36525.0 in
        let e j = horner mean.(j) tc in
        Orb.state mu (e 0) (e 1) (e 2) (e 3) (e 4) (e 5) 30 k;
        let kn = Float.sqrt ((k.(0) *. k.(0)) +. (k.(1) *. k.(1)) +. (k.(2) *. k.(2))) in
        let u = [| k.(0) /. kn; k.(1) /. kn; k.(2) /. kn |] in
        let wx = (k.(1) *. k.(5)) -. (k.(2) *. k.(4)) and wy = (k.(2) *. k.(3)) -. (k.(0) *. k.(5))
        and wz = (k.(0) *. k.(4)) -. (k.(1) *. k.(3)) in
        let wn = Float.sqrt ((wx *. wx) +. (wy *. wy) +. (wz *. wz)) in
        let w = [| wx /. wn; wy /. wn; wz /. wn |] in
        let v = [| (w.(1) *. u.(2)) -. (w.(2) *. u.(1)); (w.(2) *. u.(0)) -. (w.(0) *. u.(2)); (w.(0) *. u.(1)) -. (w.(1) *. u.(0)) |] in
        (* curvilinear residual: log radius ratio, along-track angle, out-of-plane angle of the
           true position in K's local frame (Spec.Ephemeris.curvilinear), so large along-track
           displacements (the great inequality) leave no quadratic radial cross terms *)
        let dot a b = (a.(0) *. b.(0)) +. (a.(1) *. b.(1)) +. (a.(2) *. b.(2)) in
        let pp = [| states.(i).(0); states.(i).(1); states.(i).(2) |] in
        let pu = dot pp u and pv = dot pp v and pw = dot pp w in
        let pn = Float.sqrt ((pu *. pu) +. (pv *. pv) +. (pw *. pw)) in
        ra.(i) <- Float.log (pn /. kn);
        rb.(i) <- Float.atan2 pv pu;
        rc.(i) <- Float.atan2 pw (Float.sqrt ((pu *. pu) +. (pv *. pv)))) ts;
      ignore target;
      let tol = body_tol *. arcsec *. factor /. Float.sqrt 3.0 in
      (* sampling for selection and solve: at least 3 samples per period of the fastest candidate *)
      let rate k = let r = ref 0.0 in Array.iteri (fun j kj -> r := !r +. (float_of_int kj *. arg_polys.(j).(1) /. 36525.0)) k; Float.abs !r in
      let numax = Array.fold_left (fun m k -> Float.max m (rate k)) 0.0 cands in
      let dt_ok = Float.pi /. (1.5 *. numax) in
      let stride = max 1 (int_of_float (dt_ok /. cad)) in
      let comp cname r =
        let before = N.maxabs r in
        let fstride = stride in
        let max_terms = try int_of_string (Sys.getenv "EPH_MAX_TERMS") with Not_found -> 160 in
        let lpoly, terms, res = Dc.omp ~stride ~fstride ~pdeg:poly_deg ~args ~ts ~cands ~kmax ~tol ~max_terms r in
        Array.blit res 0 r 0 n;
        let c = F.legendre_to_power poly_deg 10.0 lpoly in
        if Sys.getenv_opt "EPH_DEBUG" <> None then begin
          let worst = Array.make 20 0.0 in
          Array.iteri (fun i t -> let c = int_of_float ((t /. 36525.0) +. 10.0) in
            if c >= 0 && c < 20 then worst.(c) <- Float.max worst.(c) (Float.abs r.(i))) ts;
          log "  %s %s residual by century (″): %s" out cname
            (String.concat " " (Array.to_list (Array.map (fun x -> Printf.sprintf "%.2f" (x /. arcsec)) worst)));
          let peaks, _ = N.spectrum_peaks ~dt:cad r ~count:6 in
          List.iter (fun (nu, a) -> log "    line ν = %.6e rad/day (period %.1f d) amplitude %.3f″" nu (2.0 *. Float.pi /. nu) (a /. arcsec)) peaks;
          Array.iteri (fun j c -> log "    arg %d rate %.6e rad/day" j (c.(1) /. 36525.0)) arg_polys
        end;
        if Sys.getenv_opt "EPH_DEBUG" <> None then begin
          let a = Array.map Float.abs r in
          let sorted = Array.copy a in Array.sort compare sorted;
          let pct q = sorted.(int_of_float (q *. float_of_int (n - 1))) /. arcsec in
          let im = ref 0 in Array.iteri (fun i x -> if x > a.(!im) then im := i) a;
          log "  %s %s percentiles 50%% %.4f 90%% %.4f 99%% %.4f 99.9%% %.4f max %.4f″ at year %.2f" out cname
            (pct 0.5) (pct 0.9) (pct 0.99) (pct 0.999) (pct 1.0) (2000.0 +. (ts.(!im) /. 365.25))
        end;
        log "ephemeris: %s %s: %d terms (of %d candidates), residual %.4f″ → %.4f″" out cname
          (List.length terms) (Array.length cands) (before /. arcsec) (N.maxabs r /. arcsec);
        (c, terms)
      in
      let t0 = Sys.time () in
      let ca = comp "a" ra and cb = comp "b" rb and cc = comp "c" rc in
      log "ephemeris: %s done in %.1f s (%d samples every %.0f d)" out (Sys.time () -. t0) n cad;
      (* one record per body (types in ocaml/lib/ephemeris_types.ml) *)
      let iarr a = "[| " ^ String.concat "; " (Array.to_list (Array.map string_of_int a)) ^ " |]" in
      let comp_rec (c, terms) =
        let order = List.map (fun (t : Dc.term) -> t.order) terms in
        let mult = Array.concat (List.map (fun (t : Dc.term) -> t.k) terms) in
        let coef = Array.concat (List.map (fun (t : Dc.term) -> Array.sub t.c 0 (2 * (t.order + 1))) terms) in
        Printf.sprintf "{ poly = %s; order = %s; mult = %s; coef = %s }" (arr c) (iarr (Array.of_list order)) (iarr mult) (arr coef)
      in
      pr "let %s_domain = (%s, %s)\n" out (lit (if small then -146100.0 else -365250.0)) (lit (if small then 182625.0 else 365250.0));
      pr "let %s : Ephemeris_types.body = {\n  mu = %s;\n  el = [| %s |];\n  args = [| %s |];\n  kmax = %d;\n  comps = [| %s; %s; %s |];\n}\n\n"
        out (lit mu)
        (String.concat "; " (Array.to_list (Array.map arr mean)))
        (String.concat "; " (Array.to_list (Array.map arr arg_polys)))
        kmax (comp_rec ca) (comp_rec cb) (comp_rec cc);
      Buffer.contents buf
  in
  let domains = List.map (fun b -> Domain.spawn (fun () -> derive b)) bodies in
  List.iter (fun d -> Buffer.add_string buf (Domain.join d)) domains;
  print_string (Buffer.contents buf)
