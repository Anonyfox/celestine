open Event_search

type event = Event_search.event = {
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  target : float;
  retrograde : bool;
}

let crossings ?include_nutation ?relative_to body targets start stop =
  Event_search.crossings ~touches:true ?include_nutation ?relative_to body targets start stop

let station_event sample x l y r =
  let t = station_root (fun t -> (sample t).Position.longitude_speed) x y l r in
  record t (sample t).longitude (r < 0.)

(* Use identical station brackets for a range scan and a point lookup.
   A longitude-speed root can vary by several JD ulps when its bracket
   changes. Filter the reproducible root against the original endpoints. *)
let station_grid ?at ~include_nutation body start stop =
  let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
  check_interval a b;
  let sample t = Ephemeris.get_position ~include_nutation body (Time.tt_of_jd t) in
  let found = ref [] in
  let region left right stride =
    if a <= right && b >= left then
      let lower = max left (stride *. (ceil (max a left /. stride) -. 1.))
      and upper = min right (stride *. (floor (min b right /. stride) +. 1.)) in
      segments (Ephemeris.model_boundaries body) (Time.tt_of_jd lower) (Time.tt_of_jd upper)
        (fun lo hi ->
          let pivot =
            match at with
            | None -> lo
            | Some t -> min hi (max lo (stride *. floor (Time.jd_of_tt t /. stride)))
          in
          let rec walk forward t v remaining =
            if remaining > 0 && if forward then t < hi else t > lo then (
              let x =
                if forward then min hi (stride *. (floor (t /. stride) +. 1.))
                else max lo (stride *. (ceil (t /. stride) -. 1.))
              in
              if x = t then invalid_arg "TT interval exceeds numerical resolution";
              let w = (sample x).longitude_speed in
              let crosses = v < 0. <> (w < 0.) in
              (if crosses then
                 let event =
                   if forward then station_event sample t v x w
                   else station_event sample x w t v
                 in
                 if event.jd >= start && event.jd <= stop then found := event :: !found);
              walk forward x w (remaining - Bool.to_int crosses))
          in
          let speed = (sample pivot).longitude_speed in
          match at with
          | None -> walk true pivot speed max_int
          | Some _ ->
              walk false pivot speed 3;
              walk true pivot speed 4)
  in
  (match body with
  | `Mercury ->
      region neg_infinity modern_start 4.;
      region modern_start modern_end 8.;
      region modern_end infinity 4.
  | _ -> region neg_infinity infinity (station_stride body start stop));
  unique (fun a b -> compare a.jd b.jd) !found

let stations ?(include_nutation = false) body start stop =
  station_grid ~include_nutation body start stop

let ingresses = Event_search.ingresses
let lunar_phases = Event_search.lunar_phases

let seasons start stop =
  crossings ~include_nutation:true `Sun [| 0.; 90.; 180.; 270. |] start stop

type phase_name =
  [ `New
  | `WaxingCrescent
  | `FirstQuarter
  | `WaxingGibbous
  | `Full
  | `WaningGibbous
  | `LastQuarter
  | `WaningCrescent ]

let phase_name tt =
  let angle = (Ephemeris.moon_phase tt).elongation in
  match int_of_float ((angle +. 22.5) /. 45.) mod 8 with
  | 0 -> `New
  | 1 -> `WaxingCrescent
  | 2 -> `FirstQuarter
  | 3 -> `WaxingGibbous
  | 4 -> `Full
  | 5 -> `WaningGibbous
  | 6 -> `LastQuarter
  | _ -> `WaningCrescent

type target = Fixed of float | Body of Ephemeris.body

let fixed x = Fixed x
let moving b = Body b

type query = { body : Ephemeris.body; target_point : target; angle : float; orb : float }

type pass = {
  query_index : int; [@mel.as "queryIndex"]
  start_tt : Time.tt; [@mel.as "start"]
  end_tt : Time.tt; [@mel.as "end"]
  exact : event array;
}

let validate_query q =
  if not (q.angle >= 0. && q.angle <= 180. && q.orb >= 0. && q.orb <= 180.) then
    invalid_arg "expected angle and orb in [0,180]";
  match q.target_point with
  | Fixed x when not (Float.is_finite x) -> invalid_arg "invalid fixed longitude"
  | _ -> ()

let branches center angle add =
  add (Angular_geometry.wrap (center +. angle));
  if angle > 0. && angle < 180. then add (Angular_geometry.wrap (center -. angle))

let aspect_levels center angle =
  let levels = ref [] in
  branches center angle (fun v -> levels := (v, ()) :: !levels);
  sorted_levels !levels

let query_group q =
  match q.target_point with
  | Fixed x -> ((q.body, None), Angular_geometry.wrap x)
  | Body b -> ((q.body, Some b), 0.)

let same_body body = function Some (target : Ephemeris.body) -> body = target | None -> false

(* One scan per distinct moving pair or body against all its fixed targets.
   Boundaries and exact hits share the same positions and relative stations. *)
let aspect_passes ?(include_nutation = false) queries start stop =
  let first = Time.jd_of_tt start and last = Time.jd_of_tt stop in
  check_interval first last;
  let groups = ref [] and result = ref [] in
  Array.iteri
    (fun i q ->
      validate_query q;
      let key, center = query_group q in
      let body, other = key in
      let rec slot = function
        | [] ->
            let xs = ref [] in
            groups := (key, xs) :: !groups;
            xs
        | ((b, o), xs) :: rest ->
            let same =
              match (o, other) with
              | None, None -> true
              | Some (a : Ephemeris.body), Some b -> a = b
              | _ -> false
            in
            if b = body && same then xs else slot rest
      in
      let slot = slot !groups in
      slot := (i, q, center) :: !slot)
    queries;
  List.iter
    (fun ((body, other), items) ->
      if (not (same_body body other)) && first < last then (
        let sample = relative_sample ~include_nutation body other in
        let stride = search_stride body other start stop in
        let slots = Array.of_list !items in
        let levels = ref [] in
        Array.iteri
          (fun k (_, q, center) ->
            let level boundary v =
              branches center v (fun a -> levels := (a, (k, boundary)) :: !levels)
            in
            level false q.angle;
            if q.orb > 0. then (
              if q.angle -. q.orb > 0. then level true (q.angle -. q.orb);
              if q.angle +. q.orb < 180. then level true (q.angle +. q.orb)))
          slots;
        let levels = sorted_levels !levels in
        segments (boundaries body other) start stop (fun lo hi ->
            let hits = Array.make (Array.length slots) []
            and cuts = Array.make (Array.length slots) [] in
            sweep ~turn_grid:(turn_grid body other) sample levels stride lo hi
              (fun[@u] (k, boundary) t r ->
                if boundary then cuts.(k) <- t :: cuts.(k)
                else if t < last then hits.(k) <- (t, r) :: hits.(k));
            (* Queries without a boundary in this segment share one midpoint. *)
            let middle = lazy (fst (sample (lo +. ((hi -. lo) *. 0.5)))) in
            Array.iteri
              (fun k (query_index, q, center) ->
                let hits =
                  unique (fun (x, _) (y, _) -> Float.compare x y) hits.(k)
                  |> Array.to_list
                  |> List.map (fun (t, r) -> record t q.angle (r < 0.))
                in
                let push a b exact =
                  result :=
                    {
                      query_index;
                      start_tt = Time.tt_of_jd a;
                      end_tt = Time.tt_of_jd b;
                      exact = Array.of_list exact;
                    }
                    :: !result
                in
                if q.orb = 0. then
                  List.iter
                    (fun h ->
                      let t = Time.jd_of_tt h.jd in
                      push t t [ h ])
                    hits
                else
                  let inside a b =
                    abs_float
                      (Aspect_analysis.separation
                         (if a = lo && b = hi then Lazy.force middle
                          else fst (sample (a +. ((b -. a) *. 0.5))))
                         center
                      -. q.angle)
                    <= q.orb
                  in
                  let rec pieces acc = function
                    | a :: (b :: _ as rest) ->
                        let acc =
                          if inside a b then
                            match acc with
                            | (x, y) :: tail when y = a -> (x, b) :: tail
                            | _ -> (a, b) :: acc
                          else acc
                        in
                        pieces acc rest
                    | _ -> acc
                  in
                  let intervals =
                    pieces [] (Array.to_list (unique Float.compare (lo :: hi :: cuts.(k))))
                  in
                  let rec consume a b acc = function
                    | h :: rest when Time.jd_of_tt h.jd <= b ->
                        consume a b (if Time.jd_of_tt h.jd >= a then h :: acc else acc) rest
                    | rest -> (List.rev acc, rest)
                  in
                  ignore
                    (List.fold_left
                       (fun remaining (a, b) ->
                         let exact, rest = consume a b [] remaining in
                         push a b exact;
                         rest)
                       hits (List.rev intervals)))
              slots)))
    !groups;
  sorted
    (fun a b ->
      let c = compare a.start_tt b.start_tt in
      if c <> 0 then c else compare a.query_index b.query_index)
    !result

let aspect_times ?(include_nutation = false) query start stop =
  validate_query query;
  let (_, other), center = query_group query in
  if same_body query.body other then (
    check_interval (Time.jd_of_tt start) (Time.jd_of_tt stop);
    [||])
  else
    let levels = aspect_levels center query.angle and found = ref [] in
    let sample = relative_sample ~include_nutation query.body other in
    let stride = search_stride query.body other start stop in
    let last = Time.jd_of_tt stop in
    segments (boundaries query.body other) start stop (fun a b ->
        sweep ~turn_grid:(turn_grid query.body other) sample levels stride a b (fun[@u] () t rate ->
            if t < last then found := record t query.angle (rate < 0.) :: !found));
    unique (fun a b -> compare a.jd b.jd) !found

type house_ingress = {
  at : event;
  from_house : int; [@mel.as "fromHouse"]
  to_house : int; [@mel.as "toHouse"]
}

let house_ingresses ?(include_nutation = false) division body start stop =
  let found = ref [] in
  segments (Ephemeris.model_boundaries body) start stop (fun a b ->
      let tt = Time.tt_of_jd in
      let events =
        Event_search.crossings ~touches:false ~include_nutation body division.Houses.cusps
          (tt a) (tt b)
      in
      let house t =
        Houses.house_of division
          (Ephemeris.get_position ~include_nutation body (tt t)).longitude
      in
      Array.iteri
        (fun i at ->
          let t = Time.jd_of_tt at.jd in
          if t < Time.jd_of_tt stop then
            let before = if i > 0 then Time.jd_of_tt events.(i - 1).jd else a
            and after =
              if i + 1 < Array.length events then Time.jd_of_tt events.(i + 1).jd else b
            in
            let from_house = house (if t = before then t -. 1e-6 else (before +. t) *. 0.5)
            and to_house = house (if t = after then t +. 1e-6 else (t +. after) *. 0.5) in
            if from_house <> to_house then found := { at; from_house; to_house } :: !found)
        events);
  Array.of_list (List.rev !found)

type retrograde_period = {
  begins : event;
  ends : event;
  shadow_start : Time.tt option; [@mel.as "shadowStart"]
  shadow_end : Time.tt option; [@mel.as "shadowEnd"]
}

(* On a direct arc only its immediately preceding and following retrograde
   pairs can shadow an instant. Three station brackets on either side bound
   both pairs and both shadows. The pivot may precede the query by a step. *)
(* Report complete station pairs inside [start,stop). A shadow endpoint is
   absent when its direct crossing is outside the supplied search range. *)
let collect_retrograde_periods near ~include_nutation body start stop =
  let found = ref [] in
  segments (Ephemeris.model_boundaries body) start stop (fun a b ->
      let tt = Time.tt_of_jd in
      let ss = station_grid ?at:near ~include_nutation body (tt a) (tt b) in
      let direct_cross ~last angle lo hi =
        Event_search.crossings ~touches:false ~include_nutation body [| angle |] lo hi
        |> Array.fold_left
             (fun pick (e : event) ->
               if not e.retrograde && e.jd < stop && (last || Option.is_none pick)
               then Some e.jd else pick)
             None
      in
      let seen_upcoming = ref false in
      for i = 0 to Array.length ss - 2 do
        let begins = ss.(i) and ends = ss.(i + 1) in
        if
          begins.retrograde && (not ends.retrograde)
          && Time.jd_of_tt ends.jd < Time.jd_of_tt stop
        then
          let lo = if i = 0 then tt a else ss.(i - 1).jd
          and hi = if i + 2 = Array.length ss then tt b else ss.(i + 2).jd in
          let relevant =
            match near with
            | None -> true
            | Some at ->
                let upcoming = at < begins.jd && not !seen_upcoming in
                if upcoming then seen_upcoming := true;
                upcoming || (lo <= at && at <= hi)
          in
          if relevant then
            let shadow_start = direct_cross ~last:true ends.target lo begins.jd
            and shadow_end = direct_cross ~last:false begins.target ends.jd hi in
            found := { begins; ends; shadow_start; shadow_end } :: !found
      done);
  Array.of_list (List.rev !found)

let retrograde_periods ?(include_nutation = false) body start stop =
  collect_retrograde_periods None ~include_nutation body start stop

include Progressed_events

let progressed_aspect_times method_ birth query start stop =
  validate_query query;
  let (_, other), center = query_group query in
  project_aspect_levels method_ birth query.body other (aspect_levels center query.angle) start stop

let progressed_angle_aspects m birth policy axis ~latitude ~longitude ~natal ~angle start stop =
  if not (Float.is_finite natal && angle >= 0. && angle <= 180.) then invalid_arg "invalid natal aspect";
  let levels = aspect_levels (Angular_geometry.wrap natal) angle in
  axis_search ~touches:true m birth policy axis ~latitude ~longitude levels start stop
    (fun[@u] (p : progressed_hit) -> p.symbolic_tt)
    (fun[@u] target_ut symbolic_tt retrograde () -> { target_ut; symbolic_tt; retrograde })

include Event_intervals

type retrograde_phase = [ `pre_shadow | `retrograde | `post_shadow | `outside | `unknown ]

type retrograde_progress = {
  period : retrograde_period;
  phase : retrograde_phase;
  midpoint_tt : Time.tt; [@mel.as "midpointTT"]
  midpoint_ut : Time.ut; [@mel.as "midpointUT"]
  percent_done : float; [@mel.as "percentDone"]
}

let retrograde_progress p tt =
  let a = Time.jd_of_tt p.begins.jd and b = Time.jd_of_tt p.ends.jd and t = Time.jd_of_tt tt in
  if
    not
      (Float.is_finite t && Float.is_finite a && Float.is_finite b && a < b
     && p.begins.retrograde && not p.ends.retrograde)
  then invalid_arg "invalid retrograde station times";
  let validate limit = function
    | Some x when not (Float.is_finite (Time.jd_of_tt x) && limit x) ->
        invalid_arg "invalid retrograde shadow endpoint"
    | _ -> ()
  in
  validate (fun x -> x <= p.begins.jd) p.shadow_start;
  validate (fun x -> x >= p.ends.jd) p.shadow_end;
  let phase =
    if t < a then
      match p.shadow_start with
      | None -> `unknown
      | Some x -> if tt < x then `outside else `pre_shadow
    else if t <= b then `retrograde
    else
      match p.shadow_end with
      | None -> `unknown
      | Some x -> if tt > x then `outside else `post_shadow
  in
  let midpoint_tt = Time.tt_of_jd ((0.5 *. a) +. (0.5 *. b)) in
  let percent_done =
    if t <= a then 0.
    else if t >= b then 100.
    else
      let width = b -. a in
      if Float.is_finite width then 100. *. ((t -. a) /. width)
      else 100. *. (((0.5 *. t) -. (0.5 *. a)) /. ((0.5 *. b) -. (0.5 *. a)))
  in
  let midpoint_ut = Time.to_ut midpoint_tt in
  if not (Float.is_finite (Time.jd_of_ut midpoint_ut)) then
    invalid_arg "retrograde midpoint is outside UT conversion range";
  { period = p; phase; midpoint_tt; midpoint_ut; percent_done }

let retrograde_progress_at ?(include_nutation = false) ?start ?stop body tt =
  let t = Time.jd_of_tt tt in
  (* Align default windows to the station lattice so an epoch returned by a
     body lookup can itself be queried without changing the root bracket. *)
  let stride = station_stride body tt tt in
  let first =
    match start with
    | Some a -> a
    | None -> Time.tt_of_jd (stride *. floor ((t -. 1000.) /. stride))
  in
  let last =
    match stop with
    | Some b -> b
    | None -> Time.tt_of_jd (stride *. ceil ((t +. 1000.) /. stride))
  in
  check_interval (Time.jd_of_tt first) t;
  check_interval t (Time.jd_of_tt last);
  match body with
  | `Sun | `Moon -> None
  | _ ->
      let periods =
        collect_retrograde_periods (Some tt) ~include_nutation body first
          last
      in
      let inside p = p.begins.jd <= tt && tt <= p.ends.jd in
      let shadow p =
        (tt < p.begins.jd && Option.fold ~none:false ~some:(fun x -> x <= tt) p.shadow_start)
        || (p.ends.jd < tt && Option.fold ~none:false ~some:(fun x -> tt <= x) p.shadow_end)
      in
      let pick =
        match Array.find_opt inside periods with
        | Some _ as p -> p
        | None -> (
            match Array.find_opt shadow periods with
            | Some _ as p -> p
            | None -> Array.find_opt (fun p -> tt < p.begins.jd) periods)
      in
      Option.map (fun p -> retrograde_progress p tt) pick

include Horizon_events

include Approach_events
