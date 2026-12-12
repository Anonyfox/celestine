open Celestine

let ut = Time.ut_of_jd

let () =
  let birth = ut 2451545. and target = ut 2462502.5 in
  let bodies = [| `Sun; `Venus; `Moon |] in
  List.iter
    (fun m ->
      let prepare =
        Progressions.prepare ~angle_method:`symbolic_time ~system:`placidus ~latitude:70.
          ~longitude:10. m birth bodies
      in
      let c = prepare target in
      let planet = c.planets.(1).position in
      let d =
        Events.{ body = `Venus; target_point = Fixed planet.longitude; angle = 0.; orb = 0. }
      in
      let search = Events.progressed_aspect_times m birth d in
      let lo = ut (Time.jd_of_ut target -. 1.) and hi = ut (Time.jd_of_ut target +. 1.) in
      let hits = search lo hi in
      assert (Array.length hits = 1);
      let at = hits.(0).target_ut in
      assert (abs_float (Time.jd_of_ut at -. Time.jd_of_ut target) < 1e-5);
      assert (search lo at = [||] && Array.length (search at hi) = 1);
      assert (c.natal_houses.system = `porphyry);
      c.natal_houses.cusps.(0) <- nan;
      assert (Float.is_finite (prepare target).natal_houses.cusps.(0)))
    [ `Secondary; `Tertiary; `Minor; `SolarArc ]

(* The Mercury–Saturn sextiles span both reversals. These TT epochs are the
   cubic roots of the raw Horizons samples, independently reconstructed by
   js/audit-mercury-sextiles.mjs. Check the actual returned UT dates. *)
let () =
  let epochs = [| 2460040.1819558423; 2460076.863135522; 2460083.7782789445 |] in
  let to_ut jd = Time.jd_of_ut (Time.to_ut (Time.tt_of_jd jd)) in
  let birth = to_ut epochs.(0) -. 10. in
  let query = Events.{ body = `Mercury; target_point = Body `Saturn; angle = 60.; orb = 0. } in
  List.iter
    (fun (method_, rate, limit) ->
      let target jd = ut (birth +. ((to_ut jd -. birth) *. 365.25 /. rate)) in
      let hits =
        Events.progressed_aspect_times method_ (ut birth) query
          (target (epochs.(0) -. 1.))
          (target (epochs.(2) +. 1.))
      in
      assert (Array.length hits = 3);
      Array.iteri
        (fun i (hit : Events.progressed_hit) ->
          assert (hit.retrograde = (i = 1));
          assert (abs_float (Time.jd_of_tt hit.symbolic_tt -. epochs.(i)) *. 86400. < 4.7);
          assert (
            abs_float (Time.jd_of_ut hit.target_ut -. Time.jd_of_ut (target epochs.(i)))
            *. 86400.
            < limit))
        hits)
    [ (`Secondary, 1., 1714.); (`Minor, 27.321582, 63.); (`Tertiary, 12., 143.) ]
