type method_ = [ `Secondary | `Minor | `Tertiary | `SolarArc ]

let default_bodies = Body_catalog.major

type placement = {
  body : Ephemeris.body;
  longitude : float;
  natal_longitude : float; [@mel.as "natalLongitude"]
  degrees_per_symbolic_day : float; [@mel.as "degreesPerSymbolicDay"]
  degrees_per_target_day : float; [@mel.as "degreesPerTargetDay"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
  was_retrograde : bool; [@mel.as "wasRetrograde"]
}

let days_per_year = 365.25
let rate = function `Minor -> 27.321582 | `Tertiary -> 12. | `Secondary | `SolarArc -> 1.

(* Nonfinite inputs propagate through these affine maps. Checking the result
   also catches overflow from a pair of finite, unrepresentable endpoints. *)
let finite_ut x =
  if not (Float.is_finite x) then invalid_arg "expected finite progression dates";
  Time.ut_of_jd x

let symbolic_date method_ birth target =
  let b = Time.jd_of_ut birth and t = Time.jd_of_ut target in
  finite_ut (b +. ((t -. b) /. days_per_year *. rate method_))

let target_date method_ birth symbolic =
  let b = Time.jd_of_ut birth and s = Time.jd_of_ut symbolic in
  finite_ut (b +. ((s -. b) /. rate method_ *. days_per_year))

let placement (method_ : method_) scale (n : Ephemeris.position) (d : Ephemeris.position) arc body =
  let solar = method_ = `SolarArc in
  let speed = d.longitude_speed in
  {
    body;
    natal_longitude = n.longitude;
    longitude =
      (if solar && body <> `Sun then Angular_geometry.wrap (n.longitude +. arc) else d.longitude);
    degrees_per_symbolic_day = speed;
    degrees_per_target_day = speed *. scale;
    is_retrograde = speed < 0.;
    was_retrograde = n.is_retrograde;
  }

let target_scale m ut = rate m /. days_per_year *. Time.tt_days_per_ut_day ut

