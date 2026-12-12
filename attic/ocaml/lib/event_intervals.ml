open Event_search

type sign_span = { sign : int; start : Time.tt; finish : Time.tt [@mel.as "end"] }

type sign_report = {
  body : Ephemeris.body;
  start_sign : int; [@mel.as "startSign"]
  end_sign : int; [@mel.as "endSign"]
  ingresses : event array;
  spans : sign_span array;
}

type lunar_aspect = { body : Ephemeris.body; angle : float; jd : Time.tt }

type void_period = {
  sign : int;
  start : Time.tt;
  finish : Time.tt; [@mel.as "end"]
  last_aspect : lunar_aspect option; [@mel.as "lastAspect"]
}

let signs_during ?(include_nutation = false) ?bodies start stop =
  check_interval (Time.jd_of_tt start) (Time.jd_of_tt stop);
  let first = Ephemeris.positions_at ~include_nutation start in
  let last = if start = stop then first else Ephemeris.positions_at ~include_nutation stop in
  Array.map
    (fun body ->
      let start_sign = Zodiac.sign (first body).longitude in
      let ingresses = ingresses ~include_nutation body start stop in
      let rec intervals acc first sign i =
        if i = Array.length ingresses then
          Array.of_list (List.rev ({ start = first; finish = stop; sign } :: acc))
        else
          let h = ingresses.(i) in
          if h.jd >= stop then intervals acc first sign (Array.length ingresses)
          else
            let entered = entered_sign h.target h.retrograde in
            let acc =
              if h.jd > first then { start = first; finish = h.jd; sign } :: acc else acc
            in
            intervals acc h.jd entered (i + 1)
      in
      {
        body;
        start_sign;
        end_sign = (if start = stop then start_sign else Zodiac.sign (last body).longitude);
        ingresses;
        spans = intervals [] start start_sign 0;
      })
    (match bodies with Some xs -> xs | None -> Body_catalog.major ())

let ascendant_signs ?(include_nutation = false) ~latitude ~longitude start stop =
  let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
  check_interval a b;
  if not (abs_float latitude < 90. && abs_float longitude <= 180.) then
    invalid_arg "invalid geographic coordinates";
  let shift tt = if include_nutation then Frames.nutation_longitude tt else 0. in
  let rate = 24. *. Time.gmst_rate_per_hour () in
  let hour_angle t sign =
    let tt = Time.tt_of_jd t in
    let eps = Frames.mean_obliquity tt in
    if abs_float latitude +. abs_float eps >= 90. then invalid_arg "polar ascendant";
    let armc = Time.greenwich_mean_sidereal_time (Time.to_ut tt) +. longitude in
    Angular_geometry.principal
      (armc -. Houses.rising_armc ~latitude ~obliquity:eps (float (30 * sign) -. shift tt))
  in
  if abs_float latitude +. abs_float (Frames.mean_obliquity start) >= 90. then
    invalid_arg "polar ascendant";
  let initial =
    Houses.frame_angles (Houses.at_scales ~latitude ~longitude (Time.to_ut start) start)
  in
  let sign = Zodiac.sign (initial.ascendant +. shift start) in
  let next s = (s + 1) mod 12 in
  (* At a returned boundary the true root can be half a JD ulp in the future. *)
  let sign =
    if abs_float (hour_angle a (next sign) /. rate) <= 3e-10 then next sign else sign
  in
  let rec spans acc t sign =
    let n = next sign in
    let guess = t +. (Angular_geometry.wrap (-.hour_angle t n) /. rate) in
    let rec refine count x =
      let y = x -. (hour_angle x n /. rate) in
      if x = y || count = 0 then y else refine (count - 1) y
    in
    let root = refine 3 guess in
    let add x = { sign; start = Time.tt_of_jd t; finish = Time.tt_of_jd x } :: acc in
    if root <= t then invalid_arg "ascendant crossing below TT resolution";
    if root < b then spans (add root) root n else Array.of_list (List.rev (add b))
  in
  spans [] a sign

