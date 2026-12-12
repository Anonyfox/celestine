type 'kind horizon_event = { jd : Time.tt; jd_ut : Time.ut; [@mel.as "jdUT"] kind : 'kind }

type altitude_report = {
  events : [ `rise | `set | `touch ] horizon_event array;
  initial : [ `above | `below | `on ];
}

let event t kind =
  let jd = Time.tt_of_jd t in
  { jd; jd_ut = Time.to_ut jd; kind }

let finite value =
  if not (Float.is_finite value) then invalid_arg "undefined horizontal position";
  value

let altitude_crossings body observer start stop horizon =
  let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
  Event_search.check_interval a b;
  let sample = Ephemeris.altitude_residual_at body observer horizon in
  let residual t = finite (sample (Time.tt_of_jd t)) in
  let first = residual a in
  let initial = ref (if first = 0. then `on else if first > 0. then `above else `below) in
  let found = ref [] in
  let emit t kind =
    if t = a then initial := `on;
    if t >= a && t < b then found := event t kind :: !found
  in
  let arc x fx y fy =
    if x < y && y >= a && x <= b then
      let kind = if fy > fx then `rise else `set in
      if fx = 0. && fy <> 0. then emit x kind
      else if fx *. fy < 0. then emit (Event_search.station_root residual x y fx fy) kind
  in
  (* Only at a resolved local extremum, absorb at most a few ulps of the
     horizontal projection. A sign-changing crossing never uses this tolerance. *)
  let resolution = 1e-12 in
  let step = 0.125 in
  Event_search.grid_segments (Ephemeris.model_boundaries body) a b step (fun lo hi ->
      (* A centred rate distinguishes a genuinely monotonic altitude from a
         short polar reversal hidden between two same-direction grid chords.
         Clamp the stencil at a model boundary. Rates bracket turns only:
         every crossing and extremum below uses the actual altitude. *)
      let rate t =
        let l = max lo (t -. 0x1p-15) and r = min hi (t +. 0x1p-15) in
        if l = r then 0. else (residual r -. residual l) /. (r -. l)
      in
      let middle x y = x +. (0.5 *. (y -. x)) in
      let one_turn x fx y fy (dx : float) (dy : float) =
        let dir = if dx < dy then 1. else -1. in
        if fx *. fy < 0. || max (dir *. fx) (dir *. fy) < -.resolution then arc x fx y fy
        else
          let m = middle x y in
          let t, v = Event_search.extremum residual dir x m y (residual m) in
          if abs_float v <= resolution then emit t `touch
          else (
            arc x fx t v;
            arc t v y fy)
      in
      let cell x fx dx y fy dy =
        if dx < 0. <> (dy < 0.) then one_turn x fx y fy dx dy
        else
          let m = middle x y in
          let dm = rate m and dir = if dx < 0. then -1. else 1. in
          let split t dt =
            let v = residual t in
            one_turn x fx t v dx dt;
            one_turn t v y fy dt dy
          in
          if dm *. dir < 0. then split m dm
          else if
            min (min (abs_float dx) (abs_float dm)) (abs_float dy)
            <= 2. *. abs_float (dx -. (2. *. dm) +. dy)
          then
            (* Close to a flat shoulder the altitude rate itself can cross
               zero twice. Locate its minimum magnitude before deciding that
               this cell is monotonic. The central second difference estimates
               its curvature, including a turning point close to either edge. *)
            let t, dt = Event_search.extremum rate dir x m y dm in
            if dt *. dir < 0. && t > x && t < y then split t dt else arc x fx y fy
          else arc x fx y fy
      in
      let turn l fl x fx r fr =
        if l = x || x = r then None
        else if fx <= fl && fx < fr && fx >= -.resolution then
          Some (Event_search.extremum residual 1. l x r fx)
        else if fx >= fl && fx > fr && fx <= resolution then
          Some (Event_search.extremum residual (-1.) l x r fx)
        else None
      in
      let arcs x fx y fy first second =
        let last = ref x and value = ref fx and contact = ref false in
        let split = function
          | Some (t, v) when t >= x && t < y ->
              if abs_float v <= resolution then (
                emit t `touch;
                contact := true;
                value := 0.)
              else (
                if not !contact then arc !last !value t v;
                contact := false;
                value := v);
              last := t
          | _ -> ()
        in
        split first;
        split second;
        if not !contact then arc !last !value y fy
      in
      let rec loop l fl x fx y fy left_turn =
        if x < y then (
          let z = Event_search.next_grid y step hi in
          let fz = if z = y then fy else residual z in
          let right_turn = turn x fx y fy z fz in
          if x <= b && y >= a then (
            let d = fy -. fx and before = fx -. fl and after = fz -. fy in
            (* The ordinary diurnal arc has a single turn per half rotation.
               Around a nearly stationary inflection, both neighbouring chords
               can still point the same way while the rate reverses twice.
               Test that cell's actual rate if its curvature can cancel its
               chord. A component boundary uses the same one-sided fallback. *)
            if
              (x = l && x >= a)
              || (y = z && y <= b)
              || before *. after >= 0.
                 && abs_float d <= 0.75 *. abs_float (before -. (2. *. d) +. after)
                 && min (abs_float fx) (abs_float fy)
                    <= 2. *. max (abs_float d) (max (abs_float before) (abs_float after))
            then cell x fx (rate x) y fy (rate y)
            else arcs x fx y fy left_turn right_turn;
            if y = hi && fy = 0. && fx <> 0. then emit y (if fx < 0. then `rise else `set));
          loop x fx y fy z fz right_turn)
      in
      let y = Event_search.next_grid lo step hi and fl = residual lo in
      loop lo fl lo fl y (residual y) None);
  { events = Array.of_list (List.rev !found); initial = !initial }

let meridian_passages body observer start stop =
  let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
  let at = Ephemeris.hour_angle_at body observer in
  let angle t = finite (at (Time.tt_of_jd t)) in
  let found = ref [] in
  let step = 0.25 in
  Event_search.grid_segments (Ephemeris.model_boundaries body) a b step (fun lo hi ->
      let rec loop x h =
        if x < hi then (
          let y = Event_search.next_grid x step hi in
          let k = angle y in
          (if y >= a && x < b then
             (* Unwrap within this quarter-day cell before selecting the next
                multiple of 180°. Choosing the closest level to the left sample
                would miss a passage when a cell advances just over 90°. *)
             let advance = Angular_geometry.principal (k -. h) in
             let level =
               180. *. if advance >= 0. then ceil (h /. 180.) else floor (h /. 180.)
             in
             let error value = Angular_geometry.principal (value -. level) in
             let u = h -. level and v = h -. level +. advance in
             if u = 0. || u *. v < 0. then
               let t =
                 if u = 0. then x
                 else Event_search.station_root (fun t -> error (angle t)) x y u v
               in
               if a <= t && t < b then
                 found := event t (if level = 0. then `upper else `lower) :: !found);
          if y = hi && a <= y && y < b && (k = 0. || abs_float k = 180.) then
            found := event y (if k = 0. then `upper else `lower) :: !found;
          loop y k)
      in
      loop lo (angle lo));
  Array.of_list (List.rev !found)
