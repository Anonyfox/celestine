(* Shadow geometry in equatorial Earth radii. Solar shadow intercepts use an
   oblate Earth; lunar magnitudes use the Canon's enlarged Earth shadow. *)
open Frames

let sq x = x *. x
let scale k a = { x = k *. a.x; y = k *. a.y; z = k *. a.z }
let au = au_km /. earth_radius_km
let solar_radius = 696000. /. earth_radius_km

let kp = 0.2725076
and ku = 0.272281

let polar2 = sq (1. -. (1. /. 298.257))

type kind = [ `Solar | `Lunar ]

type geometry = {
  m : vector;
  s : vector;
  rho : float;
  gamma : float;
  x : float;
  y : float;
  b2 : float;
  z0 : float;
  inside : float;
  h : float;
  f1 : float;
  f2 : float;
  l1 : float;
  l2 : float;
}

let geometry jd (kind : kind) =
  let tt = Time.tt_of_jd jd in
  let pos = Ephemeris.positions_at ~include_speed:false tt and eps = mean_obliquity tt in
  let vector b = scale au (equatorial eps (pos b)) in
  let m = vector `Moon and s = vector `Sun in
  let d = if kind = `Solar then sub s m else s in
  let distance = norm d in
  let u = scale (1. /. distance) d in
  let z = dot m u in
  let p = sub m (scale z u) in
  let rho = norm p and c = sqrt (1. -. sq u.z) in
  let y = p.z /. c and x = ((p.y *. u.x) -. (p.x *. u.y)) /. c in
  let b2 = 1. -. ((1. -. polar2) *. sq c) and q = 1. +. (((1. /. polar2) -. 1.) *. sq u.z) in
  let z0 = -.((1. /. polar2) -. 1.) *. p.z *. u.z /. q
  and inside = 1. -. sq x -. (sq y /. b2) in
  let cone r = r /. sqrt (sq distance -. sq r) in
  let f1 = cone (solar_radius +. kp) and f2 = cone (solar_radius -. ku) in
  {
    m;
    s;
    rho;
    gamma = (if y < 0. then -.rho else rho);
    x;
    y;
    b2;
    z0;
    inside;
    h = sqrt (max 0. inside /. q);
    f1;
    f2;
    l1 = (z *. f1) +. (kp *. sqrt (1. +. sq f1));
    l2 = (z *. f2) -. (ku *. sqrt (1. +. sq f2));
  }

let extremum f direction a b =
  let middle = a +. (0.5 *. (b -. a)) in
  Event_search.extremum f direction a middle b (f middle)

let minimum f a b = fst (extremum f 1. a b)

let lunar g =
  let r = norm g.m and s = norm g.s in
  let sm = asin (kp /. r) and sun = asin (solar_radius /. s) in
  let common = (1.01 *. asin (1. /. r)) +. asin (1. /. s) +. sm -. asin (g.rho /. r) in
  ((common -. sun) /. (2. *. sm), (common +. sun) /. (2. *. sm))

let solar jd g =
  let central = g.inside >= 0. in
  let z, m =
    if central then (g.z0 +. g.h, 0.)
    else
      let rec nearest n a b =
        if n = 0 then b
        else
          let t = (a +. b) *. 0.5 in
          if sq (g.x /. (1. +. t)) +. (g.b2 *. sq (g.y /. (g.b2 +. t))) > 1. then
            nearest (n - 1) t b
          else nearest (n - 1) a t
      in
      let t = nearest 45 0. 4. in
      ( g.z0 *. g.b2 /. (g.b2 +. t),
        Float.hypot (g.x -. (g.x /. (1. +. t))) (g.y -. (g.b2 *. g.y /. (g.b2 +. t))) )
  in
  let l1 = g.l1 -. (z *. g.f1) and l2 = g.l2 -. (z *. g.f2) in
  if m >= l1 then None
  else
    let hybrid delta =
      let rec limb n a b =
        let t = (a +. b) *. 0.5 in
        let h = geometry t `Solar in
        if n = 0 then h.l2 -. (h.z0 *. h.f2) < 0. <> (l2 < 0.)
        else if h.inside > 0. then limb (n - 1) t b
        else limb (n - 1) a t
      in
      limb 30 jd (jd +. delta)
    in
    let typ =
      if central && (hybrid (-0.3) || hybrid 0.3) then "hybrid"
      else if central || m < abs_float l2 then if l2 < 0. then "total" else "annular"
      else "partial"
    in
    Some (typ, (l1 -. if central then l2 else m) /. (l1 +. l2))

type event = {
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  kind : kind;
  classification : string;
  magnitude : float;
  gamma : float;
}

let find first last =
  let a = Time.jd_of_tt first and b = Time.jd_of_tt last in
  Event_search.check_interval a b;
  let phases = Events.crossings ~relative_to:`Sun `Moon [| 0.; 180. |]
      (Time.tt_of_jd (a -. 0.5)) (Time.tt_of_jd (b +. 0.5)) in
  let eclipse (p : Events.event) =
      if abs_float (Ephemeris.get_position ~include_speed:false `Moon p.jd).latitude > 1.8 then
        None
      else
        let kind : kind = if p.target = 0. then `Solar else `Lunar in
        let c = floor ((Time.jd_of_tt p.jd *. 1000.) +. 0.5) /. 1000. in
        (* Greatest lunar eclipse minimizes the apparent angular separation of
           the Moon and the shadow axis. Changing lunar range can move the
           minimum in Earth radii several seconds away from that instant. *)
        let separation t =
          let g = geometry t kind in
          if kind = `Lunar then g.rho /. norm g.m else g.rho
        in
        let t = minimum separation (c -. 0.4) (c +. 0.4) in
        if t < a -. 1e-7 || t > b +. 1e-7 then None
        else
          let g = geometry t kind in
          let data =
            if kind = `Solar then solar t g
            else
              let u, p = lunar g in
              if p <= 0. then None
              else
                Some
                  (if u >= 1. then ("total", u)
                   else if u > 0. then ("partial", u)
                   else ("penumbral", p))
          in
          Option.map
            (fun (classification, magnitude) ->
              let jd = Time.tt_of_jd t in
              { jd; jd_ut = Time.to_ut jd; kind; classification; magnitude; gamma = g.gamma })
            data
  in
  Array.fold_right (fun p rest -> match eclipse p with None -> rest | Some e -> e :: rest) phases []
  |> Array.of_list

(* Local circumstances use geometric centre altitudes, with no refraction. *)
let contact_pair f center =
  let gap = f center in
  if gap > 0. then None
  else
    let endpoint limit =
      match Event_search.contact_root f center gap limit with
      | Some t -> t
      | None -> invalid_arg "contact outside one day"
    in
    Some (endpoint (center -. 1.), endpoint (center +. 1.))

let visible altitude = function
  | None -> false
  | Some (a, b) ->
      let count = max 8 (int_of_float (ceil ((b -. a) *. 288.))) in
      let sample i = a +. ((b -. a) *. float i /. float count) in
      let rec scan i prev cur =
        cur > 0.
        || i < count
           &&
           let next = altitude (sample (i + 1)) in
           cur >= prev && cur >= next
           && snd
                (Event_search.extremum altitude (-1.)
                   (sample (i - 1))
                   (sample i)
                   (sample (i + 1))
                   cur)
              > 0.
           || scan (i + 1) cur next
      in
      let first = altitude a in
      first > 0. || scan 1 first (altitude (sample 1))

let require_event kind jd =
  let t = Time.jd_of_tt jd in
  let nearby = find (Time.tt_of_jd (t -. 0.5)) (Time.tt_of_jd (t +. 0.5)) in
  match Array.find_opt (fun e -> e.kind = kind) nearby with
  | Some e -> Time.jd_of_tt e.jd
  | None -> invalid_arg "expected greatest eclipse of specified kind"

type contact = { jd : Time.tt; jd_ut : Time.ut; [@mel.as "jdUT"] altitude : float }

let contact altitude t =
  let jd = Time.tt_of_jd t in
  { jd; jd_ut = Time.to_ut jd; altitude = altitude t }

let pair_map f = Option.map (fun (a, b) -> (f a, f b))

type lunar_local = {
  maximum : contact;
  penumbral : (contact * contact) option;
  umbral : (contact * contact) option;
  total : (contact * contact) option;
  visible : bool;
  visible_umbral : bool; [@mel.as "visibleUmbral"]
}

let local_lunar jd observer =
  let t = require_event `Lunar jd in
  let altitude t = (Ephemeris.observe `Moon (Time.tt_of_jd t) observer).altitude in
  let phase project level =
    contact_pair (fun t -> level -. project (lunar (geometry t `Lunar))) t
  in
  let p = phase snd 0. and u = phase fst 0. and total = phase fst 1. in
  let contacts = pair_map (contact altitude) in
  {
    maximum = contact altitude t;
    penumbral = contacts p;
    umbral = contacts u;
    total = contacts total;
    visible = visible altitude p;
    visible_umbral = visible altitude u;
  }

