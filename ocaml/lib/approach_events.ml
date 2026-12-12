type approach = { jd : Time.tt; jd_ut : Time.ut; [@mel.as "jdUT"] separation : float }

type contact_kind =
  [ `externalIngress
  | `internalIngress
  | `closest
  | `internalEgress
  | `externalEgress
  | `externalGraze
  | `internalGraze ]

type occultation = {
  kind : contact_kind;
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  separation : float;
  altitude : float;
}

(* Anchor the grid to TT midnight/noon, independently of the caller's window.
   Neighbouring searches then refine a boundary event from identical samples. *)
let minima limits f step lo hi visit =
  Event_search.grid_segments limits (lo -. step) (hi +. step) step (fun lower upper ->
      let previous = ref lower and middle = ref lower and previous_value = ref (f lower) in
      let middle_value = ref !previous_value in
      let sample next value =
        if !middle > !previous && !middle_value <= !previous_value && !middle_value < value then
          visit lower upper !previous !middle next !middle_value;
        previous := !middle;
        previous_value := !middle_value;
        middle := next;
        middle_value := value
      in
      let rec scan x fx y fy before =
        if x < y then (
          let z = Event_search.next_grid y step upper in
          let fz = if z = y then fy else f z in
          let d = fy -. fx and after = fz -. fy in
          (* Same-direction chords can conceal a short minimum/maximum pair.
             Subdivide when the estimated curvature could cancel the chord. *)
          if before *. after > 0. && abs_float d <= abs_float (before -. (2. *. d) +. after)
          then
            for i = 1 to 15 do
              let t = x +. ((y -. x) *. (float i /. 16.)) in
              sample t (f t)
            done;
          sample y fy;
          scan y fy z fz d)
      in
      let y = Event_search.next_grid lower step upper in
      scan lower !middle_value y (f y) 0.)

(* Squared angular distance is smooth even at coincidence. A symmetric
   stencil gives a stable minimum time on very flat planetary encounters,
   where last-bit differences in the ephemeris can move a value-only minimum. *)
let closest f a m b v =
  let t, d = Event_search.extremum f 1. a m b v in
  let h = min 0x1p-12 (min (t -. a) (b -. t)) in
  let l = f (t -. h) and r = f (t +. h) in
  let left = (l -. d) *. (l +. d) and right = (r -. d) *. (r +. d) in
  let shift = 0.5 *. h *. (left -. right) /. (left +. right) in
  if left +. right > 0. && abs_float shift < h then
    let x = t +. shift in
    (x, f x)
  else (t, d)

let closest_approaches ?observer first second start stop =
  let lo = Time.jd_of_tt start and hi = Time.jd_of_tt stop in
  Event_search.check_interval lo hi;
  if first = second then invalid_arg "closest approach requires distinct bodies";
  let pair = Ephemeris.pair_geometry ?observer first second in
  let f t = (pair (Time.tt_of_jd t)).separation in
  let found = ref [] in
  let lunar = first = `Moon || second = `Moon in
  let step =
    if Option.is_none observer && lunar then 1.
    else if lunar || Option.is_none observer then 0.25
    else 1. /. 32.
  in
  minima (Event_search.boundaries first (Some second)) f step lo hi (fun _ _ a m b v ->
      let t, separation = closest f a m b v in
      if t >= lo && t < hi then
        let jd = Time.tt_of_jd t in
        found := { jd; jd_ut = Time.to_ut jd; separation } :: !found);
  Array.of_list (List.rev !found)

let lunar_occultations body observer start stop =
  let lo = Time.jd_of_tt start and hi = Time.jd_of_tt stop in
  Event_search.check_interval lo hi;
  if body = `Moon then invalid_arg "the Moon cannot occult itself";
  let pair = Ephemeris.pair_geometry ~observer `Moon body in
  let geometry t = pair (Time.tt_of_jd t) in
  let distance t = (geometry t).separation in
  let residual internal t =
    let p = geometry t in
    let moon = Ephemeris.disk_radius `Moon p.first_distance
    and target = Ephemeris.disk_radius body p.second_distance in
    p.separation -. if internal then abs_float (moon -. target) else moon +. target
  in
  let found = ref [] in
  let emit kind t =
    if t >= lo && t < hi then
      let jd = Time.tt_of_jd t and p = geometry t in
      if p.first_distance < p.second_distance then
        let altitude = (Ephemeris.observe body jd observer).altitude in
        found :=
          { kind; jd; jd_ut = Time.to_ut jd; separation = p.separation; altitude } :: !found
  in
  let contacts lower upper f ingress graze egress a m b =
    let x, gap = Event_search.extremum f 1. a m b (f m) in
    if abs_float gap <= 1e-10 then (
      emit graze x;
      false)
    else if gap > 0. then false
    else (
      Option.iter (emit ingress) (Event_search.contact_root f x gap lower);
      Option.iter (emit egress) (Event_search.contact_root f x gap upper);
      true)
  in
  (* The Moon moves several degrees per day even allowing for diurnal parallax.
     A one-day halo includes the minimum of a contact straddling a window edge. *)
  minima (Ephemeris.model_boundaries body) distance 0.25 (lo -. 1.) (hi +. 1.)
    (fun lower upper a m b v ->
      (* Allow for lunar motion and diurnal parallax across a six-hour cell. *)
      if v < 8. then
        let x, _ = closest distance a m b v in
        if
          contacts lower upper (residual false) `externalIngress `externalGraze `externalEgress
            a x b
        then (
          if residual false x <= 0. then emit `closest x;
          ignore
            (contacts lower upper (residual true) `internalIngress `internalGraze
               `internalEgress a x b)));
  let result = Array.of_list !found in
  Array.sort (fun a b -> compare a.jd b.jd) result;
  result
