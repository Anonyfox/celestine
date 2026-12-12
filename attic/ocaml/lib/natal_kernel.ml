type lots = { fortune : float; spirit : float }

let lots ~ascendant ~sun ~moon ~day =
  let offset = if day then moon -. sun else sun -. moon in
  {
    fortune = Angular_geometry.wrap (ascendant +. offset);
    spirit = Angular_geometry.wrap (ascendant -. offset);
  }

type birth = { calendar : Time.calendar; timezone : float; latitude : float; longitude : float }
type mode = [ `mean | `true_ | `both | `off ]

type options = {
  system : Houses.system;
  chiron : bool;
  asteroids : bool;
  nodes : mode;
  lilith : mode;
  lots : bool;
  patterns : bool;
  aspects : Aspects.config;
}

let defaults =
  {
    system = `placidus;
    chiron = true;
    asteroids = true;
    nodes = `true_;
    lilith = `mean;
    lots = true;
    patterns = true;
    aspects = Aspects.default;
  }

let invalid_field b =
  let c = b.calendar in
  if c.year < -4000 || c.year > 4000 then Some "year"
  else if c.month < 1 || c.month > 12 then Some "month"
  else if not (Time.is_valid_date c.year c.month c.day) then Some "day"
  else if not (Time.is_valid_time c.hour 0. 0.) then Some "hour"
  else if (not (Time.is_valid_time 0. c.minute 0.)) || Float.floor c.minute <> c.minute then
    Some "minute"
  else if not (Time.is_valid_time 0. 0. c.second) then Some "second"
  else if not (b.timezone >= -12. && b.timezone <= 14.) then Some "timezone"
  else if not (abs_float b.latitude < 90.) then Some "latitude"
  else if not (abs_float b.longitude <= 180.) then Some "longitude"
  else None

let julian_date b =
  match invalid_field b with
  | Some field -> invalid_arg ("Invalid natal " ^ field)
  | None -> Time.to_julian_date ~timezone:b.timezone b.calendar

let available_systems ?(tt = Time.tt_of_jd Time.Constants.j2000_epoch) latitude =
  let frame = Houses.frame ~armc:0. ~latitude ~obliquity:(Frames.mean_obliquity tt) in
  Array.of_list
    (Array.fold_right
       (fun (d : Houses.division) acc ->
         if d.requested = d.system then d.system :: acc else acc)
       (Houses.all frame) [])

type placement = { zodiac : Zodiac.position; house : int }

type planet = {
  body : Ephemeris.body;
  name : string;
  place : placement;
  position : Ephemeris.position;
  dignity : Zodiac.dignity option;
}

type point = { name : string; model : string; place : placement; speed : float }
type lot = { name : string; formula : string; place : placement }
type cusp = { place : Zodiac.position; house : int; size : float }

type angles = {
  ascendant : Zodiac.position;
  midheaven : Zodiac.position;
  descendant : Zodiac.position;
  imum_coeli : Zodiac.position; [@mel.as "imumCoeli"]
}

type elements = {
  fire : string array;
  earth : string array;
  air : string array;
  water : string array;
}

type modalities = {
  cardinal : string array;
  fixed : string array;
  mutable_ : string array; [@mel.as "mutable"]
}

type quadrants = {
  first : string array;
  second : string array;
  third : string array;
  fourth : string array;
}

type dignified = {
  domicile : string array;
  exalted : string array;
  detriment : string array;
  fall : string array;
  peregrine : string array;
}

type hemispheres = { north : int; south : int; east : int; west : int }
type polarity = { positive : int; negative : int }

type summary = {
  elements : elements;
  modalities : modalities;
  quadrants : quadrants;
  dignified : dignified;
  hemispheres : hemispheres;
  polarity : polarity;
  retrograde : string array;
  patterns : string array;
}

let summarize (ps : planet array) (patterns : Aspects.pattern array) =
  let buckets n = Array.make n [] in
  let elements = buckets 4
  and modalities = buckets 3
  and quadrants = buckets 4
  and dignified = buckets 5 in
  let north = ref 0 and east = ref 0 and positive = ref 0 and retrograde = ref [] in
  Array.iter
    (fun (p : planet) ->
      let add a i = a.(i) <- p.name :: a.(i) in
      let info = Zodiac.info p.place.zodiac.sign and h = p.place.house in
      add elements
        (match info.element with `Fire -> 0 | `Earth -> 1 | `Air -> 2 | `Water -> 3);
      add modalities (match info.modality with `Cardinal -> 0 | `Fixed -> 1 | `Mutable -> 2);
      add quadrants ((h - 1) / 3);
      if h <= 6 then incr north;
      if h <= 3 || h >= 10 then incr east;
      if info.polarity = `Positive then incr positive;
      if p.position.is_retrograde then retrograde := p.name :: !retrograde;
      add dignified
        (match p.dignity with
        | None -> 4
        | Some d -> (
            match d.state with
            | `Domicile -> 0
            | `Exaltation -> 1
            | `Detriment -> 2
            | `Fall -> 3
            | `Peregrine -> 4)))
    ps;
  let get a i = Array.of_list (List.rev a.(i)) in
  let e = get elements
  and m = get modalities
  and q = get quadrants
  and d = get dignified
  and n = Array.length ps in
  {
    elements = { fire = e 0; earth = e 1; air = e 2; water = e 3 };
    modalities = { cardinal = m 0; fixed = m 1; mutable_ = m 2 };
    quadrants = { first = q 0; second = q 1; third = q 2; fourth = q 3 };
    dignified = { domicile = d 0; exalted = d 1; detriment = d 2; fall = d 3; peregrine = d 4 };
    hemispheres = { north = !north; south = n - !north; east = !east; west = n - !east };
    polarity = { positive = !positive; negative = n - !positive };
    retrograde = Array.of_list (List.rev !retrograde);
    patterns = Array.map (fun (p : Aspects.pattern) -> p.pattern_type) patterns;
  }

