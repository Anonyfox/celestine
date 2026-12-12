open Celestine

let tt = Time.tt_of_jd
let query = Events.{ body = `Mercury; target_point = Fixed 24.; angle = 0.; orb = 1. }

let () =
  let start = tt 2460380. and stop = tt 2460450. in
  let hits = Events.aspect_times query start stop in
  assert (Array.map (fun (e : Events.event) -> e.retrograde) hits = [| false; true; false |]);
  let split = hits.(1).jd in
  assert (Array.length (Events.aspect_times query start split) = 1);
  assert (Array.length (Events.aspect_times query split stop) = 2);
  let queries =
    [|
      query; { query with orb = 9. }; { query with target_point = Body `Saturn; angle = 60. };
    |]
  in
  let ps = Events.aspect_passes queries start stop in
  let counts i =
    Array.to_list ps
    |> List.filter_map (fun (p : Events.pass) ->
        if p.query_index = i then Some (Array.length p.exact) else None)
  in
  assert (counts 0 = [ 1; 1; 1 ] && counts 1 = [ 3 ]);
  let periods = Events.retrograde_periods `Mercury start stop in
  assert (
    Array.length periods = 1
    && periods.(0).shadow_start <> None
    && periods.(0).shadow_end <> None)

let () =
  let a = tt 2460380. and b = tt 2460450. in
  let p = (Events.retrograde_periods `Mercury a b).(0) in
  let mid = tt ((Time.jd_of_tt p.begins.jd +. Time.jd_of_tt p.ends.jd) /. 2.) in
  let progress = Events.retrograde_progress p in
  let h = progress mid in
  assert (h.phase = `retrograde && abs_float (h.percent_done -. 50.) < 1e-8);
  assert (h.midpoint_tt = mid && h.midpoint_ut = Time.to_ut mid);
  assert ((progress p.begins.jd).percent_done = 0. && (progress p.ends.jd).percent_done = 100.);
  assert ((progress (Option.get p.shadow_start)).phase = `pre_shadow);
  assert ((progress (Option.get p.shadow_end)).phase = `post_shadow);
  assert (Some h = Events.retrograde_progress_at ~start:a ~stop:b `Mercury mid);
  assert (Events.retrograde_progress_at `Sun mid = None);
  let clipped = { p with shadow_start = None; shadow_end = None } in
  assert ((Events.retrograde_progress clipped a).phase = `unknown);
  assert ((Events.retrograde_progress clipped b).phase = `unknown)

(* Set the equal-house cusp at the station longitude using zero obliquity
   and latitude. A tangent is an exact conjunction, but never a house ingress. *)
let () =
  let p = (Events.retrograde_periods `Mercury (tt 2460380.) (tt 2460450.)).(0) in
  Array.iter
    (fun (station : Events.event) ->
      let t = Time.jd_of_tt station.jd and longitude = station.target in
      let a = tt (t -. 1.) and b = tt (t +. 1.) in
      let hits longitude =
        Events.aspect_times { query with target_point = Fixed longitude; orb = 0. }
      in
      let h = hits longitude a b in
      assert (Array.length h = 1 && h.(0).jd = station.jd && not h.(0).retrograde);
      let previous = tt (Float.pred t) and next = tt (Float.succ t) in
      assert (hits longitude a station.jd = [||]);
      assert (hits longitude station.jd next = h);
      assert (hits longitude next b = [||]);
      assert (hits longitude previous station.jd = [||]);
      let direction = if station.retrograde then -1. else 1. in
      let inside = longitude +. (direction *. 1e-8)
      and outside = longitude -. (direction *. 1e-8) in
      let reached = hits inside a b in
      assert (Array.length reached = 2 && reached.(0).retrograde <> reached.(1).retrograde);
      assert (hits outside a b = [||]);
      let ingresses cusp =
        let f = Houses.frame ~armc:(cusp -. 90.) ~latitude:0. ~obliquity:0. in
        Events.house_ingresses (Houses.divide f `equal) `Mercury a b
      in
      assert (ingresses longitude = [||] && ingresses outside = [||]);
      assert (Array.length (ingresses inside) = 2))
    [| p.begins; p.ends |]

(* Invert 400 consecutive revolutions. The angular residual checks the
   inverse against the public forward calculation, independent of ΔT. *)
let () =
  let levels = Array.init 12 (fun i -> float i *. 30.) in
  let events = Events.crossings `Sun levels (tt 2378497.) (tt 2524594.) in
  assert (Array.length events = 4800);
  Array.iteri
    (fun i (e : Events.event) ->
      assert ((not e.retrograde) && e.target = levels.((i + 10) mod 12));
      let p = Ephemeris.get_sun_position e.jd in
      let d = abs_float (p.longitude -. e.target) in
      assert (min d (360. -. d) < 3e-10);
      if i mod 97 = 0 then
        let hits = Events.crossings `Sun [| e.target |] e.jd e.jd in
        assert (Array.length hits = 1 && hits.(0).jd = e.jd))
    events
