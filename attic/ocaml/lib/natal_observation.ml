(* Transit houses refer to the supplied (typically natal) cusps. Use the same
   centered position as chart snapshots, even at a cusp within one ULP. *)
let body_house houses body tt =
  Houses.house_of houses (Ephemeris.get_position body tt).longitude

let house_change houses ~previous ~current =
  let before = Houses.house_of houses previous and after = Houses.house_of houses current in
  if before = after then None else Some (before, after)

let base_orb : Aspects.kind -> float = function
  | Conjunction | Opposition -> 3.
  | Square | Trine -> 2.
  | Sextile -> 1.5
  | Semi_sextile | Semi_square | Sesquiquadrate | Quincunx -> 1.
  | _ -> 0.5

let default_aspects = Aspects.config ~orb:base_orb ()

type natal_point = {
  name : string;
  longitude : float;
  role : [ `angle | `luminary | `ordinary ];
}

let match_positions config bodies positions natal =
  let moving =
    Array.mapi
      (fun i b ->
        let p : Ephemeris.position = positions.(i) in
        Aspects.
          {
            name = Ephemeris.body_name b;
            longitude = p.longitude;
            speed = Some p.longitude_speed;
          })
      bodies
  in
  let fixed =
    Array.map
      (fun (p : natal_point) ->
        Aspects.{ name = p.name; longitude = p.longitude; speed = Some 0. })
      natal
  in
  let bonus =
    Array.map
      (function
        | `Sun | `Moon -> 1.
        | `Jupiter | `Saturn | `Uranus | `Neptune | `Pluto | `Chiron -> 0.5
        | _ -> 0.)
      bodies
  in
  Aspects.between_with_bonus config moving fixed (fun i j ->
      bonus.(i) +. match natal.(j).role with `angle | `luminary -> 1. | _ -> 0.)

let aspects_at ?(config = default_aspects) bodies natal tt =
  match_positions config bodies (Ephemeris.get_all_positions bodies tt) natal

type transit_placement = { body : Ephemeris.body; position : Ephemeris.position; house : int }

type transits = {
  tt : Time.tt;
  moving : transit_placement array;
  aspects : Aspects.aspect array;
}

let default_bodies =
  [| `Sun; `Mercury; `Venus; `Mars; `Jupiter; `Saturn; `Uranus; `Neptune; `Pluto |]

let observe_transits ?(bodies = default_bodies) ?(config = default_aspects) division natal tt =
  if not (Float.is_finite (Time.jd_of_tt tt)) then invalid_arg "expected finite transit TT";
  Array.iteri
    (fun i body ->
      for j = 0 to i - 1 do
        if bodies.(j) = body then invalid_arg "duplicate transiting body"
      done)
    bodies;
  let positions = Ephemeris.get_all_positions bodies tt in
  let moving =
    Array.mapi
      (fun i (position : Ephemeris.position) ->
        { body = bodies.(i); position; house = Houses.house_of division position.longitude })
      positions
  in
  { tt; moving; aspects = match_positions config bodies positions natal }

type named_longitude = { name : string; longitude : float }

let chart_targets (planets : named_longitude array) (nodes : named_longitude array) asc mc =
  let np = Array.length planets and nn = Array.length nodes in
  Array.init
    (np + nn + 2)
    (fun i ->
      if i < np + nn then
        let p = if i < np then planets.(i) else nodes.(i - np) in
        let role = match p.name with "Sun" | "Moon" -> `luminary | _ -> `ordinary in
        { name = p.name; longitude = p.longitude; role }
      else if i = np + nn then { name = "ASC"; longitude = asc; role = `angle }
      else { name = "MC"; longitude = mc; role = `angle })