type 'index chart = {
  birth : birth;
  options : options;
  instant : Time.instant;
  utc : Time.calendar;
  gmst : float;
  lst : float;
  obliquity : float;
  centuries : float;
  day : bool;
  division : Houses.division;
  cusps : cusp array;
  angles : angles;
  planets : planet array;
  nodes : point array;
  lilith : point array;
  lots : lot array;
  aspects : Aspects.aspect array;
  index : 'index;
  patterns : Aspects.pattern array;
  summary : summary;
}

type t = Aspects.index chart

let catalogue = Body_catalog.all ()
let includes_mean = function `mean | `both -> true | _ -> false
let includes_true = function `true_ | `both -> true | _ -> false

let assemble index b (o : options) (i : Time.instant) =
  let gmst = Time.greenwich_mean_sidereal_time i.ut
  and obliquity = Frames.mean_obliquity i.tt in
  let lst = Time.local_sidereal_time gmst b.longitude in
  let division =
    Houses.divide (Houses.frame ~armc:lst ~latitude:b.latitude ~obliquity) o.system
  in
  let place l = { zodiac = Zodiac.position l; house = Houses.house_of division l } in
  let at = Ephemeris.positions_at i.tt in
  let planets =
    Array.init
      (10 + (if o.chiron then 1 else 0) + if o.asteroids then 4 else 0)
      (fun k ->
        let body = catalogue.(if k >= 10 && not o.chiron then k + 1 else k) in
        let position = at body in
        let place = place position.longitude in
        let dignity =
          match body with
          | #Zodiac.planet as p -> Some (Zodiac.dignity p place.zodiac.sign)
          | _ -> None
        in
        { body; name = Ephemeris.body_name body; position; place; dignity })
  in
  let point name model body =
    let p = at body in
    { name; model; place = place p.longitude; speed = p.longitude_speed }
  in
  let nodes =
    Array.concat
      [
        (if includes_true o.nodes then
           [|
             point "North Node" "True" `TrueNorthNode; point "South Node" "True" `TrueSouthNode;
           |]
         else [||]);
        (if includes_mean o.nodes then
           [| point "North Node" "Mean" `NorthNode; point "South Node" "Mean" `SouthNode |]
         else [||]);
      ]
  in
  let lilith =
    Array.concat
      [
        (if includes_mean o.lilith then [| point "Mean Lilith" "Mean" `Lilith |] else [||]);
        (if includes_true o.lilith then [| point "True Lilith" "True" `TrueLilith |] else [||]);
      ]
  in
  let a = division.angles in
  let day =
    (Ephemeris.observer_at i
       { latitude = b.latitude; longitude = b.longitude; elevation = 0. }
       `Sun)
      .altitude > 0.
  in
  let lots =
    if not o.lots then [||]
    else
      let l =
        lots ~ascendant:a.ascendant ~sun:planets.(0).position.longitude
          ~moon:planets.(1).position.longitude ~day
      in
      let f = "ASC + Moon - Sun" and s = "ASC + Sun - Moon" in
      [|
        { name = "Part of Fortune"; formula = (if day then f else s); place = place l.fortune };
        { name = "Part of Spirit"; formula = (if day then s else f); place = place l.spirit };
      |]
  in
  let aspect name (p : placement) speed =
    Aspects.{ name; longitude = p.zodiac.longitude; speed = Some speed }
  in
  let bodies =
    Array.concat
      [
        Array.map (fun (p : planet) -> aspect p.name p.place p.position.longitude_speed) planets;
        Array.init
          (Array.length nodes / 2)
          (fun k ->
            let p = nodes.(k * 2) in
            aspect (p.model ^ " " ^ p.name) p.place p.speed);
        Array.map (fun (p : point) -> aspect p.name p.place p.speed) lilith;
      ]
  in
  let aspects = Aspects.within o.aspects bodies in
  let angles =
    {
      ascendant = Zodiac.position a.ascendant;
      midheaven = Zodiac.position a.midheaven;
      descendant = Zodiac.position a.descendant;
      imum_coeli = Zodiac.position a.imum_coeli;
    }
  in
  let patterns = if o.patterns then Aspects.patterns aspects else [||] in
  {
    birth = b;
    options = o;
    instant = i;
    gmst;
    lst;
    obliquity;
    centuries = Time.to_julian_centuries (Time.jd_of_ut i.ut);
    utc = Time.from_julian_date i.ut;
    day;
    division;
    angles;
    cusps =
      Array.mapi
        (fun k x ->
          {
            place = Zodiac.position x;
            house = k + 1;
            size = Houses.cusp_width division (k + 1);
          })
        division.cusps;
    planets;
    nodes;
    lilith;
    lots;
    aspects;
    index = index aspects;
    patterns;
    summary = summarize planets patterns;
  }

let calculate ?(options = defaults) ?delta_t_seconds birth =
  assemble Aspects.index birth options (Time.instant ?delta_t_seconds (julian_date birth))
