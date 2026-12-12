open Event_search

type progressed_hit = {
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  retrograde : bool;
}

type progressed_ingress = {
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  retrograde : bool;
  sign : int;
}

type progressed_lunar_phase = {
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  retrograde : bool;
  angle : float;
}

(* Search in symbolic TT, select in target UT. A symbolic JD ulp spans hundreds
   of target JD ulps for secondary progressions. A rounded symbolic endpoint
   cannot decide which half-open target interval owns a hit. Scan whole arcs
   on a fixed grid so a second query sees exactly the same bracket and root. *)
let project ?solar_offset ~touches method_ birth driver other levels start stop prepare time_of
    make =
  check_interval (Time.jd_of_ut start) (Time.jd_of_ut stop);
  let symbolic t = Time.to_tt (Progressions.symbolic_date method_ birth t) in
  let first = symbolic start and last = symbolic stop in
  check_interval (Time.jd_of_tt first) (Time.jd_of_tt last);
  if
    start = stop
    || match other with Some b -> b = driver || method_ = `SolarArc | None -> false
  then [||]
  else
    let sample = prepare () in
    let found = ref [] in
    let emit =
     fun[@u] label t rate ->
      let tt = Time.tt_of_jd t in
      let target = Progressions.target_date method_ birth (Time.to_ut tt) in
      if (touches || rate <> 0.) && target >= start && target < stop then
        found := (make target tt (rate < 0.) label [@u]) :: !found
    in
    let visit lo hi origin stride =
      let lower =
        max lo (origin +. (floor ((Time.jd_of_tt first -. origin) /. stride) *. stride))
      and upper =
        min hi (origin +. (ceil ((Time.jd_of_tt last -. origin) /. stride) *. stride))
      in
      if lower <= upper then
        segments (boundaries driver other) (Time.tt_of_jd lower) (Time.tt_of_jd upper)
          (fun a b ->
            (* A fitted-model cut may lie inside the grid cell. Finish that
               one partial arc before resuming the same grid as a narrow query. *)
            let next = origin +. (ceil ((a -. origin) /. stride) *. stride) in
            if next > a && next < b then (
              sweep ~turn_grid:(turn_grid driver other) sample levels stride a next emit;
              sweep ~turn_grid:(turn_grid driver other) sample levels stride next b emit)
            else sweep ~turn_grid:(turn_grid driver other) sample levels stride a b emit)
    in
    (* Use a stable cadence on each side of the empirical fast-search range. *)
    let low = modern_start and high = modern_end in
    let slow = match other with None -> step driver | Some b -> min (step driver) (step b) in
    if Time.jd_of_tt first < low then visit neg_infinity low low slow;
    (if Time.jd_of_tt last >= low && Time.jd_of_tt first <= high then
       match solar_offset with
       | None ->
           visit low high low
             (search_stride driver other (Time.tt_of_jd low) (Time.tt_of_jd high))
       | Some offset ->
           (* The generator bounds the deviation from mean longitude and
              verifies strictly positive angular motion across this interval. *)
           let bound t = Sun_model.mean t -. offset in
           let lo = bound (max low (Time.jd_of_tt first)) -. Solar_series.excursion
           and hi = bound (min high (Time.jd_of_tt last)) +. Solar_series.excursion in
           solar_turns levels offset lo hi (fun[@u] label t ->
               if t >= low && t <= high then emit label t 1. [@u]));
    if Time.jd_of_tt last > high then visit high infinity high slow;
    unique (fun p q -> compare ((time_of p [@u]) : Time.tt) (time_of q [@u])) !found

let search ~touches method_ birth body other levels start stop =
  let driver = if method_ = `SolarArc then `Sun else body in
  let prepare () =
    let raw = relative_sample ~include_nutation:false driver other in
    if method_ <> `SolarArc || body = `Sun then raw
    else
      let natal = Ephemeris.positions_at (Time.to_tt birth) in
      let body_lon = (natal body).longitude and sun_lon = (natal `Sun).longitude in
      fun t ->
        let sun, speed = raw t in
        (body_lon +. (sun -. sun_lon), speed)
  in
  project ~touches method_ birth driver other levels start stop prepare

