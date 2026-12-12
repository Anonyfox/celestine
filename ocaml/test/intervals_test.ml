open Celestine

let tt = Time.tt_of_jd

let throws f =
  try
    ignore (f ());
    false
  with Invalid_argument _ -> true

let () =
  let zones path =
    Celestine_zoneinfo.of_tzif (In_channel.with_open_bin path In_channel.input_all)
  in
  let berlin = zones "zoneinfo/Europe/Berlin" and apia = zones "zoneinfo/Pacific/Apia" in
  let day offset_at year month day = Time.local_day_to_ut ~offset_at ~year ~month ~day in
  assert ((day berlin 2026 3 29).hours = 23. && (day berlin 2026 10 25).hours = 25.);
  assert (throws (fun () -> day apia 2011 12 30));
  assert (throws (fun () -> day (fun _ -> nan) 2000 1 1));
  assert (throws (fun () -> (Celestine_zoneinfo.of_tzif "invalid") 0.));
  let r = (Events.signs_during ~bodies:[| `Mercury |] (tt 2460275.) (tt 2460310.)).(0) in
  assert (Array.map (fun (s : Events.sign_span) -> s.sign) r.spans = [| 8; 9; 8 |]);
  let v = Events.void_of_course_moon (tt 2460035.5) (tt 2460125.5) in
  assert (Array.length v = 39);
  let p = v.(0) in
  let t = tt ((Time.jd_of_tt p.start +. Time.jd_of_tt p.finish) *. 0.5) in
  let q = (Events.void_of_course_moon t t).(0) in
  assert (abs_float (Time.jd_of_tt p.start -. Time.jd_of_tt q.start) < 1e-8)
