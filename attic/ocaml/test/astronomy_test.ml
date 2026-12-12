open Celestine

let tt = Time.tt_of_jd

let () =
  let phases = Events.lunar_phases (tt 2451545.) (tt 2451575.) in
  assert (Array.length phases = 4);
  let eclipses = Eclipse.find (tt 2461041.5) (tt 2461406.5) in
  assert (Array.length eclipses = 4);
  let e = eclipses.(2) in
  assert (e.kind = `Solar && e.classification = "total");
  let local =
    Eclipse.local_solar e.jd { latitude = 64.1466; longitude = -21.9426; elevation = 0. }
  in
  assert (local.visible && local.classification = "total" && local.obscuration = 1.);
  let site = Frames.site e.jd { latitude = 0.; longitude = 0.; elevation = 0. } in
  let body = Ephemeris.get_position ~include_speed:false ~include_nutation:true `Moon e.jd in
  let h = Frames.horizontal site body in
  assert (h.azimuth >= 0. && h.azimuth < 360. && abs_float h.altitude <= 90.);
  let birth = Time.ut_of_jd 2415020.5 and target = Time.ut_of_jd 2418673. in
  let snap = Chart.snapshot ~latitude:30. ~longitude:10. birth in
  assert (Array.length snap.planets = 10);
  let p = (Progressions.positions `Secondary birth target [| `Moon |]).(0) in
  assert (
    p.longitude
    = (Ephemeris.get_position `Moon
         (Time.to_tt (Progressions.symbolic_date `Secondary birth target)))
        .longitude);
  let orbit = Ephemeris.Lunar_orbit.elements (tt 2451545.) in
  assert (abs_float (orbit.apogee -. 252.979401) < 0.02);
  assert (Events.stations `Chiron (tt 2378496.99999) (tt 2378497.00001) = [||])

(* Cardinal directions for an equatorial target at RA 0 and 1 AU. At a
   quarter turn the equatorial observer's parallax is exactly atan(R/AU).
   The rotational aberration in west-positive hour angle is −(v/c) cos H. *)
let () =
  let ut = Time.ut_of_jd 2451545. in
  let tt = Time.to_tt ut and rad = Float.pi /. 180. in
  let gast =
    Time.greenwich_mean_sidereal_time ut
    +. (Frames.nutation_longitude tt *. cos (Frames.true_obliquity tt *. rad))
  in
  let target : Position.t =
    {
      longitude = 0.;
      latitude = 0.;
      distance = 1.;
      longitude_speed = 0.;
      is_retrograde = false;
    }
  in
  let parallax = atan (6378.137 /. 149597870.7) /. rad in
  let beta = 0.46510108489755 /. 299792.458 in
  List.iter
    (fun (rotation, geometric_hour_angle) ->
      let longitude = mod_float (rotation -. gast +. 540.) 360. -. 180. in
      let site = Frames.site_at ut tt { latitude = 0.; longitude; elevation = 0. } in
      let result = Frames.horizontal site target in
      let h = geometric_hour_angle -. (beta *. cos (geometric_hour_angle *. rad) /. rad) in
      let hour_angle = Float.rem (h +. 540.) 360. -. 180. in
      let altitude = 90. -. abs_float hour_angle in
      let range =
        Float.hypot (cos (rotation *. rad) -. (6378.137 /. 149597870.7)) (sin (rotation *. rad))
      in
      assert (abs_float (result.distance -. range) < 1e-14);
      assert (abs_float (Frames.norm result.vector -. range) < 2e-12);
      assert (abs_float (result.altitude -. altitude) < 1e-10);
      let difference = Float.rem (result.hour_angle -. hour_angle +. 540.) 360. -. 180. in
      assert (abs_float difference < 1e-10))
    [ (0., 0.); (90., 90. +. parallax); (180., 180.); (-90., -90. -. parallax) ]
