let parse_body body =
  match body with
  | "Sun" -> `Sun
  | "Moon" -> `Moon
  | "Mercury" -> `Mercury
  | "Venus" -> `Venus
  | "Mars" -> `Mars
  | "Jupiter" -> `Jupiter
  | "Saturn" -> `Saturn
  | "Uranus" -> `Uranus
  | "Neptune" -> `Neptune
  | "Pluto" -> `Pluto
  | "Chiron" -> `Chiron
  | "Ceres" -> `Ceres
  | "Pallas" -> `Pallas
  | "Juno" -> `Juno
  | "Vesta" -> `Vesta
  | "NorthNode" -> `NorthNode
  | "SouthNode" -> `SouthNode
  | "TrueNorthNode" -> `TrueNorthNode
  | "TrueSouthNode" -> `TrueSouthNode
  | "Lilith" -> `Lilith
  | "TrueLilith" -> `TrueLilith
  | _ -> invalid_arg body

let () =
  In_channel.input_lines stdin
  |> List.iter (fun line ->
      match String.split_on_char ' ' line with
      | [ "equatorial"; lon; lat; eps; radius ] ->
          let open Celestine in
          let p : Position.t = { longitude = float_of_string lon; latitude = float_of_string lat;
            distance = float_of_string radius; longitude_speed = 0.; is_retrograde = false } in
          let v = Frames.equatorial (float_of_string eps) p in
          Printf.printf "%.17g %.17g %.17g\n" v.x v.y v.z
      | [ "cross"; body; target; first; last; nutation ] ->
          let open Celestine in
          let tt x = Time.tt_of_jd (float_of_string x) in
          Events.crossings ~include_nutation:(bool_of_string nutation) (parse_body body)
            [| float_of_string target |] (tt first) (tt last)
          |> Array.iter (fun (e : Events.event) ->
              Printf.printf "%.17g " (Time.jd_of_tt e.jd));
          print_newline ()
      | [ "pair"; op; first; second; lat; lon; start; stop ] ->
          let open Celestine in
          let first = parse_body first and second = parse_body second in
          let observer = if lat = "-" then None else
            Some Ephemeris.Frames.{ latitude = float_of_string lat; longitude = float_of_string lon; elevation = 0. } in
          let tt s = Time.tt_of_jd (float_of_string s) in
          let start = tt start and stop = tt stop in
          let print kind jd ut sep altitude =
            Printf.printf "%s %.17g %.17g %.17g %.17g\n" kind (Time.jd_of_tt jd) (Time.jd_of_ut ut) sep altitude in
          if op = "closest" then
            Events.closest_approaches ?observer first second start stop
            |> Array.iter (fun (e : Events.approach) -> print "closest" e.jd e.jd_ut e.separation 0.)
          else
            Events.lunar_occultations second (Option.get observer) start stop
            |> Array.iter (fun (e : Events.occultation) ->
                let kind = match e.kind with
                | `closest -> "closest" | `externalIngress -> "externalIngress"
                | `externalEgress -> "externalEgress" | `internalIngress -> "internalIngress"
                | `internalEgress -> "internalEgress" | `internalGraze -> "internalGraze"
                | `externalGraze -> "externalGraze" in
                print kind e.jd e.jd_ut e.separation e.altitude)
      | [ "horizon"; op; body; lat; lon; height; first; last; threshold ] ->
          let open Celestine in
          let observer : Ephemeris.Frames.observer =
            {
              latitude = float_of_string lat;
              longitude = float_of_string lon;
              elevation = float_of_string height;
            }
          in
          let body = parse_body body and tt x = Time.tt_of_jd (float_of_string x) in
          let first = tt first and last = tt last in
          let pos = Ephemeris.observe body first observer in
          Printf.printf "%.17g %.17g " pos.altitude pos.hour_angle;
          let print kind (e : _ Events.horizon_event) =
            Printf.printf " %s %.17g %.17g" (kind e.kind) (Time.jd_of_tt e.jd)
              (Time.jd_of_ut e.jd_ut)
          in
          (match op with
          | "meridian" ->
              print_string "-";
              Events.meridian_passages body observer first last
              |> Array.iter (print (function `upper -> "upper" | `lower -> "lower"))
          | "altitude" ->
              let h : Ephemeris.horizon =
                match threshold with
                | "sunrise" -> `Sunrise
                | "moonrise" -> `Moonrise
                | "civil" -> `Civil
                | "nautical" -> `Nautical
                | "astronomical" -> `Astronomical
                | x -> `Altitude (float_of_string x)
              in
              let result = Events.altitude_crossings body observer first last h in
              print_string
                (match result.initial with
                | `above -> "above"
                | `below -> "below"
                | `on -> "on");
              Array.iter
                (print (function `rise -> "rise" | `set -> "set" | `touch -> "touch"))
                result.events
          | _ -> invalid_arg op);
          print_newline ()
      | [ "eclipses"; first; last ] ->
          let tt x = Celestine.Time.tt_of_jd (float_of_string x) in
          Celestine.Eclipse.find (tt first) (tt last)
          |> Array.iter (fun (e : Celestine.Eclipse.event) ->
              Printf.printf "%.17g %s %s %.17g %.17g\n" (Celestine.Time.jd_of_tt e.jd)
                (if e.kind = `Solar then "solar" else "lunar")
                e.classification e.gamma e.magnitude)
      | [ "aspect"; body; target; angle; first; last; nutation ] ->
          let open Celestine in
          let tt x = Time.tt_of_jd (float_of_string x) in
          let target_point =
            match float_of_string_opt target with
            | Some x -> Events.Fixed x
            | None -> Events.Body (parse_body target)
          in
          let query =
            Events.
              { body = parse_body body; target_point; angle = float_of_string angle; orb = 0. }
          in
          Events.aspect_times ~include_nutation:(bool_of_string nutation) query (tt first)
            (tt last)
          |> Array.map (fun (x : Events.event) -> Printf.sprintf "%.17g" (Time.jd_of_tt x.jd))
          |> Array.to_list |> String.concat " " |> print_endline
      | [ "orbit"; jd ] ->
          let tt = Celestine.Time.tt_of_jd (float_of_string jd) in
          let e = Celestine.Ephemeris.Lunar_orbit.elements tt in
          Printf.printf "%.17g %.17g\n" e.ascending_node e.apogee
      | [ body; jd; speed; nutation ] ->
          let open Celestine.Ephemeris in
          let speed = bool_of_string speed and nutation = bool_of_string nutation in
          let tt = Celestine.Time.tt_of_jd (float_of_string jd) in
          let p =
            let body = parse_body body in
            get_position ~include_speed:speed ~include_nutation:nutation body tt
          in
          Printf.printf "%.17g %.17g %.17g %.17g %b\n" p.longitude p.latitude p.distance
            p.longitude_speed p.is_retrograde
      | _ -> invalid_arg line)
