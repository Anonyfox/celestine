(* Module 9 exam. ERFA angles (ocaml/test/fixtures/houses/erfa-angles.json, IAU 1982 GMST and 1980
   obliquity rebuilt here bit for bit); independent slow oracles for every system (explicit 3-D
   great-circle construction, Placidus and Koch by bisection on the semi-arc definitions with
   arccos); sweeps over RAMC × latitude × obliquity up to one ulp-scale step inside the polar
   circles; the polar conventions; main's structural cases. *)
open Celestine_test_support
open Celestine.Houses


let check name ok =
  if not ok then begin
    incr failures;
    if !failures < 30 then Printf.printf "FAIL %s\n%!" name
  end

let pi = 3.141592653589793
let d2r = pi /. 180.0
let r2d = 180.0 /. pi

(* angular difference in degrees, in [0, 180] *)
let diff a b =
  let d = Float.abs (Float.rem (a -. b) 360.0) in
  if d > 180.0 then 360.0 -. d else d

(* ---------------- vector oracle (no formula from the engine) ---------------- *)

type v = { x : float; y : float; z : float }

let dot a b = (a.x *. b.x) +. (a.y *. b.y) +. (a.z *. b.z)

let cross a b =
  { x = (a.y *. b.z) -. (a.z *. b.y); y = (a.z *. b.x) -. (a.x *. b.z); z = (a.x *. b.y) -. (a.y *. b.x) }

let scale k a = { x = k *. a.x; y = k *. a.y; z = k *. a.z }
let add a b = { x = a.x +. b.x; y = a.y +. b.y; z = a.z +. b.z }
let neg a = scale (-1.0) a

type frame = { e : v; z : v; n : v; up : v; pole : v; ey : v }

(* θ, φ, ε in degrees *)
let frame theta phi eps =
  let t = theta *. d2r and f = phi *. d2r and e = eps *. d2r in
  {
    e = { x = -.sin t; y = cos t; z = 0.0 };
    z = { x = cos f *. cos t; y = cos f *. sin t; z = sin f };
    n = { x = -.(sin f *. cos t); y = -.(sin f *. sin t); z = cos f };
    up = { x = cos t; y = sin t; z = 0.0 };
    pole = { x = 0.0; y = -.sin e; z = cos e };
    ey = { x = 0.0; y = cos e; z = sin e };
  }

(* ecliptic longitude (degrees, [0,360)) of a direction *)
let ecl_lon fr d =
  let l = Float.atan2 (dot d fr.ey) d.x *. r2d in
  if l < 0.0 then l +. 360.0 else l

(* the intersection of the ecliptic with the plane of normal p on the side where w · d > 0 *)
let cut fr p w =
  let d = cross fr.pole p in
  ecl_lon fr (if dot d w > 0.0 then d else neg d)

let o_mc fr = cut fr fr.e fr.up
let o_asc fr = cut fr fr.z fr.e

(* house circle through the north point and an anchor, intersection on the anchor's side of the
   horizon *)
let o_house fr anchor = cut fr (cross fr.n anchor) (scale (dot fr.z anchor) fr.z)
let rot a b ang = add (scale (cos (ang *. d2r)) a) (scale (sin (ang *. d2r)) b)
let o_regio fr a = o_house fr (rot fr.e fr.up a)
let o_campanus fr a = o_house fr (rot fr.e fr.z a)

(* the ecliptic point with right ascension α (degrees): hour circle ∩ ecliptic, on α's side *)
let ecl_at_ra fr alpha =
  let a = alpha *. d2r in
  let d = cross fr.pole { x = -.sin a; y = cos a; z = 0.0 } in
  if dot d { x = cos a; y = sin a; z = 0.0 } > 0.0 then d else neg d

let decl (d : v) = Float.asin (d.z /. Float.sqrt (dot d d))

(* diurnal semi-arc (radians) of declination δ at latitude φ (degrees) *)
let semi_arc phi delta =
  let c = -.(Float.tan (phi *. d2r) *. Float.tan delta) in
  Float.acos (Float.max (-1.0) (Float.min 1.0 c))

(* Placidus by bisection in α on the definition: hour angle of the cusp is the stated fraction
   of its own semi-arc; target(SA) is α − θ in radians. *)
let o_placidus theta phi eps cusp =
  let fr = frame theta phi eps in
  let target sa =
    match cusp with
    | 11 -> sa /. 3.0
    | 12 -> 2.0 *. sa /. 3.0
    | 2 -> pi -. (2.0 *. (pi -. sa) /. 3.0)
    | _ -> pi -. ((pi -. sa) /. 3.0)
  in
  let f x =
    let d = ecl_at_ra fr (theta +. (x *. r2d)) in
    x -. target (semi_arc phi (decl d))
  in
  let lo = ref 0.0 and hi = ref pi in
  for _ = 1 to 200 do
    let mid = 0.5 *. (!lo +. !hi) in
    if f mid < 0.0 then lo := mid else hi := mid
  done;
  ecl_lon fr (ecl_at_ra fr (theta +. (0.5 *. (!lo +. !hi) *. r2d)))

(* Koch on the definition: ASC at θ + j·SA_MC/3 *)
let o_koch theta phi eps j =
  let fr = frame theta phi eps in
  let mcd = ecl_at_ra fr theta in
  let sa = semi_arc phi (decl mcd) in
  o_asc (frame (theta +. (j *. sa /. 3.0 *. r2d)) phi eps)

(* ---------------- ERFA exam ---------------- *)

(* the numbers following each "key": in the fixture, in order *)
let floats_of text key =
  let pat = "\"" ^ key ^ "\":" in
  let n = String.length text and m = String.length pat in
  let out = ref [] in
  let i = ref 0 in
  while !i <= n - m do
    if String.sub text !i m = pat then begin
      let j = ref (!i + m) in
      while text.[!j] = ' ' do incr j done;
      let k = ref !j in
      while !k < n && (match text.[!k] with '0' .. '9' | '-' | '.' | 'e' | 'E' | '+' -> true | _ -> false) do
        incr k
      done;
      out := float_of_string (String.sub text !j (!k - !j)) :: !out;
      i := !k
    end
    else incr i
  done;
  Array.of_list (List.rev !out)

(* ERFA eraGmst82(2400000.5, jd − 2400000.5) and eraObl80, as the generator called them *)
let gmst82 jd =
  let d1 = 2400000.5 and d2 = jd -. 2400000.5 in
  let t = (d1 +. (d2 -. 2451545.0)) /. 36525.0 in
  let f = 86400.0 *. (Float.rem d1 1.0 +. Float.rem d2 1.0) in
  let a = 24110.54841 -. 43200.0 and b = 8640184.812866 and c = 0.093104 and d = -6.2e-6 in
  let ds2r = 7.272205216643039903848712e-5 in
  let g = Float.rem (ds2r *. (a +. ((b +. ((c +. (d *. t)) *. t)) *. t) +. f)) (2.0 *. pi) in
  if g < 0.0 then g +. (2.0 *. pi) else g

let obl80 jd =
  let t = (2400000.5 -. 2451545.0 +. (jd -. 2400000.5)) /. 36525.0 in
  4.848136811095359935899141e-6
  *. (84381.448 +. ((-46.8150 +. ((-0.00059 +. (0.001813 *. t)) *. t)) *. t))

let erfa () =
  let ic = open_in_bin "../fixtures/houses/erfa-angles.json" in
  let text = really_input_string ic (in_channel_length ic) in
  close_in ic;
  let jd = floats_of text "jd" and lat = floats_of text "latitude" in
  let lng = floats_of text "longitude" and asc = floats_of text "ascendant" in
  let mc = floats_of text "midheaven" in
  let worst_a = ref 0.0 and worst_m = ref 0.0 in
  Array.iteri
    (fun i j ->
      let lst = (gmst82 j +. (lng.(i) *. (pi /. 180.0))) *. r2d in
      let eps = obl80 j *. r2d in
      let a = ascendant lst eps lat.(i) and m = midheaven lst eps in
      let g = angles lst eps lat.(i) in
      (* the same formulas; where the compiler fuses multiply-adds (ppc64, riscv64, s390x) the
         two code paths may round differently in the last bit *)
      check "angles = ascendant/midheaven" (diff g.ascendant a < 1e-12 && diff g.midheaven m < 1e-12);
      check "descendant/ic" (diff g.descendant (a +. 180.0) < 1e-12 && diff g.imumCoeli (m +. 180.0) < 1e-12);
      worst_a := Float.max !worst_a (diff a asc.(i));
      worst_m := Float.max !worst_m (diff m mc.(i)))
    jd;
  check "erfa rows" (Array.length jd = 208);
  check "erfa asc" (!worst_a < 1e-9);
  check "erfa mc" (!worst_m < 1e-9);
  Printf.printf "ERFA: %d rows, max |ASC| %.2e°, max |MC| %.2e°\n" (Array.length jd) !worst_a !worst_m

(* ---------------- sweeps against the oracles ---------------- *)

let worst = Hashtbl.create 16

let note name e =
  let w = try Hashtbl.find worst name with Not_found -> 0.0 in
  if e > w then Hashtbl.replace worst name e

(* the engine's API takes ASC and MC; compute them from θ *)
let run sys theta phi eps =
  let a = ascendant theta eps phi and m = midheaven theta eps in
  let c =
    match sys with
    | `Placidus -> placidus a m phi eps
    | `Koch -> koch a m phi eps
    | `Regio -> regiomontanus a m phi eps
    | `Campanus -> campanus a m phi eps
  in
  c.cusps

let ordered c =
  let ok = ref true in
  for i = 0 to 11 do
    let d = Float.rem (c.((i + 1) mod 12) -. c.(i) +. 720.0) 360.0 in
    if not (d > 0.0 && d < 180.0) then ok := false
  done;
  !ok

let sweeps () =
  let n = ref 0 in
  List.iter
    (fun eps ->
      let pc = 90.0 -. eps in
      let lats =
        List.filter (fun l -> l < pc -. 1.0)
          [ 0.0; 5.0; 23.0; 40.0; 51.5; 60.0; 65.0; 80.0 ]
        @ [ pc -. 1.0; pc -. 0.1; pc -. 1e-3; pc -. 1e-6; pc -. 1e-9 ]
      in
      List.iter
        (fun l0 ->
          List.iter
            (fun phi ->
              for it = 0 to 359 do
                let theta = float it +. 0.37 in
                incr n;
                let fr = frame theta phi eps in
                let a = ascendant theta eps phi and m = midheaven theta eps in
                note "ASC" (diff a (o_asc fr));
                note "MC" (diff m (o_mc fr));
                let tag = if phi = l0 && l0 >= pc -. 1e-3 then " (≤1e-3° from circle)" else "" in
                let pl = run `Placidus theta phi eps and ko = run `Koch theta phi eps in
                let re = run `Regio theta phi eps and ca = run `Campanus theta phi eps in
                List.iteri
                  (fun k (idx, a_ang, j, cusp) ->
                    ignore k;
                    note ("Regiomontanus" ^ tag) (diff re.(idx) (o_regio fr a_ang));
                    note ("Campanus" ^ tag) (diff ca.(idx) (o_campanus fr a_ang));
                    note ("Koch" ^ tag) (diff ko.(idx) (o_koch theta phi eps j));
                    note ("Placidus" ^ tag) (diff pl.(idx) (o_placidus theta phi eps cusp)))
                  [ (10, 60.0, -2.0, 11); (11, 30.0, -1.0, 12); (1, -30.0, 1.0, 2); (2, -60.0, 2.0, 3) ];
                (* opposite cusps and angles *)
                List.iter
                  (fun c ->
                    check "cusp 1 = ASC" (c.(0) = a);
                    check "cusp 10 = MC" (c.(9) = m);
                    for i = 0 to 5 do
                      check "opposite" (diff c.(i + 6) (c.(i) +. 180.0) < 1e-12)
                    done)
                  [ pl; ko; re; ca ];
                check
                  (Printf.sprintf "monotone ring ε=%g φ=%g θ=%g" eps phi theta)
                  (ordered pl && ordered ko && ordered re && ordered ca
                  && ordered (porphyry a m).cusps && ordered (equal a).cusps)
              done)
            [ l0; -.l0 ])
        lats)
    [ 5.0; 23.4392911; 30.0 ];
  Printf.printf "sweep: %d frames (θ 1° steps × 24 latitudes × 3 obliquities), max error vs oracle:\n" !n;
  let rows = Hashtbl.fold (fun k v acc -> (k, v) :: acc) worst [] |> List.sort compare in
  List.iter (fun (k, v) -> Printf.printf "  %-36s %.2e°\n" k v) rows;
  List.iter
    (fun (k, v) ->
      check (Printf.sprintf "%s %.2e" k v) (v < 1e-10))
    rows

(* ---------------- polar conventions ---------------- *)

let polar () =
  let east_count = ref 0 and west_count = ref 0 in
  List.iter
    (fun eps ->
      List.iter
        (fun phi ->
          for it = 0 to 359 do
            let theta = float it +. 0.5 in
            let fr = frame theta phi eps in
            let a = ascendant theta eps phi in
            let k = cos (eps *. d2r) +. (tan (phi *. d2r) *. sin (eps *. d2r) *. sin (theta *. d2r)) in
            (* Spec.Houses.asc_east: east iff k > 0, the antipode of the rising point otherwise *)
            if k > 1e-9 then (incr east_count; check "polar asc east" (diff a (o_asc fr) < 1e-9))
            else if k < -1e-9 then (incr west_count; check "polar asc west" (diff a (o_asc fr +. 180.0) < 1e-9));
            (* house_alt / house_az: Regiomontanus and Campanus cusps follow the same sign *)
            let m = midheaven theta eps in
            let re = (regiomontanus a m phi eps).cusps and ca = (campanus a m phi eps).cusps in
            let flip = if k < 0.0 then 180.0 else 0.0 in
            if Float.abs k > 1e-9 then
              List.iter
                (fun (idx, ang) ->
                  check "polar regio" (diff re.(idx) (o_regio fr ang +. flip) < 1e-9);
                  check "polar campanus" (diff ca.(idx) (o_campanus fr ang +. flip) < 1e-9))
                [ (10, 60.0); (11, 30.0); (1, -30.0); (2, -60.0) ];
            (* Placidus and Koch: Porphyry from |φ| ≥ 90° − ε, as main *)
            let p = (porphyry a m).cusps in
            if Float.abs phi >= 90.0 -. eps then begin
              check "polar placidus = porphyry" ((placidus a m phi eps).cusps = p);
              check "polar koch = porphyry" ((koch a m phi eps).cusps = p)
            end
          done)
        [ 66.5662; 70.0; 80.0; 89.0; 89.99; -70.0; -85.0 ])
    [ 23.4392911 ];
  Printf.printf "polar: ASC east (k > 0) at %d frames, west (k < 0) at %d; conventions hold\n"
    !east_count !west_count

(* ---------------- main's cases (src/houses/**/*.test.ts) ---------------- *)

let main_cases () =
  let e = 23.44 in
  let c = (placidus 15.0 285.0 40.0 e).cusps in
  check "main: placidus 1 = asc" (c.(0) = 15.0 && c.(9) = 285.0 && c.(3) = 105.0 && c.(6) = 195.0);
  check "main: 12 cusps" (Array.length c = 12);
  let c = (placidus 0.0 270.0 40.0 e).cusps in
  check "main: house 2 between ASC and IC" (c.(1) > 0.0 && c.(1) < 90.0 && c.(2) > c.(1) && c.(2) < 90.0);
  List.iter
    (fun (a, m, lat) ->
      List.iter
        (fun c -> check "main: range" (Array.for_all (fun x -> x >= 0.0 && x < 360.0) c))
        [
          (placidus a m lat e).cusps; (koch a m lat e).cusps; (regiomontanus a m lat e).cusps;
          (campanus a m lat e).cusps; (porphyry a m).cusps; (equal a).cusps; (whole_sign a).cusps;
        ])
    [ (0.0, 270.0, 0.0); (45.0, 315.0, 30.0); (15.0, 285.0, 51.5); (195.0, 105.0, -33.87);
      (45.0, 315.0, 60.0); (15.0, 285.0, 65.0); (15.0, 285.0, 70.0); (0.0, 270.0, 90.0);
      (0.0, 270.0, -70.0); (350.0, 280.0, 40.0) ];
  let w = (whole_sign 45.0).cusps in
  check "main: whole sign" (w.(0) = 30.0 && w.(1) = 60.0 && w.(11) = 0.0);
  let w = (whole_sign 359.9).cusps in
  check "main: whole sign wrap" (w.(0) = 330.0 && w.(1) = 0.0);
  let q = (equal 350.0).cusps in
  check "main: equal wrap" (q.(0) = 350.0 && q.(1) = 20.0 && q.(6) = 170.0);
  let p = (porphyry 0.0 270.0).cusps in
  check "main: porphyry" (p.(1) = 30.0 && p.(2) = 60.0 && p.(10) = 300.0 && p.(11) = 330.0);
  check "main: MC at LST 0" (midheaven 0.0 e = 0.0);
  check "main: MC at LST 90" (diff (midheaven 90.0 e) 90.0 < 1e-12);
  check "main: MC at LST 180" (diff (midheaven 180.0 e) 180.0 < 1e-12);
  (* the equator at LST 0: ASC = 90° *)
  check "main: ASC equator" (diff (ascendant 0.0 e 0.0) 90.0 < 1e-12)

(* ---------------- Placidus iteration count ---------------- *)

let iterations () =
  (* residual evaluations of the safeguarded Newton solver over a dense nonpolar grid *)
  let hist = Array.make 64 0 and total = ref 0 and n = ref 0 and slow = ref 0 in
  List.iter
    (fun eps ->
      let e = eps *. d2r in
      let pc = 90.0 -. eps in
      for il = 0 to 400 do
        let phi = (-.pc) +. (2.0 *. pc *. float il /. 400.0) in
        let phi = if Float.abs phi >= pc then Float.copy_sign (pc -. 1e-9) phi else phi in
        let q = tan (phi *. d2r) *. tan e in
        for it = 0 to 359 do
          let b = (float it +. 0.25) *. d2r in
          List.iter
            (fun two ->
              let k = int_of_float (placidus_solve (sin b) (cos b) two q true) in
              if k > 9 && !slow = 0 then
                Printf.printf "  first bisection fallback: φ = %.12g°, b = %g°, m = %d, q = %.17g\n" phi
                  (b /. d2r) (if two then 2 else 1) q;
              if k > 9 then incr slow;
              hist.(k) <- hist.(k) + 1;
              total := !total + k;
              incr n)
            [ false; true ]
        done
      done)
    [ 23.4392911; 30.0 ];
  let mx = ref 0 in
  Array.iteri (fun k c -> if c > 0 then mx := k) hist;
  Printf.printf
    "Placidus solver: %d solves (401 latitudes to 1e-9° inside the circle × 360 × m = 1, 2 × ε = 23.44°, 30°), mean %.2f residual evaluations, max %d, %d bisection fallbacks; histogram:"
    !n (float !total /. float !n) !mx !slow;
  Array.iteri (fun k c -> if c > 0 then Printf.printf " %d:%d" k c) hist;
  print_newline ();
  check "solver worst case" (!mx <= 63)

let () =
  erfa ();
  sweeps ();
  polar ();
  main_cases ();
  iterations ();
  if !failures > 0 then (Printf.printf "%d failures\n" !failures; exit 1)