let build_positions (method_ : method_) scale natal_sun natal_body directed bodies =
  let sun = if method_ = `SolarArc then Some (natal_sun (), directed `Sun) else None in
  Array.mapi
    (fun i body ->
      match sun with
      | Some (n, d) ->
          placement method_ scale
            (if body = `Sun then n else natal_body i body)
            d (d.longitude -. n.longitude) body
      | None -> placement method_ scale (natal_body i body) (directed body) 0. body)
    bodies

let positions method_ birth target bodies =
  let ut = symbolic_date method_ birth target in
  let natal = Ephemeris.positions_at (Time.to_tt birth) in
  build_positions method_ (target_scale method_ ut)
    (fun () -> natal `Sun)
    (fun _ b -> natal b)
    (Ephemeris.positions_at (Time.to_tt ut))
    bodies

let lunar_phase method_ birth target =
  (* A solar arc rotates both luminaries by the same angle and preserves
     their separation and distances. *)
  let symbolic = symbolic_date method_ birth target in
  let ut = match method_ with `SolarArc -> birth | _ -> symbolic in
  let at = Ephemeris.positions_at (Time.to_tt ut) in
  Ephemeris.phase_of_positions (at `Moon) (at `Sun)

let base_orb : Aspects.kind -> float = function
  | Conjunction | Sextile | Square | Trine | Opposition -> 1.
  | Septile | Novile | Decile -> 0.3
  | _ -> 0.5

let default_aspects = Aspects.config ~orb:base_orb ()

let moving_points ps =
  Array.map
    (fun p ->
      Aspects.
        {
          name = Ephemeris.body_name p.body;
          longitude = p.longitude;
          speed = Some p.degrees_per_target_day;
        })
    ps

let natal_aspects config ps moving =
  let fixed =
    Array.mapi
      (fun i p ->
        Aspects.{ name = moving.(i).name; longitude = p.natal_longitude; speed = Some 0. })
      ps
  in
  Aspects.between config moving fixed
  |> Array.to_list
  |> List.filter (fun (a : Aspects.aspect) -> a.body1 <> a.body2)
  |> Array.of_list

let aspects_at ?(config = default_aspects) ~within m birth target bodies =
  let ps = positions m birth target bodies in
  let moving = moving_points ps in
  if within then Aspects.within config moving else natal_aspects config ps moving

type angle_method = [ `solar_arc | `symbolic_time ]

type chart_planet = {
  position : placement;
  zodiac : Zodiac.position;
  natal_house : int; [@mel.as "natalHouse"]
}

type chart = {
  method_ : method_; [@mel.as "method"]
  angle_method : angle_method; [@mel.as "angleMethod"]
  birth_ut : Time.ut; [@mel.as "birthUT"]
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_ut : Time.ut; [@mel.as "symbolicUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  solar_arc : float; [@mel.as "solarArc"]
  angles : Houses.angles;
  natal_houses : Houses.division; [@mel.as "natalHouses"]
  planets : chart_planet array;
  moon_phase : Ephemeris.phase; [@mel.as "moonPhase"]
  natal_aspects : Aspects.aspect array; [@mel.as "natalAspects"]
  progressed_aspects : Aspects.aspect array; [@mel.as "progressedAspects"]
}

(* Cache the two luminaries only. The remaining bodies are read once per list. *)
let epoch tt =
  let at = Ephemeris.positions_at tt in
  let sun = lazy (at `Sun) and moon = lazy (at `Moon) in
  function `Sun -> Lazy.force sun | `Moon -> Lazy.force moon | b -> at b

let prepare ?(config = default_aspects) ~angle_method ~system ~latitude ~longitude m birth
    bodies =
  let bodies = Array.copy bodies in
  if not (Float.is_finite (Time.jd_of_ut birth)) then invalid_arg "expected finite birth UT";
  let birth_tt = Time.to_tt birth in
  let natal = epoch birth_tt in
  let natal_positions = Array.map natal bodies in
  let natal_sun = natal `Sun in
  let natal_moon = if m = `SolarArc then Some (natal `Moon) else None in
  let frame = Houses.at_scales ~latitude ~longitude birth birth_tt in
  let division = Houses.divide frame system in
  fun target ->
    let symbolic_ut = symbolic_date m birth target in
    let symbolic_tt = Time.to_tt symbolic_ut in
    let directed = epoch symbolic_tt in
    let secondary =
      if m = `Secondary || m = `SolarArc then directed `Sun
      else Ephemeris.get_position `Sun (Time.to_tt (symbolic_date `Secondary birth target))
    in
    let solar_arc = Angular_geometry.wrap (secondary.longitude -. natal_sun.longitude) in
    let planets =
      build_positions m (target_scale m symbolic_ut)
        (fun () -> natal_sun)
        (fun i _ -> natal_positions.(i))
        directed bodies
    in
    let moving = moving_points planets in
    let natal_houses = Houses.copy_division division in
    let angles =
      match angle_method with
      | `solar_arc -> Houses.shift_angles (Houses.frame_angles frame) solar_arc
      | `symbolic_time ->
          Houses.frame_angles (Houses.at_scales ~latitude ~longitude symbolic_ut symbolic_tt)
    in
    let moon_phase =
      match natal_moon with
      | Some moon -> Ephemeris.phase_of_positions moon natal_sun
      | None -> Ephemeris.phase_of_positions (directed `Moon) (directed `Sun)
    in
    {
      method_ = m;
      angle_method;
      birth_ut = birth;
      target_ut = target;
      symbolic_ut;
      symbolic_tt;
      solar_arc;
      angles;
      natal_houses;
      planets =
        Array.map
          (fun position ->
            {
              position;
              zodiac = Zodiac.position position.longitude;
              natal_house = Houses.house_of natal_houses position.longitude;
            })
          planets;
      moon_phase;
      progressed_aspects = Aspects.within config moving;
      natal_aspects = natal_aspects config planets moving;
    }

let chart ?config ~angle_method ~system ~latitude ~longitude m birth target bodies =
  prepare ?config ~angle_method ~system ~latitude ~longitude m birth bodies target
