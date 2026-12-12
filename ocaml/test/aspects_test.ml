open Celestine
open Aspects

let lines file f =
  In_channel.with_open_text file (fun ch ->
      try
        while true do
          f (input_line ch)
        done
      with End_of_file -> ())

let body i longitude speed = { name = string_of_int i; longitude; speed }
let all = config ~types:(Array.map (fun (d : definition) -> d.kind) (catalogue ())) ()

let () =
  lines "aspects/pairs.tsv" (fun line ->
      if line.[0] <> '#' then
        Scanf.sscanf line "%f %f %f %f %s %f %d %B" (fun a b va vb kind dev strength app ->
            let x = Option.get (detect default (body 0 a (Some va)) (body 1 b (Some vb))) in
            assert (
              x.kind = kind && x.deviation = dev && x.strength = strength
              && x.applying = Some app)));
  lines "aspects/geometry.tsv" (fun line ->
      match String.split_on_char '\t' line with
      | [ kind; coords ] ->
          let bs =
            Array.of_list (String.split_on_char ' ' coords)
            |> Array.mapi (fun i s -> body i (float_of_string s) None)
          in
          let aspects = within all bs in
          let ps = patterns aspects in
          assert (
            Array.exists
              (fun p ->
                p.pattern_type = kind
                && Array.length p.bodies = Array.length bs
                && Array.for_all (fun e -> Array.exists (( == ) e) aspects) p.aspects)
              ps)
      | _ -> assert false);
  let ut = Time.ut_of_jd 2451545. in
  let tt = Time.to_tt ut in
  let c = Chart.snapshot ~latitude:37. ~longitude:10. ut in
  assert (Array.length (Chart.aspects default c) > 0);
  let p = Ephemeris.get_position `Sun tt in
  let natal =
    Chart.{ name = "latitude-independent point"; longitude = p.longitude; role = `angle }
  in
  let a = (Chart.aspects_at [| `Sun |] [| natal |] tt).(0) in
  assert (a.deviation = 0. && a.orb = 5.);
  let bodies = [| `Sun; `Moon; `Mars |] in
  let cfg = config ~types:[| Conjunction |] ~orb:(fun _ -> 180.) () in
  let hits = Progressions.aspects_at ~config:cfg ~within:true `SolarArc ut ut bodies in
  assert (Array.length hits = 3 && Array.for_all (fun a -> a.applying = Some false) hits)
