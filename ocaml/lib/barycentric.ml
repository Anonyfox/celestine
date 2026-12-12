(* VSOP87E supplies observer and target in the same inertial barycentric
   frame. Derivatives are analytic in that frame. *)
open Frames
open Angular_geometry

(* Position in AU, velocity in AU/day, acceleration in AU/day squared. *)
type state = { p : vector; v : vector; a : vector }

(* Reuse two flat float records across all Fourier orders. *)
type sums = {
  mutable sx : float;
  mutable sy : float;
  mutable sz : float;
  mutable dx : float;
  mutable dy : float;
  mutable dz : float;
  mutable ddx : float;
  mutable ddy : float;
  mutable ddz : float;
}

let sums () =
  { sx = 0.; sy = 0.; sz = 0.; dx = 0.; dy = 0.; dz = 0.; ddx = 0.; ddy = 0.; ddz = 0. }

let[@inline always] group result grid rotation t terms stride has_z acceleration =
  let sx = ref 0.
  and sy = ref 0.
  and sz = ref 0.
  and dx = ref 0.
  and dy = ref 0.
  and dz = ref 0.
  and ddx = ref 0.
  and ddy = ref 0.
  and ddz = ref 0. in
  let offset = ref 0 in
  while !offset < Array.length terms do
    let i = !offset in
    offset := i + stride;
    let w = Array.unsafe_get terms i in
    Phase_grid.evaluate grid rotation (w *. t);
    let sn = rotation.s and cs = rotation.c in
    let w2 = w *. w in
    let c = Array.unsafe_get terms (i + 1) and b = Array.unsafe_get terms (i + 2) in
    let f = (c *. cs) +. (b *. sn) in
    sx := !sx +. f;
    dx := !dx +. (w *. ((b *. cs) -. (c *. sn)));
    if acceleration then ddx := !ddx -. (w2 *. f);
    let c = Array.unsafe_get terms (i + 3) and b = Array.unsafe_get terms (i + 4) in
    let f = (c *. cs) +. (b *. sn) in
    sy := !sy +. f;
    dy := !dy +. (w *. ((b *. cs) -. (c *. sn)));
    if acceleration then ddy := !ddy -. (w2 *. f);
    if has_z then (
      let c = Array.unsafe_get terms (i + 5) and b = Array.unsafe_get terms (i + 6) in
      let f = (c *. cs) +. (b *. sn) in
      sz := !sz +. f;
      dz := !dz +. (w *. ((b *. cs) -. (c *. sn)));
      if acceleration then ddz := !ddz -. (w2 *. f))
  done;
  result.sx <- !sx;
  result.sy <- !sy;
  result.sz <- !sz;
  result.dx <- !dx;
  result.dy <- !dy;
  result.dz <- !dz;
  result.ddx <- !ddx;
  result.ddy <- !ddy;
  result.ddz <- !ddz

let evaluate_state ?(acceleration = true) t orders bands =
  let grid = Phase_grid.table () in
  let rotation = Phase_grid.{ s = 0.; c = 0. } in
  let px = ref 0.
  and py = ref 0.
  and pz = ref 0.
  and vx = ref 0.
  and vy = ref 0.
  and vz = ref 0.
  and ax = ref 0.
  and ay = ref 0.
  and az = ref 0. in
  let xy_sum = sums () and xyz_sum = sums () in
  for k = Array.length orders - 1 downto 0 do
    let xy, xyz = Array.unsafe_get orders k in
    group xy_sum grid rotation t xy 5 false acceleration;
    group xyz_sum grid rotation t xyz 7 true acceleration;
    (* Horner update of each Fourier order and its time derivatives. *)
    if acceleration then (
      ax := (!ax *. t) +. (2. *. !vx) +. (xy_sum.ddx +. xyz_sum.ddx);
      ay := (!ay *. t) +. (2. *. !vy) +. (xy_sum.ddy +. xyz_sum.ddy);
      az := (!az *. t) +. (2. *. !vz) +. xyz_sum.ddz);
    vx := (!vx *. t) +. !px +. (xy_sum.dx +. xyz_sum.dx);
    vy := (!vy *. t) +. !py +. (xy_sum.dy +. xyz_sum.dy);
    vz := (!vz *. t) +. !pz +. xyz_sum.dz;
    px := (!px *. t) +. (xy_sum.sx +. xyz_sum.sx);
    py := (!py *. t) +. (xy_sum.sy +. xyz_sum.sy);
    pz := (!pz *. t) +. xyz_sum.sz
  done;
  let day = 1. /. Vsop.millennium in
  let v x y z k = { x = x *. k; y = y *. k; z = z *. k } in
  let reading =
    {
      p = v !px !py !pz 1e-11;
      v = v !vx !vy !vz (1e-11 *. day);
      a = v !ax !ay !az (1e-11 *. day *. day);
    }
  in
  if Array.length bands = 0 then reading
  else
    let total = ref reading in
    for b = 0 to Array.length bands - 1 do
      let (x, dx, ddx), (y, dy, ddy), (z, dz, ddz) =
        Barycentric_series.contribution ~acceleration grid bands.(b) t day
      in
      let r = !total in
      total :=
        {
          p = { x = r.p.x +. x; y = r.p.y +. y; z = r.p.z +. z };
          v = { x = r.v.x +. dx; y = r.v.y +. dy; z = r.v.z +. dz };
          a = { x = r.a.x +. ddx; y = r.a.y +. ddy; z = r.a.z +. ddz };
        }
    done;
    !total