let obscuration d s m =
  if d >= s +. m then 0.
  else if d <= abs_float (s -. m) then min 1. (sq (m /. s))
  else
    let angle a b =
      acos (Angular_geometry.clamp_unit ((sq d +. sq a -. sq b) /. (2. *. d *. a)))
    in
    max 0.
      (min 1.
         (((sq s *. angle s m)
          +. (sq m *. angle m s)
          -. 0.5
             *. sqrt
                  (max 0. ((-.d +. s +. m) *. (d +. s -. m) *. (d -. s +. m) *. (d +. s +. m)))
          )
         /. (Angular_geometry.pi *. sq s)))

type solar_local = {
  maximum : contact;
  azimuth : float;
  classification : string;
  magnitude : float;
  obscuration : float;
  partial : (contact * contact) option;
  central : (contact * contact) option;
  visible : bool;
}

let local_solar jd observer =
  let t = require_event `Solar jd in
  let geometry t =
    let tt = Time.tt_of_jd t in
    let site = site tt observer
    and pos = Ephemeris.positions_at ~include_speed:false ~include_nutation:true tt in
    let observed body = horizontal site (pos body) in
    let sun = observed `Sun and moon = observed `Moon in
    let lunar_limb r = angular_radius (r *. earth_radius_km) moon.distance in
    (sun, separation sun.vector moon.vector, angular_radius 696000. sun.distance,
     lunar_limb kp, lunar_limb ku)
  in
  let magnitude t =
    let _, d, s, m, _ = geometry t in
    (s +. m -. d) /. (2. *. s)
  in
  let best = ref neg_infinity and at = ref t in
  for i = 0 to 15 do
    let a = t -. 0.4 +. (float i *. 0.05) in
    let x, v = extremum magnitude (-1.) a (a +. 0.05) in
    if v > !best then (
      best := v;
      at := x)
  done;
  let x = !at in
  let sun, d, s, m, u = geometry x in
  let partial =
    contact_pair
      (fun t ->
        let _, d, s, m, _ = geometry t in
        d -. s -. m)
      x
  in
  let inner t =
    let _, d, s, _, u = geometry t in
    d -. abs_float (s -. u)
  in
  let central =
    Option.bind partial (fun _ -> contact_pair inner (minimum inner (x -. 0.02) (x +. 0.02)))
  in
  let altitude t = (Ephemeris.observe `Sun (Time.tt_of_jd t) observer).altitude in
  let contacts = pair_map (contact altitude) in
  {
    maximum = contact altitude x;
    azimuth = sun.azimuth;
    classification =
      (match (partial, central) with
      | None, _ -> "none"
      | Some _, None -> "partial"
      | _ -> if u >= s then "total" else "annular");
    magnitude = max 0. !best;
    obscuration = obscuration d s m;
    partial = contacts partial;
    central = contacts central;
    visible = visible altitude partial;
  }