let void_of_course_moon ?(include_nutation = false) ?bodies start stop =
  let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
  check_interval a b;
  let edges =
    ingresses ~include_nutation `Moon (Time.tt_of_jd (a -. 4.)) (Time.tt_of_jd (b +. 4.))
  in
  let n = Array.length edges - 1 in
  if n < 1 || edges.(0).jd > start || edges.(n).jd < stop then
    invalid_arg "incomplete lunar sign stay";
  (* Only the first and last overlapping stays require the four-day lookaround.
     Discard exterior stays before evaluating any partner ephemeris. *)
  let lo = ref 0 and hi = ref n in
  while edges.(!lo + 1).jd < start do
    incr lo
  done;
  while edges.(!hi - 1).jd > stop do
    decr hi
  done;
  let first_edge = !lo and last_edge = !hi in
  let first_jd = edges.(first_edge).jd and last_jd = edges.(last_edge).jd in
  let latest = Array.make n None in
  let angles = [| 0.; 60.; 90.; 120.; 180.; 240.; 270.; 300. |] in
  let bodies =
    match bodies with
    | None -> [| `Sun; `Mercury; `Venus; `Mars; `Jupiter; `Saturn |]
    | Some xs -> xs
  in
  let rec locate t lo hi =
    if lo + 1 >= hi then lo
    else
      let mid = (lo + hi) / 2 in
      if edges.(mid).jd <= t then locate t mid hi else locate t lo mid
  in
  (* On the measured modern span the Moon outruns the major planets.
     Only the final crossed angle in each sign stay can open a void.
     Share both endpoint observations across partners and adjacent stays. *)
  let fast, other =
    List.partition
      (fun body -> modern_interval first_jd last_jd && slower_than_moon body)
      (Array.to_list bodies
      |> List.filter (fun b -> b <> `Moon)
      |> unique compare |> Array.to_list)
  in
  (if not (List.is_empty fast) then
     let sample_all jd =
       let at = Ephemeris.positions_at jd in
       let moon = at `Moon in
       fun body ->
         let p = at body in
         (moon.longitude -. p.longitude, moon.longitude_speed -. p.longitude_speed)
     in
     let previous = ref (sample_all first_jd) in
     for i = first_edge to last_edge - 1 do
       let a = Time.jd_of_tt edges.(i).jd and b = Time.jd_of_tt edges.(i + 1).jd in
       let current = sample_all edges.(i + 1).jd in
       let candidates =
         List.map
           (fun body ->
             let raw, speed = current body in
             let hi = Angular_geometry.wrap raw in
             let rec last j =
               if j < 0 then -60. else if angles.(j) < hi then angles.(j) else last (j - 1)
             in
             let level = last 7 in
             ((hi -. level) /. speed, body, hi, level))
           fast
         |> sorted (fun (t, _, _, _) (u, _, _, _) -> Float.compare t u)
       in
       (* The estimate only chooses visit order. Each rejection is decided by
         actual longitudes at the incumbent and the following ingress. *)
       let lower = ref a and left = ref !previous in
       Array.iter
         (fun (_, body, hi, level) ->
           let x, _ = !left body in
           let lo = hi -. Angular_geometry.principal (hi -. x) in
           if level >= lo then
             let t =
               if level = lo then !lower
               else
                 fst
                   (crossing_root
                      (relative_sample ~include_nutation:false `Moon (Some body))
                      (Angular_geometry.wrap level) !lower b (lo -. level) (hi -. level))
             in
             if t < b then (
               let jd = Time.tt_of_jd t and angle = Angular_geometry.wrap level in
               latest.(i) <- Some { body; angle = min angle (360. -. angle); jd };
               lower := t;
               left := sample_all jd))
         candidates;
       previous := current
     done);
  List.iter
    (fun body ->
      let hits = crossings ~relative_to:body `Moon angles first_jd last_jd in
      Array.iter
        (fun (h : event) ->
          if h.jd < last_jd then
            let i = locate h.jd first_edge last_edge in
            match latest.(i) with
            | Some p when p.jd >= h.jd -> ()
            | _ ->
                latest.(i) <- Some { body; angle = min h.target (360. -. h.target); jd = h.jd })
        hits)
    other;
  let result = ref [] in
  for i = last_edge - 1 downto first_edge do
    let last_aspect = latest.(i) in
    let first = match last_aspect with Some h -> h.jd | None -> edges.(i).jd in
    let finish = edges.(i + 1).jd in
    if first <= stop && finish >= start then
      result :=
        { sign = Zodiac.sign edges.(i).target; start = first; finish; last_aspect } :: !result
  done;
  Array.of_list !result
