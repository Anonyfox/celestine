(* Rung 8 tests: Spec.Zodiac on binary64. Sign split exact at every boundary, the degree split
   at every arcsecond of every sign, a seeded sweep of any real longitude, main's test cases,
   and the dignity tables against the Spec's rules for all 120 planet/sign pairs. *)
open Celestine.Zodiac

let failures = ref 0

let check name ok =
  if not ok then begin
    incr failures;
    Printf.printf "FAIL %s\n" name
  end

let pos = ecliptic_to_zodiac

let dms_ok name (p : position) =
  check (name ^ " ranges")
    (p.sign >= 0 && p.sign <= 11 && p.degree >= 0 && p.degree <= 29 && p.minute >= 0
   && p.minute <= 59 && p.second >= 0 && p.second <= 59 && p.degreeInSign >= 0.0
   && p.degreeInSign < 30.0 && p.longitude >= 0.0 && p.longitude < 360.0);
  (* Spec.Zodiac.decompose, exactly in binary64 *)
  check (name ^ " decompose") ((30.0 *. float_of_int p.sign) +. p.degreeInSign = p.longitude);
  (* Spec.Zodiac.dms_error: within 1″ always (plus binary64 slack) *)
  let r =
    float_of_int p.degree +. (float_of_int p.minute /. 60.0) +. (float_of_int p.second /. 3600.0)
  in
  check (name ^ " recompose") (Float.abs (r -. p.degreeInSign) <= (1.0 /. 3600.0) +. 1e-12);
  (* Spec.Zodiac.dms_error_unclamped: within ½″ unless the seconds were clamped *)
  let sf = (((p.degreeInSign -. float_of_int p.degree) *. 60.0) -. float_of_int p.minute) *. 60.0 in
  if sf < 59.5 then
    check (name ^ " recompose half") (Float.abs (r -. p.degreeInSign) <= (1.0 /. 7200.0) +. 1e-12)

let () =
  (* fl(1/30) products: exact at every multiple, below the next at its predecessor. With the
     monotonicity of rounding this places every l in [0, 360) in its sign. *)
  for k = 0 to 11 do
    let l = 30.0 *. float_of_int k in
    check (Printf.sprintf "boundary %d" k) ((pos l).sign = k && (pos l).degreeInSign = 0.0);
    if k > 0 then begin
      let p = pos (Float.pred l) in
      check (Printf.sprintf "pred boundary %d" k) (p.sign = k - 1 && p.degreeInSign < 30.0);
      dms_ok (Printf.sprintf "pred boundary %d" k) p
    end
  done;
  check "pred 360" ((pos (Float.pred 360.0)).sign = 11);
  (* every arcsecond of every sign *)
  let clamped = ref 0 in
  for s = 0 to 11 do
    for a = 0 to (30 * 3600) - 1 do
      let l = (30.0 *. float_of_int s) +. (float_of_int a /. 3600.0) in
      let p = pos l in
      check (Printf.sprintf "arcsec %d/%d sign" s a) (p.sign = s);
      dms_ok (Printf.sprintf "arcsec %d/%d" s a) p;
      let d = a / 3600 and m = a / 60 mod 60 and sec = a mod 60 in
      let exact = p.degree = d && p.minute = m && p.second = sec in
      (* main's truncate-then-round can show d°(m−1)'59" for a value one ulp below d°m'00" *)
      if not exact then begin
        incr clamped;
        check
          (Printf.sprintf "arcsec %d/%d off by one second only" s a)
          (sec = 0 && p.second = 59
          && ((p.minute = m - 1 && p.degree = d) || (m = 0 && p.minute = 59 && p.degree = d - 1)))
      end
    done
  done;
  Printf.printf "arcsecond grid: %d of %d labels show the clamped 59\" (main does the same)\n"
    !clamped
    (12 * 30 * 3600);
  (* seeded sweep of any real longitude *)
  let st = Random.State.make [| 0x5eed |] in
  for i = 0 to 499_999 do
    let x =
      match i mod 4 with
      | 0 -> Random.State.float st 360.0
      | 1 -> Random.State.float st 2e4 -. 1e4
      | 2 ->
          (30.0 *. float_of_int (Random.State.int st 25))
          -. 360.0
          +. ((Random.State.float st 2.0 -. 1.0) *. 1e-9)
      | _ -> (Random.State.float st 2.0 -. 1.0) *. (10.0 ** float_of_int (Random.State.int st 16))
    in
    let p = pos x in
    dms_ok (Printf.sprintf "sweep %h" x) p;
    check (Printf.sprintf "sweep norm %h" x) (p.longitude = Celestine.Numerics.norm_deg x)
  done;
  (* main's cases (src/zodiac/zodiac.test.ts) *)
  List.iteri
    (fun k l -> check (Printf.sprintf "main sign %g" l) ((pos l).sign = k))
    [ 0.; 30.; 60.; 90.; 120.; 150.; 180.; 210.; 240.; 270.; 300.; 330. ];
  let is l s d m sec =
    let p = pos l in
    check (Printf.sprintf "main %g" l) (p.sign = s && p.degree = d && p.minute = m && p.second = sec)
  in
  is 360.0 0 0 0 0;
  is 361.0 0 1 0 0;
  is 720.0 0 0 0 0;
  is 390.0 1 0 0 0;
  is (-1.0) 11 29 0 0;
  is (-30.0) 11 0 0 0;
  is (-45.0) 10 15 0 0;
  is 1080.0 0 0 0 0;
  is (-720.0) 0 0 0 0;
  is 15.5 0 15 30 0;
  is 15.508333 0 15 30 30;
  is 15.254167 0 15 15 15;
  is 15.25 0 15 15 0;
  is 15.516389 0 15 30 59;
  is 217.411111 7 7 24 40;
  check "main sign 29.999999" ((pos 29.999999).sign = 0);
  check "main sign 359.999999" ((pos 359.999999).sign = 11);
  check "main sign 30.000001" ((pos 30.000001).sign = 1);
  check "main sign 0.000001" ((pos 0.000001).sign = 0);
  check "meeus degreeInSign" (Float.abs ((pos 217.411111).degreeInSign -. 7.411111) < 1e-4);
  check "formatted" ((pos 15.5).formatted = {js|15°30'00" Aries|js});
  check "formatted venus" ((pos 217.411111).formatted = {js|7°24'40" Scorpio|js});
  List.iter
    (fun (l, e) -> check (Printf.sprintf "longitude %g" l) ((pos l).longitude = e))
    [ (0.0, 0.0); (180.0, 180.0); (360.0, 0.0); (361.0, 1.0); (-1.0, 359.0) ];
  check "tiny negative wraps to 0" ((pos (-1e-20)).longitude = 0.0 && (pos (-1e-20)).sign = 0);
  (* formatting (main's formatZodiacPosition cases) *)
  let p = pos 15.5125 in
  let f o = format_position p o in
  let o ?s ?g ?y ?d () =
    Some { includeSeconds = s; includeSign = g; useSymbol = y; decimalDegrees = d }
  in
  check "fmt default" (f None = {js|15°30'45" Aries|js});
  check "fmt no seconds" (f (o ~s:false ()) = {js|15°30' Aries|js});
  check "fmt decimal" (f (o ~d:true ()) = {js|15.51° Aries|js});
  check "fmt symbol" (f (o ~y:true ()) = {js|15°30'45" ♈|js});
  check "fmt no sign" (f (o ~g:false ()) = {js|15°30'45"|js});
  let q = pos 15.5 in
  check "fmt decimal symbol" (format_position q (o ~d:true ~y:true ()) = {js|15.50° ♈|js});
  check "fmt decimal no sign" (format_position q (o ~d:true ~g:false ()) = {js|15.50°|js});
  (* sign properties: Spec.Zodiac.trine_element, square_modality, sextile_polarity *)
  for s = 0 to 11 do
    check "trine element" (element ((s + 4) mod 12) = element s);
    check "square modality" (modality ((s + 3) mod 12) = modality s);
    check "sextile polarity" (polarity ((s + 2) mod 12) = polarity s)
  done;
  check "aries fire cardinal positive"
    (element 0 = "Fire" && modality 0 = "Cardinal" && polarity 0 = "Positive");
  (* dignities: every pair against the Spec's rule set *)
  for p = 0 to 9 do
    for s = 0 to 11 do
      let ruled = Array.exists (fun r -> r = s) rulerships.(p) in
      let detr = Array.exists (fun r -> (r + 6) mod 12 = s) rulerships.(p) in
      let e = exaltation_sign.(p) in
      let st =
        if ruled then "Domicile"
        else if detr then "Detriment"
        else if e = s then "Exaltation"
        else if e >= 0 && (e + 6) mod 12 = s then "Fall"
        else "Peregrine"
      in
      let d = planetary_dignity planet_names.(p) p s None in
      check
        (Printf.sprintf "dignity %d %d" p s)
        (d.state = st && d.planet = planet_names.(p) && d.sign = s);
      check "is_ruler" (is_ruler p s = ruled);
      check "is_detriment" (is_detriment p s = detr);
      check "is_exalted" (is_exalted p s = (e = s));
      check "is_fall" (is_fall p s = (e >= 0 && (e + 6) mod 12 = s));
      (* Spec.Zodiac.precedence_overlap *)
      if (is_exalted p s || is_fall p s) && (ruled || detr) then
        check "overlap only Mercury" (p = 2 && (s = 5 || s = 11))
    done
  done;
  let d p s deg = planetary_dignity p (planet_index p) s deg in
  check "mars aries"
    ((d "Mars" 0 None).description = "Mars rules Aries" && (d "Mars" 0 None).strength = 5);
  check "mars libra" ((d "Mars" 6 None).description = "Mars in detriment (opposite Aries)");
  check "mars taurus" ((d "Mars" 1 None).description = "Mars in detriment (opposite Scorpio)");
  check "mars cap 28"
    ((d "Mars" 9 (Some 28.7)).description = {js|Mars exalted in Capricorn at exact degree (28°)|js});
  check "mars cap" ((d "Mars" 9 (Some 3.0)).description = "Mars exalted in Capricorn");
  check "sun libra"
    ((d "Sun" 6 None).description = "Sun in fall (opposite Aries)" && (d "Sun" 6 None).strength = -4);
  check "mars gemini"
    ((d "Mars" 2 None).description = "Mars peregrine in Gemini" && (d "Mars" 2 None).strength = 0);
  check "mercury virgo" ((d "Mercury" 5 None).state = "Domicile");
  check "mercury pisces" ((d "Mercury" 11 None).state = "Detriment");
  check "unknown planet" (planet_index "Chiron" = -1);
  if !failures > 0 then begin
    Printf.printf "%d failures\n" !failures;
    exit 1
  end
  else print_endline "zodiac: all checks passed"
