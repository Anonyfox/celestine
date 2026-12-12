type kind =
  | Conjunction
  | Sextile
  | Square
  | Trine
  | Opposition
  | Semi_sextile
  | Semi_square
  | Quintile
  | Sesquiquadrate
  | Biquintile
  | Quincunx
  | Septile
  | Novile
  | Decile

type definition = {
  kind : kind;
  name : string;
  angle : float;
  symbol : string;
  default_orb : float; [@mel.as "defaultOrb"]
}

let definition kind =
  let make name angle symbol default_orb = { kind; name; angle; symbol; default_orb } in
  match kind with
  | Conjunction -> make "conjunction" 0. {js|☌|js} 8.
  | Sextile -> make "sextile" 60. {js|⚹|js} 6.
  | Square -> make "square" 90. {js|□|js} 7.
  | Trine -> make "trine" 120. {js|△|js} 8.
  | Opposition -> make "opposition" 180. {js|☍|js} 8.
  | Semi_sextile -> make "semi-sextile" 30. {js|⚺|js} 2.
  | Semi_square -> make "semi-square" 45. {js|∠|js} 2.
  | Quintile -> make "quintile" 72. "Q" 2.
  | Sesquiquadrate -> make "sesquiquadrate" 135. {js|⚼|js} 2.
  | Biquintile -> make "biquintile" 144. "bQ" 2.
  | Quincunx -> make "quincunx" 150. {js|⚻|js} 3.
  | Septile -> make "septile" (360. /. 7.) "S" 1.
  | Novile -> make "novile" 40. "N" 1.
  | Decile -> make "decile" 36. "D" 1.

let major = [| Conjunction; Sextile; Square; Trine; Opposition |]

let catalogue () =
  Array.map definition
    (Array.append major
       [|
         Semi_sextile;
         Semi_square;
         Quintile;
         Sesquiquadrate;
         Biquintile;
         Quincunx;
         Septile;
         Novile;
         Decile;
       |])

type body = {
  name : string;
  longitude : float;
  speed : float option; [@mel.as "longitudeSpeed"]
}

type aspect = {
  body1 : string;
  body2 : string;
  kind : string; [@mel.as "type"]
  angle : float;
  separation : float;
  deviation : float;
  orb : float;
  strength : int;
  applying : bool option; [@mel.as "isApplying"]
  out_of_sign : bool; [@mel.as "isOutOfSign"]
  symbol : string;
}

type config = {
  rules : definition array;
  include_out_of_sign : bool;
  penalty : float;
  minimum : int;
  include_applying : bool;
}

let config ?(types = major) ?(orb = fun k -> (definition k).default_orb)
    ?(include_out_of_sign = true) ?(penalty = 0.) ?(minimum = 0) ?(include_applying = true) () =
  if not (penalty >= 0. && penalty <= 1. && minimum >= 0 && minimum <= 100) then
    invalid_arg "invalid aspect strength policy";
  let rules =
    Array.map
      (fun k ->
        let d = definition k and o = orb k in
        if not (Float.is_finite o && o >= 0.) then invalid_arg "invalid aspect orb";
        { d with default_orb = o })
      types
  in
  { rules; include_out_of_sign; penalty; minimum; include_applying }

let default = config ()

let prepared b =
  if not (Float.is_finite b.longitude) then invalid_arg "invalid aspect longitude";
  (match b.speed with
  | Some v when not (Float.is_finite v) -> invalid_arg "invalid aspect speed"
  | _ -> ());
  { b with longitude = Angular_geometry.principal b.longitude }

let orb_deviation sep angle = abs_float (sep -. angle)

let nearest cfg extra sep =
  let rec nearest i best dev =
    if i = Array.length cfg.rules then best
    else
      let d = cfg.rules.(i) in
      let v = orb_deviation sep d.angle in
      if v <= d.default_orb +. extra && v < dev then nearest (i + 1) i v
      else nearest (i + 1) best dev
  in
  nearest 0 (-1) infinity

type candidate = { rule : definition; deviation : float }

let matching cfg sep =
  if not (sep >= 0. && sep <= 180.) then invalid_arg "expected separation in [0,180]";
  let rec insert item = function
    | head :: tail when head.deviation <= item.deviation -> head :: insert item tail
    | rest -> item :: rest
  in
  let matches = ref [] in
  Array.iter
    (fun (rule : definition) ->
      let deviation = orb_deviation sep rule.angle in
      if deviation <= rule.default_orb then matches := insert { rule; deviation } !matches)
    cfg.rules;
  Array.of_list !matches

let pair cfg extra a b =
  let signed = Angular_geometry.difference_of_principals a.longitude b.longitude in
  let sep = abs_float signed in
  let i = nearest cfg extra sep in
  if i < 0 then None
  else
    let d = cfg.rules.(i) in
    let dev = abs_float (sep -. d.angle) and orb = d.default_orb +. extra in
    let signs =
      abs
        (Angular_geometry.sign_of_principal a.longitude
        - Angular_geometry.sign_of_principal b.longitude)
    in
    let signs = min signs (12 - signs) in
    let out =
      signs < int_of_float (floor (d.angle /. 30.))
      || signs > int_of_float (ceil (d.angle /. 30.))
    in
    if out && not cfg.include_out_of_sign then None
    else
      let round x = int_of_float (floor (x +. 0.5)) in
      let strength = if dev = 0. then 100 else round (100. *. (1. -. (dev /. orb))) in
      let strength =
        if out && cfg.penalty <> 0. then round (float strength *. (1. -. cfg.penalty))
        else strength
      in
      if strength < cfg.minimum then None
      else
        let applying =
          match (a.speed, b.speed) with
          | Some va, Some vb when cfg.include_applying ->
              let velocity = vb -. va in
              Some
                (if sep = 0. || sep = 180. then dev <> 0. && velocity <> 0.
                 else
                   let rate = if signed < 0. then -.velocity else velocity in
                   (sep < d.angle && rate > 0.) || (sep > d.angle && rate < 0.))
          | _ -> None
        in
        Some
          {
            body1 = a.name;
            body2 = b.name;
            kind = d.name;
            angle = d.angle;
            separation = sep;
            deviation = dev;
            orb;
            strength;
            applying;
            out_of_sign = out;
            symbol = d.symbol;
          }

let detect cfg a b = pair cfg 0. (prepared a) (prepared b)

let collect cfg left right within bonus =
  (* Strength is an integer from zero through 100. Stable buckets avoid
    comparison sorting and preserve encounter order for equal strengths. *)
  let bins = Array.make 101 [] and count = ref 0 and sample = ref None in
  for i = 0 to Array.length left - 1 do
    for j = if within then i + 1 else 0 to Array.length right - 1 do
      match pair cfg (bonus i j) left.(i) right.(j) with
      | None -> ()
      | Some a ->
          bins.(a.strength) <- a :: bins.(a.strength);
          incr count;
          sample := Some a
    done
  done;
  match !sample with
  | None -> [||]
  | Some a ->
      let result = Array.make !count a and pos = ref !count in
      Array.iter
        (List.iter (fun hit ->
             decr pos;
             result.(!pos) <- hit))
        bins;
      result

let within cfg bodies =
  let bs = Array.map prepared bodies in
  collect cfg bs bs true (fun _ _ -> 0.)

let between cfg left right =
  collect cfg (Array.map prepared left) (Array.map prepared right) false (fun _ _ -> 0.)

let between_with_bonus cfg left right bonus =
  collect cfg (Array.map prepared left) (Array.map prepared right) false bonus
