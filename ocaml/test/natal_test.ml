open Celestine

let birth =
  Natal.
    {
      calendar = Time.{ year = 2000; month = 1; day = 1; hour = 12.; minute = 0.; second = 0. };
      timezone = 0.;
      latitude = 0.;
      longitude = 0.;
    }

let () =
  let c = Natal.calculate birth in
  assert (Time.jd_of_ut c.instant.ut = 2451545. && c.day);
  assert (Array.length c.planets = 15 && Array.length c.nodes = 2 && Array.length c.lots = 2);
  assert (Array.length c.cusps = 12 && c.cusps.(11).house = 12);
  assert (
    c.planets.(0).place.zodiac.formatted
    = (Zodiac.position c.planets.(0).position.longitude).formatted);
  Array.iter
    (fun (p : Natal.planet) ->
      assert (p.place.house = Houses.house_of c.division p.position.longitude))
    c.planets;
  assert (
    Array.for_all
      (fun (_, xs) -> Array.for_all (fun e -> Array.exists (( == ) e) c.aspects) xs)
      c.index.by_body);
  assert (c.summary.polarity.positive + c.summary.polarity.negative = 15);
  let options =
    {
      Natal.defaults with
      system = `koch;
      asteroids = false;
      chiron = false;
      nodes = `both;
      lilith = `off;
      lots = false;
      patterns = false;
    }
  in
  let polar = Natal.calculate ~options ~delta_t_seconds:0. { birth with latitude = 80. } in
  assert (polar.division.requested = `koch && polar.division.system = `porphyry);
  assert (
    Array.length polar.planets = 10
    && Array.length polar.nodes = 4
    && polar.lilith = [||] && polar.lots = [||] && polar.patterns = [||]);
  assert (Time.jd_of_ut polar.instant.ut = Time.jd_of_tt polar.instant.tt);
  assert (Natal.invalid_field { birth with latitude = 90. } = Some "latitude")

let () =
  let chart = Natal.calculate birth in
  let tt = chart.instant.tt in
  let s = Chart.transits_at ~bodies:[| `Mars |] chart tt in
  assert (s.tt = tt && Array.length s.moving = 1);
  let p = s.moving.(0) in
  assert (p.position = Ephemeris.get_position `Mars tt);
  assert (p.house = Houses.house_of chart.division p.position.longitude);
  assert (
    Array.exists
      (fun (a : Aspects.aspect) ->
        a.body1 = "Mars" && a.body2 = "Mars" && a.kind = "conjunction")
      s.aspects)