let state ?(acceleration = true) packed jd =
  let model : Barycentric_series.t = Immutable_table.get packed in
  let t = Vsop.tau jd in
  if Barycentric_series.contains t then evaluate_state ~acceleration t model.high model.bands
  else evaluate_state ~acceleration t (Immutable_table.get model.full) [||]

let shift r v dt = { x = r.x +. (dt *. v.x); y = r.y +. (dt *. v.y); z = r.z +. (dt *. v.z) }
let at s dt = shift (shift s.p s.v dt) s.a (0.5 *. dt *. dt)

(* First-order solar deflection of a source at finite range, in Cartesian
   AU. The denominator is limited inside the opaque solar disc. *)
let deflect r e rates =
  let em = norm e and q = shift r e 1. in
  let rr = dot r r and er = dot e r in
  let qm = norm q in
  let qe = qm *. em in
  (* OrbitKernel.opposed. Near conjunction the direct sum loses
     precision before the opaque-disc limit becomes active. *)
  let projection = dot q e in
  let raw =
    if projection >= 0. then qe +. projection
    else
      let normal = cross q e in
      dot normal normal /. (qe -. projection)
  in
  let floor = qe *. 1e-6 /. (em *. em) in
  let k = 1.97412574336e-8 /. (em *. max raw floor) in
  let component e r = k *. ((rr *. e) -. (er *. r)) in
  let delta = { x = component e.x r.x; y = component e.y r.y; z = component e.z r.z } in
  let velocity =
    match rates with
    | None -> None
    | Some (u, de) ->
        (* OrbitKernel.bending, norm_rate, clamped. Differentiate the
           active branch along both moving vectors. At the limb use
           the tangent from the clamped side. *)
        let dq = shift u de 1. in
        let dem = dot e de /. em in
        let dqe = (dot q dq /. qm *. em) +. (qm *. dem) in
        let relative =
          if raw > floor then (dem /. em) +. ((dqe +. dot dq e +. dot q de) /. raw)
          else (dqe /. qe) -. (dem /. em)
        in
        let a = 2. *. dot r u and b = dot de r +. dot e u in
        let tangent e r v u d =
          u +. ((k *. ((a *. e) +. (rr *. v) -. ((b *. r) +. (er *. u)))) -. (relative *. d))
        in
        Some
          {
            x = tangent e.x r.x de.x u.x delta.x;
            y = tangent e.y r.y de.y u.y delta.y;
            z = tangent e.z r.z de.z u.z delta.z;
          }
  in
  (shift r delta 1., velocity)

let solar_state jd =
  evaluate_state ~acceleration:false (Vsop.tau jd) Solar_displacement.orders [||]

