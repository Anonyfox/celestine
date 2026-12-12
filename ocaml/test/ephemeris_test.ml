open Celestine

(* First Horizons TT epoch; the degrees and AU are independent fixture values. *)
let () =
  let open Ephemeris in
  let tt = Time.tt_of_jd 2378497. in
  let epoch = at_tt tt in
  let check p lon lat au lon_limit lat_limit distance_limit =
    assert (abs_float (p.longitude -. lon) *. 3600. < lon_limit);
    assert (abs_float (p.latitude -. lat) *. 3600. < lat_limit);
    assert (abs_float (p.distance -. au) < distance_limit)
  in
  check (sun_at epoch) 280.94114 0.000042 0.9832202 0.33 0.16 6.5e-7;
  check (mercury_at epoch) 267.943774 3.232874 0.7144421 1.21 0.76 3.2e-6;
  assert (sun_at epoch = get_sun_position tt);
  assert (mercury_at epoch = get_mercury_position tt);
  let p = get_mercury_position ~include_speed:false tt in
  assert (p.longitude_speed = 0. && not p.is_retrograde);
  let station = 2415094.0571869 in
  let rate delta = (get_mercury_position (Time.tt_of_jd (station +. delta))).longitude_speed in
  assert (rate (-0.25) > 0. && rate 0.25 < 0.);
  assert (abs_float (rate 0.) *. 3600. < 0.18)

let () =
  let open Ephemeris in
  let tt = Time.tt_of_jd 2451545. in
  let bodies = [| `Moon; `Saturn; `Chiron; `TrueNorthNode; `Vesta |] in
  let all = get_all_positions ~include_nutation:true bodies tt in
  Array.iteri
    (fun i body -> assert (all.(i) = get_position ~include_nutation:true body tt))
    bodies;
  assert (Array.length (get_all_positions [||] tt) = 0);
  assert ((get_position `Pallas tt).distance > 0.)

(* Earth acceleration is unnecessary at a single reception epoch. The
   observer's position and aberration velocity must stay identical in both
   modes, in individual calls and in a shared epoch. *)
let () =
  let open Ephemeris in
  List.iter
    (fun (jd, bodies) ->
      let tt = Time.tt_of_jd jd in
      let positions = get_all_positions ~include_speed:false bodies tt in
      let motion = get_all_positions ~include_speed:true bodies tt in
      Array.iteri
        (fun i body ->
          let p = positions.(i) and q = motion.(i) in
          assert (p = get_position ~include_speed:false body tt);
          assert (
            p.longitude = q.longitude && p.latitude = q.latitude && p.distance = q.distance);
          assert (p.longitude_speed = 0. && not p.is_retrograde))
        bodies)
    [
      (2300000., [| `Venus; `Mars; `Saturn |]);
      (2378497., [| `Venus; `Mars; `Saturn; `Neptune |]);
      (2451545., [| `Neptune; `Saturn; `Mars; `Venus |]);
      (2524500., [| `Venus; `Mars; `Saturn; `Neptune |]);
    ]