let project_aspect_levels method_ birth body other levels start stop =
  search ~touches:true method_ birth body other levels start stop
    (fun[@u] (p : progressed_hit) -> p.symbolic_tt)
    (fun[@u] target_ut symbolic_tt retrograde () -> { target_ut; symbolic_tt; retrograde })

let progressed_ingresses method_ birth body start stop =
  search ~touches:false method_ birth body None zodiac_levels start stop
    (fun[@u] (p : progressed_ingress) -> p.symbolic_tt)
    (fun[@u] target_ut symbolic_tt retrograde angle ->
      { target_ut; symbolic_tt; retrograde; sign = entered_sign angle retrograde })

let progressed_lunar_phases method_ birth start stop =
  project ~touches:true method_ birth `Moon (Some `Sun) phase_levels start stop
    (fun () -> lunar_elongation)
    (fun[@u] (p : progressed_lunar_phase) -> p.symbolic_tt)
    (fun[@u] target_ut symbolic_tt retrograde angle ->
      { target_ut; symbolic_tt; retrograde; angle })

(* Brackets are whole UT days so splitting a target window preserves its roots.
   At fixed obliquity each longitude residual is a single sidereal harmonic.
   Invert that harmonic, then correct for the live GMST and obliquity. *)
let symbolic_axis_levels ~touches m birth axis ~latitude ~longitude levels start stop emit =
  let symbolic t = Time.jd_of_ut (Progressions.symbolic_date m birth t) in
  let rotation t = Time.greenwich_mean_sidereal_time (Time.ut_of_jd t) +. longitude in
  let eps t = Frames.mean_obliquity (Time.to_tt (Time.ut_of_jd t)) in
  let spin = Time.gmst_rate_per_hour () *. 24. and rad = Angular_geometry.radians in
  let lo = symbolic start and hi = symbolic stop in
  let day = ref (floor lo) in
  let last = floor hi in
  if !day +. 1. <= !day || last +. 1. <= last then invalid_arg "unrepresentable angle interval";
  let rays =
    Array.map
      (fun (level, label) ->
        ( label,
          Houses.axis_level axis ~latitude level,
          Houses.axis_level axis ~latitude (Angular_geometry.wrap (level -. 90.)) ))
      levels
  in
  while !day <= last do
    let a = !day and b = !day +. 1. in
    let origin = rotation a and obliquity = eps a in
    (* A meridian, or a horizon outside the polar circles throughout the day,
       rotates forward. Only the increasing root points along the target ray. *)
    let monotone =
      axis = `midheaven || axis = `imumCoeli
      || abs_float latitude +. max obliquity (eps b) < 90.
    in
    Array.iter
      (fun (label, coefficients, perpendicular) ->
        let x, y, k = coefficients obliquity in
        let radius = sqrt ((x *. x) +. (y *. y)) in
        let ratio = -.k /. radius and phase = atan2 y x /. rad in
        let accept t rate =
          if
            t >= a && t < b && t >= lo && t <= hi
            && (touches || rate <> 0.)
            && ((not monotone) || rate > 0.)
          then begin
            let ut = Time.ut_of_jd t in
            let target = Progressions.target_date m birth ut in
            if target >= start && target < stop then begin
              let on_ray =
                monotone
                ||
                (* The perpendicular residual is the dot product. A zero-length
                   vector at horizon/ecliptic coincidence has no direction. *)
                let x, y, k = perpendicular (eps t) and theta = rotation t *. rad in
                (x *. cos theta) +. (y *. sin theta) +. k > 8. *. Float.epsilon *. radius
              in
              if on_ray then emit target (Time.to_tt ut) (rate < 0.) label
            end
          end
        in
        let occurrences theta f =
          let offset = Angular_geometry.wrap (theta -. origin) in
          (* A solar day spans slightly more than one sidereal turn. Include a
           small overlap at midnight for obliquity drift in the seed. *)
          let first = if offset > 359. then offset -. 360. else offset in
          let rec visit d =
            if d < spin +. 1. then (
              f (a +. (d /. spin));
              visit (d +. 360.))
          in
          visit first
        in
        if abs_float ratio < 0.99999 then begin
          let omega = acos ratio /. rad in
          let branch direction =
            occurrences
              (phase +. (direction *. omega))
              (fun seed ->
                let rec correct t n =
                  let x, y, k = coefficients (eps t) in
                  let r = sqrt ((x *. x) +. (y *. y)) in
                  let theta =
                    (atan2 y x +. (direction *. acos (max (-1.) (min 1. (-.k /. r))))) /. rad
                  in
                  let next = t +. (Angular_geometry.principal (theta -. rotation t) /. spin) in
                  if next = t || n = 0 then accept next (-.direction) else correct next (n - 1)
                in
                correct seed 3)
          in
          if not monotone then branch 1.;
          branch (-1.)
        end
        else if abs_float ratio <= 1.00001 then begin
          (* At a polar turning point two solutions can merge. Locate the
           extremum of the time-dependent residual and refine each flank. *)
          let residual t =
            let x, y, k = coefficients (eps t) and theta = rotation t *. rad in
            (x *. cos theta) +. (y *. sin theta) +. k
          in
          occurrences
            (phase +. if ratio > 0. then 0. else 180.)
            (fun seed ->
              let h = 0.0001 in
              let l = residual (seed -. h) and c = residual seed and r = residual (seed +. h) in
              let peak = seed -. (0.5 *. h *. (r -. l) /. (r +. l -. (2. *. c))) in
              let v = residual peak in
              if abs_float v <= 8. *. Float.epsilon *. radius then accept peak 0.
              else
                let flank u w left right =
                  if left *. right < 0. then
                    accept (station_root residual u w left right) (right -. left)
                in
                let left = peak -. 0.25 and right = peak +. 0.25 in
                flank left peak (residual left) v;
                flank peak right v (residual right))
        end)
      rays;
    day := b
  done

