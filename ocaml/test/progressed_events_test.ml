open Celestine

let ut = Time.ut_of_jd
let day = 86400.
let principal x = mod_float (x +. 540.) 360. -. 180.
let phase_angles = [| 0.; 90.; 180.; 270. |]

let check_ownership search at =
  let before = ut (Float.next_after (Time.jd_of_ut at) neg_infinity)
  and after = ut (Float.next_after (Time.jd_of_ut at) infinity) in
  assert (Array.length (search before at) = 0);
  assert (Array.length (search at after) = 1);
  assert (Array.length (search at at) = 0)

let () =
  List.iter
    (fun birth ->
      let b = ut birth in
      let natal = (Ephemeris.get_position `Moon (Time.to_tt b)).longitude in
      let query = Events.{ body = `Moon; target_point = Fixed natal; angle = 0.; orb = 0. } in
      let search = Events.progressed_aspect_times `Secondary b query in
      let hits = search (ut (birth +. 1.)) (ut (birth +. (86. *. 365.25))) in
      assert (Array.length hits = 3);
      Array.iter
        (fun (h : Events.progressed_hit) ->
          let p = (Progressions.positions `Secondary b h.target_ut [| `Moon |]).(0) in
          assert (abs_float (principal (p.longitude -. natal)) *. 3600. < 0.00006);
          check_ownership search h.target_ut)
        hits)
    [ 2438761.125; 2451545. ];
  let b = ut 2460275. in
  List.iter
    (fun (method_, rate) ->
      let target d = ut (Time.jd_of_ut b +. (d *. 365.25 /. rate)) in
      let ingresses = Events.progressed_ingresses method_ b `Mercury in
      let rows = ingresses (target (-1.)) (target 60.) in
      assert (Array.length rows > 0);
      Array.iter
        (fun (h : Events.progressed_ingress) ->
          let placement dt =
            (Progressions.positions method_ b
               (ut (Time.jd_of_ut h.target_ut +. (dt *. 365.25 /. rate /. day)))
               [| `Mercury |]).(0)
          in
          assert (Zodiac.sign (placement 1.).longitude = h.sign);
          assert (Zodiac.sign (placement (-1.)).longitude <> h.sign);
          check_ownership ingresses h.target_ut)
        rows;
      let phases = Events.progressed_lunar_phases method_ b in
      let rows = phases (target (-16.)) (target 18.) in
      if method_ = `SolarArc then assert (Array.length rows = 0)
      else (
        assert (Array.length rows >= 4);
        Array.iter
          (fun (h : Events.progressed_lunar_phase) ->
            assert (Array.mem h.angle phase_angles);
            assert (
              abs_float
                (principal
                   ((Progressions.lunar_phase method_ b h.target_ut).elongation -. h.angle))
              *. 3600.
              < 0.00006);
            check_ownership phases h.target_ut)
          rows))
    [ (`Secondary, 1.); (`Minor, 27.321582); (`Tertiary, 12.); (`SolarArc, 1.) ]

let () =
  let tt = Time.tt_of_jd in
  List.iter
    (fun body ->
      let find a b = Events.retrograde_periods body (tt a) (tt b) in
      let p = (find 2460250.125 2461100.125).(0) in
      let a = Time.jd_of_tt p.begins.jd and b = Time.jd_of_tt p.ends.jd in
      let after = Float.next_after b infinity in
      assert (Array.length (find a b) = 0);
      assert (Array.length (find (Float.next_after a infinity) after) = 0);
      let q = find a after in
      assert (Array.length q = 1 && q.(0).begins = p.begins && q.(0).ends = p.ends);
      match
        Events.retrograde_progress_at ~start:(tt a) ~stop:(tt after) body (tt ((a +. b) /. 2.))
      with
      | Some r -> assert (r.period = q.(0))
      | None -> assert false)
    [ `Mercury; `Saturn ]

let () =
  let birth = ut 2451545. and latitude = 78. and longitude = 18. in
  List.iter
    (fun policy ->
      let stop = ut (2451545. +. (365.25 *. if policy = `solar_arc then 85. else 1.05)) in
      List.iter
        (fun axis ->
          let search =
            Events.progressed_angle_ingresses `Secondary birth policy axis ~latitude ~longitude
          in
          let hits = search birth stop in
          assert (Array.length hits > 0);
          Array.iter (fun (h : Events.progressed_ingress) -> check_ownership search h.target_ut) hits;
          let natal = Houses.axis_at axis ~latitude ~longitude birth in
          let aspect = Events.progressed_angle_aspects `Minor birth policy axis ~latitude
            ~longitude ~natal ~angle:0. in
          check_ownership aspect birth)
        [`ascendant; `descendant; `midheaven; `imumCoeli])
    [`solar_arc; `symbolic_time]
