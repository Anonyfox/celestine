(* Rung 10 tests: Spec.Aspects on binary64. Separation against the signedDeg definition, its
   symmetry and triangle inequality on a seeded sweep; applying/separating against a small-step
   difference of the exact geometry; findAllAspects against pair-by-pair detection; exact
   pattern realisations; main's test cases. *)
open Celestine_test_support
open Celestine.Aspects



let is_none = Option.is_none
let get = Option.get
let body ?speed name longitude = { name; longitude; longitudeSpeed = speed }

let cfg ?types ?orbs ?oos ?penalty ?min ?applying () =
  Some
    {
      aspectTypes = types;
      orbs;
      includeOutOfSign = oos;
      outOfSignPenalty = penalty;
      minimumStrength = min;
      includeApplying = applying;
    }

let no_orbs : orbs =
  {
    conjunction = None;
    sextile = None;
    square = None;
    trine = None;
    opposition = None;
    semiSextile = None;
    semiSquare = None;
    quintile = None;
    sesquiquadrate = None;
    biquintile = None;
    quincunx = None;
    septile = None;
    novile = None;
    decile = None;
  }

let () =
  let st = Random.State.make [| 0x5eed |] in
  let rnd () =
    match Random.State.int st 4 with
    | 0 -> Random.State.float st 360.0
    | 1 -> Random.State.float st 4000.0 -. 2000.0
    | 2 -> float_of_int (Random.State.int st 24 * 15) +. ((Random.State.float st 2.0 -. 1.0) *. 1e-9)
    | _ -> Random.State.float st 1e7 -. 5e6
  in
  (* the written-out tables agree with their definitions *)
  for i = 0 to 13 do
    check "angle" (angles.(i) = multiples.(i) *. 360.0 /. harmonics.(i));
    check "type index" (type_index type_names.(i) = i)
  done;
  check "major table" (major_table = table_of major_types None);
  check "unknown type" (type_index "bogus" = -1);
  (* separation: definition, range, symmetry, runtime forms, triangle inequality *)
  for _ = 1 to 300_000 do
    let a = rnd () and b = rnd () and c = rnd () in
    let na = norm a and nb = norm b in
    let raw = fold_sep na nb in
    check "range" (raw >= 0.0 && raw <= 180.0);
    check "symmetric" (raw = fold_sep nb na);
    (* Spec.Aspects.signed_of_norm / separation_of_norm: |signed| is the fold, bit for bit *)
    let y = signed_norm na nb in
    check "signed range" (y >= -180.0 && y < 180.0);
    check "abs signed = fold" (Float.abs y = raw);
    (* the definition |signedDeg (b − a)| (exact for in-range inputs; else to rounding) *)
    let d = Float.abs (Celestine.Numerics.signed_deg (nb -. na)) in
    check "definition" (Float.abs (d -. raw) <= 1e-12);
    (* Spec.Aspects.separation_triangle *)
    let nc = norm c in
    check "triangle" (fold_sep na nc <= fold_sep na nb +. fold_sep nb nc +. 1e-12);
    check "angular_separation snap"
      (let s = angular_separation a b in
       if raw < 1e-4 then s = 0.0 else s = raw)
  done;
  (* main's separation cases (src/aspects/angular-separation.test.ts) *)
  List.iter
    (fun (a, b, e) -> check (Printf.sprintf "sep %g %g" a b) (angular_separation a b = e))
    [
      (0., 90., 90.);
      (0., 180., 180.);
      (45., 45., 0.);
      (350., 10., 20.);
      (359., 1., 2.);
      (0., 270., 90.);
      (10., 200., 170.);
    ];
  List.iter
    (fun (a, b, e) -> check (Printf.sprintf "signed %g %g" a b) (signed_angle a b = e))
    [
      (0., 10., 10.);
      (10., 0., -10.);
      (0., 90., 90.);
      (90., 0., -90.);
      (45., 45., 0.);
      (0., 190., -170.);
      (190., 0., 170.);
      (350., 10., 20.);
      (10., 350., -20.);
      (359., 1., 2.);
      (1., 359., -2.);
      (0., 180., 180.);
    ];
  List.iter
    (fun (a, e) -> check (Printf.sprintf "norm %g" a) (norm a = e))
    [
      (0., 0.);
      (180., 180.);
      (359., 359.);
      (360., 0.);
      (370., 10.);
      (720., 0.);
      (3600., 0.);
      (3610., 10.);
      (-10., 350.);
      (-360., 0.);
      (-90., 270.);
      (-3600., 0.);
      (-3610., 350.);
    ];
  check "midpoint" (midpoint 0. 90. = 45. && midpoint 0. 180. = 90. && midpoint 350. 10. = 0.);
  check "midpoint 350 0" (midpoint 350. 0. = 355.);
  List.iter
    (fun (a, e) -> check (Printf.sprintf "sign %g" a) (sign_index a = e))
    [
      (0., 0);
      (15., 0);
      (29.9, 0);
      (30., 1);
      (45., 1);
      (59.9, 1);
      (180., 6);
      (195., 6);
      (330., 11);
      (359.9, 11);
      (360., 0);
      (370., 0);
      (390., 1);
      (-10., 11);
      (-30., 11);
    ];
  for k = 0 to 11 do
    check "sign boundary" (sign_index (30.0 *. float_of_int k) = k);
    if k > 0 then
      check "sign pred boundary" (sign_index (Float.pred (30.0 *. float_of_int k)) = k - 1)
  done;
  check "sign pred 360" (sign_index (Float.pred 360.0) = 11);
  List.iter
    (fun (a, b, e) -> check (Printf.sprintf "signsep %g %g" a b) (sign_separation a b = e))
    [
      (5., 25., 0);
      (45., 55., 0);
      (15., 45., 1);
      (45., 15., 11);
      (0., 90., 3);
      (0., 270., 9);
      (0., 120., 4);
      (0., 240., 8);
      (0., 180., 6);
      (90., 270., 6);
      (350., 10., 1);
      (10., 350., 11);
    ];
  check "angles equal"
    (angles_are_equal 0. 360. 1e-4
    && angles_are_equal 359.99999 0.00001 0.001
    && not (angles_are_equal 45. 46. 1e-4));
  (* out of sign (main's aspect-detection tests) *)
  check "oos conj same sign" (not (is_out_of_sign 275. 280. "conjunction"));
  check "oos trine fire" (not (is_out_of_sign 15. 135. "trine"));
  check "oos square" (not (is_out_of_sign 15. 105. "square"));
  check "oos opposition" (not (is_out_of_sign 15. 195. "opposition"));
  check "oos conj across" (is_out_of_sign 359. 1. "conjunction");
  check "oos trine" (is_out_of_sign 28. 152. "trine");
  check "oos square across" (is_out_of_sign 28. 121. "square");
  (* Spec.Aspects.exact_in_sign: whole-sign aspects at the same degree are in sign *)
  List.iter
    (fun (t, k) ->
      for s = 0 to 11 do
        let a = (30.0 *. float_of_int s) +. 12.5 in
        let b = a +. (30.0 *. float_of_int k) in
        check
          (Printf.sprintf "exact in sign %d %d" t s)
          (not (out_of_sign_signs t (sign_index a) (sign_index b)))
      done)
    [ (0, 0); (1, 2); (2, 3); (3, 4); (4, 6); (5, 1); (10, 5) ];
  (* strength (main's orbs tests) and Spec.Aspects.strength_range *)
  check "strength"
    (calculate_strength 0. 8. = 100.
    && calculate_strength 4. 8. = 50.
    && calculate_strength 8. 8. = 0.
    && calculate_strength 2. 8. = 75.
    && calculate_strength 0. 0. = 100.
    && calculate_strength 1. 0. = 0.);
  for _ = 1 to 100_000 do
    let orb = Random.State.float st 12.0 +. 1e-9 in
    let dev = Random.State.float st 14.0 in
    let s = calculate_strength dev orb in
    check "strength range" (s >= 0.0 && s <= 100.0 && Float.round s = s)
  done;
  check "penalty"
    (apply_out_of_sign_penalty 80. false 0.2 = 80.
    && apply_out_of_sign_penalty 80. true 0.2 = 64.
    && apply_out_of_sign_penalty 80. true 0. = 80.
    && apply_out_of_sign_penalty 80. true 2. = 0.);
  check "round half up"
    (round_half_up 2.5 = 3. && round_half_up (-2.5) = -2. && round_half_up 0.49999999999999994 = 0.);
  (* applying: Spec.Aspects.applying_iff against a small-step difference of the geometry *)
  let checked = ref 0 in
  for _ = 1 to 300_000 do
    let a = Random.State.float st 360.0 and b = Random.State.float st 360.0 in
    let v1 = Random.State.float st 30.0 -. 15.0 and v2 = Random.State.float st 4.0 -. 2.0 in
    let ang = angles.(Random.State.int st 14) in
    let y = signed_norm a b and w = v2 -. v1 in
    let sep = Float.abs y in
    let h = 1e-7 in
    let dev t = Float.abs (fold_sep (norm (a +. (v1 *. t))) (norm (b +. (v2 *. t))) -. ang) in
    (* skip kinks closer than the step (the right derivative is the limit, not the chord there) *)
    let margin = (Float.abs w *. h *. 4.0) +. 1e-9 in
    if
      Float.abs (sep -. ang) > margin
      && Float.abs y > margin
      && 180.0 -. sep > margin
      && Float.abs w > 1e-6
    then begin
      incr checked;
      check
        (Printf.sprintf "applying %g %g %g %g %g" a b v1 v2 ang)
        (applying y w ang = (dev h < dev 0.0))
    end
  done;
  check "applying sample" (!checked > 250_000);
  (* main's applying cases *)
  let d b1 b2 c = detect_aspect b1 b2 c in
  let x = d (body ~speed:1.0 "Sun" 0.0) (body ~speed:0.5 "Mars" 93.0) None in
  check "applying main" ((not (is_none x)) && (get x).type_ = "square" && get (get x).isApplying);
  let x = d (body ~speed:1.0 "Sun" 0.0) (body ~speed:0.5 "Mars" 87.0) None in
  check "separating main" (not (get (get x).isApplying));
  let x = d (body "Sun" 0.0) (body "Mars" 90.0) None in
  check "no speed null" (is_none (get x).isApplying);
  (* the Moon 2° before an exact square, 13°/day: applying (main's one-day step says separating) *)
  let x = d (body ~speed:13.0 "Moon" 2.0) (body ~speed:0.03 "Saturn" 94.0) None in
  check "moon applying" (get (get x).isApplying);
  check "definitions"
    (Array.length definitions = 14
    && definitions.(0).harmonic = Float.infinity
    && definitions.(4).classification = "major"
    && definitions.(5).classification = "minor"
    && Array.for_all2 (fun (d : definition) t -> d.type_ = t) definitions type_names);
  let sq = get (d (body ~speed:1.0 "Sun" 0.0) (body ~speed:0.5 "Mars" 93.0) None) in
  check "strongest" (strongest [| sq |] "Mars" = Some sq && strongest [| sq |] "Moon" = None);
  let plain = format_aspect { sq with isApplying = None } in
  check "format without applying"
    (format_aspect sq <> plain && String.ends_with ~suffix:"%)" plain);
  check "equal speeds never apply" (not (applying (signed_norm 10. 101.) 0.0 90.0));
  (* detection cases *)
  let x = d (body "Sun" 100.) (body "Moon" 100.) None in
  check "exact conjunction"
    ((get x).type_ = "conjunction" && (get x).deviation = 0. && (get x).strength = 100.);
  let x = d (body "Sun" 0.) (body "Mars" 87.) None in
  check "square 3" ((get x).type_ = "square" && (get x).deviation = 3. && (get x).strength = 57.);
  check "no aspect" (is_none (d (body "Sun" 0.) (body "Mars" 45.) None));
  let x = d (body "Mars" 29.) (body "Jupiter" 151.) None in
  check "oos trine" ((get x).type_ = "trine" && (get x).isOutOfSign);
  check "oos filtered" (is_none (d (body "Mars" 29.) (body "Jupiter" 151.) (cfg ~oos:false ())));
  check "custom orb"
    (is_none
       (d (body "Sun" 0.) (body "Mars" 85.) (cfg ~orbs:{ no_orbs with square = Some 3.0 } ())));
  check "min strength" (is_none (d (body "Sun" 0.) (body "Mars" 84.) (cfg ~min:20.0 ())));
  let x = d (body "Sun" 0.) (body "Mars" 84.) (cfg ~types:[| "semi-square"; "square" |] ()) in
  check "types" ((get x).type_ = "square");
  (* findAllAspects = pairwise detection, sorted stably by strength *)
  for trial = 1 to 2_000 do
    let n = 2 + Random.State.int st 14 in
    let bodies =
      Array.init n (fun i ->
          let l = rnd () in
          if Random.State.bool st then
            body ~speed:(Random.State.float st 4.0 -. 2.0) (string_of_int i) l
          else body (string_of_int i) l)
    in
    let c =
      match trial mod 3 with
      | 0 -> None
      | 1 -> cfg ~types:type_names ~penalty:0.25 ()
      | _ ->
          cfg
            ~types:[| "trine"; "decile"; "bogus"; "conjunction" |]
            ~orbs:{ no_orbs with trine = Some 10.0 }
            ~min:30.0 ()
    in
    let all = find_all_aspects bodies c in
    let pairs = ref [] in
    for i = 0 to n - 2 do
      for j = i + 1 to n - 1 do
        let x = detect_aspect bodies.(i) bodies.(j) c in
        if not (is_none x) then pairs := get x :: !pairs
      done
    done;
    let pairs =
      List.stable_sort (fun (a : aspect) b -> compare b.strength a.strength) (List.rev !pairs)
    in
    check "find_all = pairwise" (Array.to_list all = pairs)
  done;
  check "empty"
    (find_all_aspects [||] None = [||] && find_all_aspects [| body "a" 1. |] None = [||]);
  (* exact pattern realisations (Spec.Aspects.exact_grandTrine, exact_tSquare, exact_yod, …) *)
  let pats ls =
    let bodies = Array.of_list (List.mapi (fun i l -> body (Printf.sprintf "B%d" i) l) ls) in
    find_patterns (find_all_aspects bodies (cfg ~types:type_names ()))
  in
  let has t ps = Array.exists (fun (p : pattern) -> p.type_ = t) ps in
  for k = 0 to 35 do
    let x = (10.0 *. float_of_int k) +. 3.3 in
    check "grand trine" (has "Grand Trine" (pats [ x; x +. 120.; x +. 240. ]));
    check "t-square" (has "T-Square" (pats [ x; x +. 180.; x +. 90. ]));
    check "grand cross" (has "Grand Cross" (pats [ x; x +. 180.; x +. 90.; x +. 270. ]));
    check "yod" (has "Yod" (pats [ x; x +. 60.; x +. 210. ]));
    check "kite" (has "Kite" (pats [ x; x +. 120.; x +. 240.; x +. 180. ]));
    check "mystic rectangle" (has "Mystic Rectangle" (pats [ x; x +. 60.; x +. 180.; x +. 240. ]));
    check "stellium" (has "Stellium" (pats [ x; x +. 3.; x +. 6. ]))
  done;
  let gc = pats [ 3.3; 183.3; 93.3; 273.3 ] in
  check "grand cross holds four t-squares (Spec.Aspects.grandCross_tSquares)"
    (Array.length
       (Array.of_list (List.filter (fun (p : pattern) -> p.type_ = "T-Square") (Array.to_list gc)))
    = 4);
  if !failures > 0 then begin
    Printf.printf "%d failures\n" !failures;
    exit 1
  end
  else print_endline "aspects: all checks passed"