let axis_search ~touches m birth angle_method axis ~latitude ~longitude levels start stop
    time_of make =
  check_interval (Time.jd_of_ut start) (Time.jd_of_ut stop);
  Houses.validate_site ~latitude ~longitude birth;
  match angle_method with
  | `solar_arc ->
      if start = stop then [||]
      else
        let natal = Houses.axis_at axis ~latitude ~longitude birth in
        let offset =
          Angular_geometry.wrap (Sun_model.longitude (Time.jd_of_tt (Time.to_tt birth)))
          -. natal
        in
        project ~solar_offset:offset ~touches `Secondary birth `Sun None levels start stop
          (fun () t ->
            let l, v = Sun_model.track t in
            (l -. offset, v))
          time_of
          (fun[@u] target _ retrograde label ->
            (make target
               (Time.to_tt (Progressions.symbolic_date m birth target))
               retrograde label [@u]))
  | `symbolic_time ->
      let hits = ref [] in
      if start <> stop then
        symbolic_axis_levels ~touches m birth axis ~latitude ~longitude levels start stop
          (fun target tt retrograde label ->
            hits := (make target tt retrograde label [@u]) :: !hits);
      unique (fun p q -> compare (time_of p [@u]) (time_of q [@u])) !hits

let progressed_angle_ingresses m birth policy axis ~latitude ~longitude start stop =
  axis_search ~touches:false m birth policy axis ~latitude ~longitude zodiac_levels start stop
    (fun[@u] (p : progressed_ingress) -> p.symbolic_tt)
    (fun[@u] target_ut symbolic_tt retrograde angle ->
      { target_ut; symbolic_tt; retrograde; sign = entered_sign angle retrograde })
