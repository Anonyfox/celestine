open Celestine

let () =
  let west = Float.next_after 0. neg_infinity in
  let ring = Houses.divide (Houses.frame ~armc:270. ~latitude:0. ~obliquity:23.5) `whole_sign in
  assert (ring.cusps.(0) = 0.);
  List.iter
    (fun (longitude, sign, house) ->
      assert (Zodiac.sign longitude = sign && Houses.house_of ring longitude = house);
      let at name longitude = Aspects.{ name; longitude; speed = None } in
      let aspect =
        Option.get (Aspects.detect Aspects.default (at "target" longitude) (at "Aries" 0.))
      in
      assert (aspect.out_of_sign = (sign <> 0));
      let degree = Zodiac.degree_in_sign longitude in
      assert (degree >= 0. && degree < 30.))
    [ (west, 11, 12); (Float.pred 360., 11, 12); (0., 0, 1); (-360., 0, 1); (360., 0, 1) ];
  for i = 0 to 11 do
    let edge = float (i * 30) in
    assert (Zodiac.sign (Float.pred edge) = (i + 11) mod 12);
    assert (Zodiac.sign edge = i && Zodiac.sign (Float.succ edge) = i)
  done

let () =
  for i = -48 to 48 do
    let x = float (30 * i) in
    List.iter
      (fun (v, offset) ->
        let p = Zodiac.position v in
        assert (p.sign = (((i + offset) mod 12) + 12) mod 12 && Zodiac.sign p.longitude = p.sign);
        assert (p.degree_in_sign = Zodiac.degree_in_sign v))
      [ (Float.pred x, -1); (x, 0); (Float.succ x, 0) ]
  done;
  let p = Zodiac.position 217.411111 in
  assert (p.formatted = "7°24'40\" Scorpio");
  assert (Zodiac.format ~symbol:true p = "7°24'40\" ♏");
  assert ((Zodiac.dignity ~degree:28. `Mars 9).state = `Exaltation);
  let ut = Time.ut_of_jd 2451545. in
  let i = Time.instant ~delta_t_seconds:0. ut in
  assert (Time.jd_of_tt i.tt = Time.jd_of_ut i.ut);
  let d = Houses.divide (Houses.at_scales ~latitude:69. ~longitude:10. i.ut i.tt) `campanus in
  assert (
    abs_float
      (Array.fold_left ( +. ) 0. (Array.init 12 (fun k -> Houses.cusp_width d (k + 1))) -. 360.)
    < 1e-10);
  let at = Ephemeris.observer_at i { latitude = 69.; longitude = 10.; elevation = 0. } in
  assert (Float.is_finite (at `Sun).altitude);
  let cfg = Aspects.config ~types:[| Square; Trine |] ~orb:(fun _ -> 15.) () in
  assert (Array.length (Aspects.matching cfg 105.) = 2);
  let edges =
    Aspects.within cfg
      [|
        { name = "L"; longitude = 0.; speed = None };
        { name = "R"; longitude = 105.; speed = None };
      |]
  in
  let grouped = Aspects.index edges in
  assert (fst grouped.by_body.(0) = "L" && (snd grouped.by_type.(0)).(0) == edges.(0))

(* Integer oracle for half-up decimal display. The mantissa times 25 fits
   in 58 bits. All inputs in this grid have a positive binary divisor. *)
let hundredths x =
  let m, e = Float.frexp x in
  let numerator = Int64.mul (Int64.of_float (Float.ldexp m 53)) 25L in
  let shift = 51 - e in
  Int64.(to_int (shift_right (add numerator (shift_left 1L (shift - 1))) shift))

let () =
  for i = 0 to 2999 do
    let tie = (float i +. 0.5) /. 100. in
    List.iter
      (fun x ->
        let n = hundredths x in
        let expected = Printf.sprintf "%d.%02d°" (n / 100) (n mod 100) in
        assert (Zodiac.format ~decimal:true ~with_sign:false (Zodiac.position x) = expected))
      [ Float.pred tie; tie; Float.succ tie ]
  done