let observe ?emission ?sun ~include_speed ~include_nutation jd earth target =
  let c = Observation.light_days_per_au in
  (* Delay and its derivative use the same two light-time iterations. *)
  let geometric = sub target.p earth.p in
  let norm0 = norm geometric in
  let d0 = c *. norm0 in
  (* For satellite-perturbed centres, evaluate the orbit at emission. Only
     the difference between successive delay estimates is extrapolated. *)
  let origin, delay =
    match emission with None -> (target, 0.) | Some sample -> ((sample d0 [@u]), d0)
  in
  let emitted d = sub (at origin (delay -. d)) earth.p in
  let r1 = emitted d0 in
  let norm1 = norm r1 in
  let d1 = c *. norm1 in
  let r = emitted d1 in
  let dist = norm r in
  let v = earth.v and a = earth.a in
  let dr =
    if not include_speed then None
    else
      let rate d delayed_rate =
        let u = shift origin.v origin.a (delay -. d) in
        let s = 1. -. delayed_rate in
        { x = (s *. u.x) -. v.x; y = (s *. u.y) -. v.y; z = (s *. u.z) -. v.z }
      in
      let d0_rate = c *. dot geometric (sub target.v v) /. norm0 in
      let d1_rate = c *. dot r1 (rate d0 d0_rate) /. norm1 in
      Some (rate d1 d1_rate)
  in
  let r, dr =
    match sun with
    | None -> (r, dr)
    | Some state ->
        let sun = (state () [@u]) in
        let rates = match dr with None -> None | Some u -> Some (u, sub v sun.v) in
        deflect r (sub earth.p sun.p) rates
  in
  let g = sqrt (1. -. (dot v v *. c *. c)) in
  let radial = c *. dot r v in
  let radial_adjustment = radial /. (1. +. g) in
  let factor = (dist +. radial_adjustment) *. c /. g in
  let apparent = shift r v factor in
  let length = (dist +. radial) /. g in
  let velocity =
    match dr with
    | None -> None
    | Some dr ->
        let dg = -.c *. c *. dot v a /. g in
        let d_radial = c *. (dot dr v +. dot r a) in
        let dist_rate = dot r dr /. dist in
        let adjustment_rate = (d_radial -. (radial_adjustment *. dg)) /. (1. +. g) in
        let factor_rate = (((dist_rate +. adjustment_rate) *. c) -. (factor *. dg)) /. g in
        Some (shift (shift dr a factor) v factor_rate)
  in
  let t = Time.to_julian_centuries jd in
  let l, b, rate = Precession.of_j2000_state t apparent length velocity in
  let speed =
    (rate /. radians)
    +. if include_speed && include_nutation then Nutation.longitude_rate t else 0.
  in
  Observation.observed_position
    ((l /. radians) +. if include_nutation then Nutation.longitude t else 0.)
    (b /. radians) dist speed

let position ?sun ~include_speed ~include_nutation jd earth orders =
  observe ?sun ~include_speed ~include_nutation jd earth (state orders jd)

let fitted_position ?sun model ~include_speed ~include_nutation jd earth fallback =
  let retard = match sun with None -> false | Some _ -> true in
  let t = Vsop.tau jd in
  if not (Barycentric_series.contains t) then fallback () [@u]
  else
    let orders, bands = Immutable_table.get model in
    (* For giant centres the Sun state also selects the emission-time
       trajectory. A geometric range estimate needs only the slowly varying orbit.
       The complete trajectory is evaluated at the resulting emission time. *)
    let target =
      evaluate_state ~acceleration:(not retard) t (if retard then [||] else orders) bands
    in
    let emission =
      if retard then
        Some (fun[@u] d -> evaluate_state (t -. (d /. Vsop.millennium)) orders bands)
      else None
    in
    let p = observe ?emission ?sun ~include_speed ~include_nutation jd (earth () [@u]) target in
    let outer = abs_float t in
    if outer <= 0.2 then p
    else
      (* Join the legacy orbit over a year at either end (1799–1800 and
         2200–2201). The weight and its derivative agree on both boundaries. *)
      let q : Position.t = (fallback () [@u]) in
      let x = (Barycentric_series.span -. outer) *. 1000. in
      let w = x *. x *. (3. -. (2. *. x)) in
      let dw = (if t < 0. then 1. else -1.) *. 6. *. x *. (1. -. x) /. 365.25 in
      let arc = Angular_geometry.short_arc (p.longitude -. q.longitude) in
      let mix a b = a +. (w *. (b -. a)) in
      let speed =
        if include_speed then mix q.longitude_speed p.longitude_speed +. (dw *. arc) else 0.
      in
      Observation.observed_position
        (q.longitude +. (w *. arc))
        (mix q.latitude p.latitude) (mix q.distance p.distance) speed
