(* Oracle for Spec.Dynamics: fixed-step 10th-order Störmer–Cowell (compensated summation) integration of the N-body system
   from one epoch state, in AU, AU/day, TDB days, barycentric ICRF.
   Forces: Newton for every pair (Spec.Dynamics.pull, one reciprocal cube per pair:
   pair_reaction), solar 1PN (Spec.Dynamics.schwarzschild) on every other body, and the tidal
   along-track acceleration of the Moon about the Earth (Spec.Dynamics.tidal_along_track), and
   Earth's J2 field on the Moon and the Sun with its reaction on Earth and the torque turning the
   spin axis k (Spec.Dynamics.quad, quad_torque), plus the axis' geodetic precession. The initial
   axis is a parameter (default: the ICRF pole). *)

module I = Celestine_inputs.Earth_rotation

type system = { names : string array; gm : float array; initial : float array }

(** Read ocaml/gen/inputs/epoch_states.tsv: name, GM, x y z vx vy vz. *)
let read path =
  let ic = open_in path in
  let rows = ref [] in
  (try
     while true do
       let l = input_line ic in
       if String.length l > 0 && l.[0] <> '#' then
         match String.split_on_char '\t' l with
         | name :: fields -> rows := (name, Array.of_list (List.map float_of_string fields)) :: !rows
         | [] -> ()
     done
   with End_of_file -> close_in ic);
  let rows = Array.of_list (List.rev !rows) in
  {
    names = Array.map fst rows;
    gm = Array.map (fun (_, f) -> f.(0)) rows;
    initial = Array.concat (Array.to_list (Array.map (fun (_, f) -> Array.sub f 1 6) rows));
  }

let index sys name =
  let r = ref (-1) in
  Array.iteri (fun i n -> if n = name then r := i) sys.names;
  if !r < 0 then invalid_arg name;
  !r

(* Speed of light in AU/day: 299792.458 km/s (exact, SI) with the IAU 2012 au. *)
let c_au_day = 299792.458 *. 86400.0 /. 149597870.7
let c2 = c_au_day *. c_au_day

type options = {
  relativity : bool;
  tides : bool;
  oblateness : bool;
  solar_oblateness : bool;
  figure : bool;
  cassini : bool;
  lagged_tides : bool;
  moon_tides : bool;
}

let full =
  {
    relativity = true;
    tides = true;
    oblateness = true;
    solar_oblateness = true;
    figure = true;
    cassini = true;
    lagged_tides = true;
    moon_tides = true;
  }

(* Moon body axes in ICRF from the integrated Earth–Moon state (Cassini state, uniform rotation):
   the long axis points to the mean Earth direction, i.e. the Earth direction rotated in the orbit
   plane by M − f (osculating mean minus true anomaly; optical libration in longitude); the spin
   pole is inclined I to the ecliptic on the far side of the orbit normal, its node on the orbit
   node (Cassini's laws); the long axis is then projected into the lunar equator. Deriving the
   orientation from the orbit keeps the figure locked: no spurious secular torque. *)
let moon_axes mu r v =
  let cross a b = [| (a.(1) *. b.(2)) -. (a.(2) *. b.(1)); (a.(2) *. b.(0)) -. (a.(0) *. b.(2)); (a.(0) *. b.(1)) -. (a.(1) *. b.(0)) |] in
  let dot a b = (a.(0) *. b.(0)) +. (a.(1) *. b.(1)) +. (a.(2) *. b.(2)) in
  let unit a = let n = Float.sqrt (dot a a) in Array.map (fun x -> x /. n) a in
  let rn = Float.sqrt (dot r r) in
  let h = cross r v in
  (* eccentricity vector and anomalies *)
  let vh = cross v h in
  let e = Array.init 3 (fun i -> (vh.(i) /. mu) -. (r.(i) /. rn)) in
  let ecc = Float.sqrt (dot e e) in
  let hu = unit h in
  let f = Float.atan2 (dot (cross e r) hu) (dot e r) in
  let ea = 2.0 *. Float.atan (Float.sqrt ((1.0 -. ecc) /. (1.0 +. ecc)) *. Float.tan (f /. 2.0)) in
  let m = ea -. (ecc *. Float.sin ea) in
  let d = m -. f in
  let toward = Array.map (fun x -> -.x /. rn) r in
  let side = cross hu toward in
  let u = Array.init 3 (fun i -> (Float.cos d *. toward.(i)) +. (Float.sin d *. side.(i))) in
  (* Cassini pole: ecliptic pole tilted I away from the orbit normal, in their common plane *)
  let deg = Float.pi /. 180.0 in
  let eps = I.obliquity_j2000 /. 3600.0 *. deg in
  let k = [| 0.0; -.Float.sin eps; Float.cos eps |] in
  let inc = I.moon_equator_inclination *. deg in
  let perp = Array.init 3 (fun i -> hu.(i) -. (dot hu k *. k.(i))) in
  let pn = Float.sqrt (dot perp perp) in
  let z = Array.init 3 (fun i -> (Float.cos inc *. k.(i)) -. (Float.sin inc *. perp.(i) /. pn)) in
  let uz = dot u z in
  let x = unit (Array.init 3 (fun i -> u.(i) -. (uz *. z.(i)))) in
  (x, cross z x, z)

(* Spec.Dynamics.Figure.field: acceleration at p (from the body) of a degree-two term k about axis a *)
let add_field k (a : float array) px py pz out =
  let q = (px *. px) +. (py *. py) +. (pz *. pz) in
  let r = Float.sqrt q in
  let ap = (a.(0) *. px) +. (a.(1) *. py) +. (a.(2) *. pz) in
  let f = 3.0 *. k /. 2.0 /. (q *. q *. q *. r) in
  let s = (5.0 *. ap *. ap) -. q in
  out.(0) <- out.(0) +. (f *. ((s *. px) -. (2.0 *. ap *. q *. a.(0))));
  out.(1) <- out.(1) +. (f *. ((s *. py) -. (2.0 *. ap *. q *. a.(1))));
  out.(2) <- out.(2) +. (f *. ((s *. pz) -. (2.0 *. ap *. q *. a.(2))))

(** The Moon's along-track acceleration aₜ = −a ṅ/3 (Spec.Dynamics.tidal_along_track), with a and
    ṅ from the same inputs as module 2: n from the lunar mean motion, a by Kepler from μ⊕+μ☾. *)
let tidal_at sys =
  let mu = sys.gm.(index sys "Earth") +. sys.gm.(index sys "Moon") in
  let arcsec = Float.pi /. 648000.0 and century = 36525.0 in
  let n = I.moon_mean_motion *. arcsec /. century in
  let ndot = I.moon_tidal_ndot *. arcsec /. (century *. century) in
  let a = Float.cbrt (mu /. (n *. n)) in
  -.a *. ndot /. 3.0

let au_km = 149597870.7

(* Sun, Mercury, Venus, Earth, Moon, Mars–Pluto systems: the first 11 rows of epoch_states.tsv. *)
let majors = 11

(** Accelerations [acc] (3 per body) for positions [p] and velocities [v] (3 per body), and the
    spin-axis rate [dk] for axis [k]. *)
let accelerations sys opts ~earth ~moon ~tide ~time p v k acc dk =
  let n = Array.length sys.gm in
  Array.fill acc 0 (3 * n) 0.0;
  for i = 0 to n - 2 do
    let mi = sys.gm.(i) in
    let xi = p.(3 * i) and yi = p.((3 * i) + 1) and zi = p.((3 * i) + 2) in
    for j = i + 1 to n - 1 do
      let dx = p.(3 * j) -. xi and dy = p.((3 * j) + 1) -. yi and dz = p.((3 * j) + 2) -. zi in
      let r2 = (dx *. dx) +. (dy *. dy) +. (dz *. dz) in
      let inv3 = 1.0 /. (r2 *. Float.sqrt r2) in
      let a = sys.gm.(j) *. inv3 and b = mi *. inv3 in
      acc.(3 * i) <- acc.(3 * i) +. (a *. dx);
      acc.((3 * i) + 1) <- acc.((3 * i) + 1) +. (a *. dy);
      acc.((3 * i) + 2) <- acc.((3 * i) + 2) +. (a *. dz);
      acc.(3 * j) <- acc.(3 * j) -. (b *. dx);
      acc.((3 * j) + 1) <- acc.((3 * j) + 1) -. (b *. dy);
      acc.((3 * j) + 2) <- acc.((3 * j) + 2) -. (b *. dz)
    done
  done;
  if opts.relativity then begin
    (* Einstein–Infeld–Hoffmann 1PN (Spec.Dynamics.eih, Park et al. 2021 eq. 27) from every major
       source j (Sun, planets, Earth, Moon, Pluto: the first [majors] bodies) on every body i,
       with Newtonian potentials U and Newtonian accelerations a_j (the Newton pass above). *)
    let u = Array.make n 0.0 in
    for i = 0 to n - 1 do
      for j = 0 to n - 1 do
        if i <> j then begin
          let dx = p.(3 * j) -. p.(3 * i) and dy = p.((3 * j) + 1) -. p.((3 * i) + 1)
          and dz = p.((3 * j) + 2) -. p.((3 * i) + 2) in
          u.(i) <- u.(i) +. (sys.gm.(j) /. Float.sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz)))
        end
      done
    done;
    let newton = Array.copy acc in
    for j = 0 to majors - 1 do
      let ajx = newton.(3 * j) and ajy = newton.((3 * j) + 1) and ajz = newton.((3 * j) + 2) in
      let vjx = v.(3 * j) and vjy = v.((3 * j) + 1) and vjz = v.((3 * j) + 2) in
      for i = 0 to n - 1 do
        if i <> j then begin
          let x = p.(3 * i) -. p.(3 * j) and y = p.((3 * i) + 1) -. p.((3 * j) + 1)
          and z = p.((3 * i) + 2) -. p.((3 * j) + 2) in
          let vix = v.(3 * i) and viy = v.((3 * i) + 1) and viz = v.((3 * i) + 2) in
          let yx = vix -. vjx and yy = viy -. vjy and yz = viz -. vjz in
          let q = (x *. x) +. (y *. y) +. (z *. z) in
          let w = 1.0 /. (q *. Float.sqrt q) in
          let rvj = (x *. vjx) +. (y *. vjy) +. (z *. vjz) in
          let hh =
            (4.0 *. u.(i)) +. u.(j)
            +. ((vix *. vix) +. (viy *. viy) +. (viz *. viz))
            -. (2.0 *. ((yx *. yx) +. (yy *. yy) +. (yz *. yz)))
            +. (1.5 *. rvj *. rvj /. q)
            +. (0.5 *. ((x *. ajx) +. (y *. ajy) +. (z *. ajz)))
          in
          let ry = (4.0 *. ((x *. yx) +. (y *. yy) +. (z *. yz))) +. rvj in
          let g = sys.gm.(j) *. w /. c2 in
          let t = 3.5 *. q in
          acc.(3 * i) <- acc.(3 * i) +. (g *. ((hh *. x) +. (ry *. yx) +. (t *. ajx)));
          acc.((3 * i) + 1) <- acc.((3 * i) + 1) +. (g *. ((hh *. y) +. (ry *. yy) +. (t *. ajy)));
          acc.((3 * i) + 2) <- acc.((3 * i) + 2) +. (g *. ((hh *. z) +. (ry *. yz) +. (t *. ajz)))
        end
      done
    done
  end;
  dk.(0) <- 0.0;
  dk.(1) <- 0.0;
  dk.(2) <- 0.0;
  if opts.solar_oblateness then begin
    (* the Sun's J2 field on every body, with its reaction on the Sun (Spec.Dynamics.quad about the
       Sun's fixed pole; the torque on the Sun's spin is negligible) *)
    let mu_s = sys.gm.(0) in
    let r_s = I.de440_sun_radius_km /. au_km in
    let kk = 1.5 *. mu_s *. I.de440_sun_j2 *. r_s *. r_s in
    let ra = I.sun_pole_ra *. Float.pi /. 180.0 and de = I.sun_pole_dec *. Float.pi /. 180.0 in
    let k0 = Float.cos de *. Float.cos ra and k1 = Float.cos de *. Float.sin ra and k2 = Float.sin de in
    for b = 1 to n - 1 do
      let x = p.(3 * b) -. p.(0) and y = p.((3 * b) + 1) -. p.(1) and z = p.((3 * b) + 2) -. p.(2) in
      let q = (x *. x) +. (y *. y) +. (z *. z) in
      let w = 1.0 /. (q *. q *. Float.sqrt q) in
      let kr = (k0 *. x) +. (k1 *. y) +. (k2 *. z) in
      let radial = 1.0 -. (5.0 *. kr *. kr /. q) and axial = 2.0 *. kr in
      let f = -.(kk *. w) in
      let ax = f *. ((radial *. x) +. (axial *. k0))
      and ay = f *. ((radial *. y) +. (axial *. k1))
      and az = f *. ((radial *. z) +. (axial *. k2)) in
      let back = sys.gm.(b) /. mu_s in
      acc.(3 * b) <- acc.(3 * b) +. ax;
      acc.((3 * b) + 1) <- acc.((3 * b) + 1) +. ay;
      acc.((3 * b) + 2) <- acc.((3 * b) + 2) +. az;
      acc.(0) <- acc.(0) -. (back *. ax);
      acc.(1) <- acc.(1) -. (back *. ay);
      acc.(2) <- acc.(2) -. (back *. az)
    done
  end;
  if opts.oblateness then begin
    let mu_e = sys.gm.(earth) in
    let r_e = I.earth_radius /. au_km in
    let kk = 1.5 *. mu_e *. I.de440_earth_j2 *. r_e *. r_e in
    let spin = I.earth_spin *. 86400.0 in
    let k0 = k.(0) and k1 = k.(1) and k2 = k.(2) in
    List.iter
      (fun b ->
        let x = p.(3 * b) -. p.(3 * earth) and y = p.((3 * b) + 1) -. p.((3 * earth) + 1)
        and z = p.((3 * b) + 2) -. p.((3 * earth) + 2) in
        let q = (x *. x) +. (y *. y) +. (z *. z) in
        let w = 1.0 /. (q *. q *. Float.sqrt q) in
        let kr = (k0 *. x) +. (k1 *. y) +. (k2 *. z) in
        let radial = 1.0 -. (5.0 *. kr *. kr /. q) and axial = 2.0 *. kr in
        let f = -.(kk *. w) in
        let ax = f *. ((radial *. x) +. (axial *. k0))
        and ay = f *. ((radial *. y) +. (axial *. k1))
        and az = f *. ((radial *. z) +. (axial *. k2)) in
        let back = sys.gm.(b) /. mu_e in
        acc.(3 * b) <- acc.(3 * b) +. ax;
        acc.((3 * b) + 1) <- acc.((3 * b) + 1) +. ay;
        acc.((3 * b) + 2) <- acc.((3 * b) + 2) +. az;
        acc.(3 * earth) <- acc.(3 * earth) -. (back *. ax);
        acc.((3 * earth) + 1) <- acc.((3 * earth) + 1) -. (back *. ay);
        acc.((3 * earth) + 2) <- acc.((3 * earth) + 2) -. (back *. az);
        (* k̇ = 3 μ_b J2 (k·r)(r × k)/(c ω r⁵), Spec.Dynamics.quad_torque *)
        (* J2/(C/MR²) = H, the VLBI dynamical ellipticity (Spec.Dynamics.quad_torque) *)
        let g = 3.0 *. sys.gm.(b) *. I.earth_dynamical_ellipticity *. kr *. w /. spin in
        dk.(0) <- dk.(0) +. (g *. ((y *. k2) -. (z *. k1)));
        dk.(1) <- dk.(1) +. (g *. ((z *. k0) -. (x *. k2)));
        dk.(2) <- dk.(2) +. (g *. ((x *. k1) -. (y *. k0))))
      [ moon; 0 ];
    if opts.relativity then begin
      (* geodetic (de Sitter) precession of the spin axis: k̇ += Ω × k, Ω = 3/2 μ☉ (r × v)/(c² r³)
         for Earth's heliocentric r, v (Spec.Dynamics.axis_rate_orthogonal) *)
      let x = p.(3 * earth) -. p.(0) and y = p.((3 * earth) + 1) -. p.(1)
      and z = p.((3 * earth) + 2) -. p.(2) in
      let vx = v.(3 * earth) -. v.(0) and vy = v.((3 * earth) + 1) -. v.(1)
      and vz = v.((3 * earth) + 2) -. v.(2) in
      let r2 = (x *. x) +. (y *. y) +. (z *. z) in
      let f = 1.5 *. sys.gm.(0) /. (c2 *. r2 *. Float.sqrt r2) in
      let ox = f *. ((y *. vz) -. (z *. vy)) and oy = f *. ((z *. vx) -. (x *. vz))
      and oz = f *. ((x *. vy) -. (y *. vx)) in
      dk.(0) <- dk.(0) +. ((oy *. k2) -. (oz *. k1));
      dk.(1) <- dk.(1) +. ((oz *. k0) -. (ox *. k2));
      dk.(2) <- dk.(2) +. ((ox *. k1) -. (oy *. k0))
    end
  end;
  if opts.figure && opts.cassini then begin
    (* Moon's figure in the Cassini orientation: J2 about the spin pole, C22 on the long axis
       (Spec.Dynamics.Figure.field; reduces to Figure.locked when the long axis is on p) *)
    let r_m = I.moon_radius /. au_km in
    let jr = I.de440_moon_j2 *. r_m *. r_m and cr = I.de440_moon_c22 *. r_m *. r_m in
    let px = p.(3 * earth) -. p.(3 * moon) and py = p.((3 * earth) + 1) -. p.((3 * moon) + 1)
    and pz = p.((3 * earth) + 2) -. p.((3 * moon) + 2) in
    let rel = [| -.px; -.py; -.pz |]
    and vel = Array.init 3 (fun i -> v.((3 * moon) + i) -. v.((3 * earth) + i)) in
    let ax, ay, az = moon_axes (sys.gm.(earth) +. sys.gm.(moon)) rel vel in
    ignore time;
    let f = [| 0.0; 0.0; 0.0 |] in
    add_field jr az px py pz f;
    add_field (-2.0 *. cr) ax px py pz f;
    add_field (2.0 *. cr) ay px py pz f;
    for i = 0 to 2 do
      acc.((3 * earth) + i) <- acc.((3 * earth) + i) +. (sys.gm.(moon) *. f.(i));
      acc.((3 * moon) + i) <- acc.((3 * moon) + i) -. (sys.gm.(earth) *. f.(i))
    done
  end;
  if opts.figure && not opts.cassini then begin
    (* Moon's locked figure: −3/2 (J2 + 6 C22) R² r/|r|⁵ per unit μ (Spec.Dynamics.Figure.locked) *)
    let r_m = I.moon_radius /. au_km in
    let kf = 1.5 *. (I.moon_j2 +. (6.0 *. I.moon_c22)) *. r_m *. r_m in
    let x = p.(3 * moon) -. p.(3 * earth) and y = p.((3 * moon) + 1) -. p.((3 * earth) + 1)
    and z = p.((3 * moon) + 2) -. p.((3 * earth) + 2) in
    let q = (x *. x) +. (y *. y) +. (z *. z) in
    let f = kf /. (q *. q *. Float.sqrt q) in
    let fm = sys.gm.(earth) *. f and fe = sys.gm.(moon) *. f in
    acc.(3 * moon) <- acc.(3 * moon) -. (fm *. x);
    acc.((3 * moon) + 1) <- acc.((3 * moon) + 1) -. (fm *. y);
    acc.((3 * moon) + 2) <- acc.((3 * moon) + 2) -. (fm *. z);
    acc.(3 * earth) <- acc.(3 * earth) +. (fe *. x);
    acc.((3 * earth) + 1) <- acc.((3 * earth) + 1) +. (fe *. y);
    acc.((3 * earth) + 2) <- acc.((3 * earth) + 2) +. (fe *. z)
  end;
  if opts.tides && opts.lagged_tides then begin
    (* Lagged Earth tides raised by the Moon and by the Sun acting on the Moon (Spec.Dynamics item 7:
       band0/band1/band2 and homogeneous_gradient), reaction on Earth. *)
    let r_e = I.earth_radius /. au_km in
    let r5 = r_e *. r_e *. r_e *. r_e *. r_e in
    let spin = I.earth_spin *. 86400.0 in
    let kp = [| k.(0); k.(1); k.(2) |] in
    let dot a b = (a.(0) *. b.(0)) +. (a.(1) *. b.(1)) +. (a.(2) *. b.(2)) in
    let rx = p.(3 * moon) -. p.(3 * earth) and ry = p.((3 * moon) + 1) -. p.((3 * earth) + 1)
    and rz = p.((3 * moon) + 2) -. p.((3 * earth) + 2) in
    let r = [| rx; ry; rz |] in
    let q = dot r r in
    let zm = dot r kp in
    let rho = [| rx -. (zm *. kp.(0)); ry -. (zm *. kp.(1)); rz -. (zm *. kp.(2)) |] in
    let total = [| 0.0; 0.0; 0.0 |] in
    let band raiser k2 lag rot which =
      (* tide-raiser position relative to Earth, delayed by [lag] days (first order), then turned
         about the pole by spin·rot (eastward) *)
      let s0 = Array.init 3 (fun i -> p.((3 * raiser) + i) -. p.((3 * earth) + i)
                                       -. (lag *. (v.((3 * raiser) + i) -. v.((3 * earth) + i)))) in
      let ang = spin *. rot in
      let zs = dot s0 kp in
      let par = Array.map (fun c -> zs *. c) kp in
      let perp = Array.init 3 (fun i -> s0.(i) -. par.(i)) in
      let cross = [| (kp.(1) *. perp.(2)) -. (kp.(2) *. perp.(1)); (kp.(2) *. perp.(0)) -. (kp.(0) *. perp.(2)); (kp.(0) *. perp.(1)) -. (kp.(1) *. perp.(0)) |] in
      let rhos = Array.init 3 (fun i -> (Float.cos ang *. perp.(i)) +. (Float.sin ang *. cross.(i))) in
      let ss = (zs *. zs) +. dot rhos rhos in
      let rs3 = ss *. Float.sqrt ss in
      let coef = k2 *. sys.gm.(raiser) *. r5 /. rs3 in
      let dotr = dot rho rhos in
      (* g and ∇g for the band *)
      let g, grad =
        match which with
        | 0 ->
            let f = ((3.0 *. zs *. zs /. ss) -. 1.0) /. 4.0 in
            (f *. ((3.0 *. zm *. zm) -. q), Array.init 3 (fun i -> f *. ((6.0 *. zm *. kp.(i)) -. (2.0 *. r.(i)))))
        | 1 ->
            let f = 3.0 *. zs /. ss in
            (f *. zm *. dotr, Array.init 3 (fun i -> f *. ((dotr *. kp.(i)) +. (zm *. rhos.(i)))))
        | _ ->
            let f = 0.75 /. ss in
            let rr = dot rho rho and rs = dot rhos rhos in
            ( f *. ((2.0 *. dotr *. dotr) -. (rr *. rs)),
              Array.init 3 (fun i -> f *. ((4.0 *. dotr *. rhos.(i)) -. (2.0 *. rs *. rho.(i)))) )
      in
      let q52 = q *. q *. Float.sqrt q in
      for i = 0 to 2 do
        total.(i) <- total.(i) +. (coef *. ((grad.(i) /. q52) -. (5.0 *. g *. r.(i) /. (q52 *. q))))
      done
    in
    List.iter
      (fun raiser ->
        band raiser I.de440_k20 I.de440_orbit_lag0 0.0 0;
        band raiser I.de440_k21 I.de440_orbit_lag1 I.de440_rotation_lag1 1;
        band raiser I.de440_k22 I.de440_orbit_lag2 I.de440_rotation_lag2 2)
      [ moon; 0 ];
    let back = sys.gm.(moon) /. sys.gm.(earth) in
    for i = 0 to 2 do
      acc.((3 * moon) + i) <- acc.((3 * moon) + i) +. total.(i);
      acc.((3 * earth) + i) <- acc.((3 * earth) + i) -. (back *. total.(i))
    done
  end;
  if opts.tides && opts.moon_tides then begin
    (* Tide raised on the Moon by Earth: induced degree-2 potential with the raiser (Earth) as seen
       one lag ago, carried forward by the Moon's uniform rotation n·lag about the orbit normal
       (Spec.Dynamics item 7, single full P₂ band). Acts on Earth; reaction on the Moon. *)
    let dot a b = (a.(0) *. b.(0)) +. (a.(1) *. b.(1)) +. (a.(2) *. b.(2)) in
    let r = Array.init 3 (fun i -> p.((3 * earth) + i) -. p.((3 * moon) + i)) in
    let u = Array.init 3 (fun i -> v.((3 * earth) + i) -. v.((3 * moon) + i)) in
    let lag = I.de440_moon_tide_lag in
    let s0 = Array.init 3 (fun i -> r.(i) -. (lag *. u.(i))) in
    let h = [| (r.(1) *. u.(2)) -. (r.(2) *. u.(1)); (r.(2) *. u.(0)) -. (r.(0) *. u.(2)); (r.(0) *. u.(1)) -. (r.(1) *. u.(0)) |] in
    let hn = Float.sqrt (dot h h) in
    let hu = Array.map (fun c -> c /. hn) h in
    let n = I.moon_mean_motion *. Float.pi /. 648000.0 /. 36525.0 in
    let ang = n *. lag in
    let par = dot s0 hu in
    let perp = Array.init 3 (fun i -> s0.(i) -. (par *. hu.(i))) in
    let cross = [| (hu.(1) *. perp.(2)) -. (hu.(2) *. perp.(1)); (hu.(2) *. perp.(0)) -. (hu.(0) *. perp.(2)); (hu.(0) *. perp.(1)) -. (hu.(1) *. perp.(0)) |] in
    let sv = Array.init 3 (fun i -> (par *. hu.(i)) +. (Float.cos ang *. perp.(i)) +. (Float.sin ang *. cross.(i))) in
    let ss = dot sv sv in
    let r_m = I.moon_radius /. au_km in
    let kk = I.de440_moon_k2 *. sys.gm.(earth) *. (r_m ** 5.0) /. (ss *. ss *. Float.sqrt ss) in
    let q = dot r r in
    let rs = dot r sv in
    let g = ((3.0 *. rs *. rs) -. (q *. ss)) /. 2.0 in
    let q52 = q *. q *. Float.sqrt q in
    let back = sys.gm.(earth) /. sys.gm.(moon) in
    for i = 0 to 2 do
      let grad = (3.0 *. rs *. sv.(i)) -. (ss *. r.(i)) in
      let a = kk *. ((grad /. q52) -. (5.0 *. g *. r.(i) /. (q52 *. q))) in
      acc.((3 * earth) + i) <- acc.((3 * earth) + i) +. a;
      acc.((3 * moon) + i) <- acc.((3 * moon) + i) -. (back *. a)
    done
  end;
  if opts.tides && not opts.lagged_tides then begin
    (* along the relative velocity, split so the Earth–Moon barycentre is unaffected *)
    let ux = v.(3 * moon) -. v.(3 * earth)
    and uy = v.((3 * moon) + 1) -. v.((3 * earth) + 1)
    and uz = v.((3 * moon) + 2) -. v.((3 * earth) + 2) in
    let s = tide /. Float.sqrt ((ux *. ux) +. (uy *. uy) +. (uz *. uz)) in
    let fe = sys.gm.(earth) /. (sys.gm.(earth) +. sys.gm.(moon)) in
    let fm = 1.0 -. fe in
    acc.(3 * moon) <- acc.(3 * moon) +. (fe *. s *. ux);
    acc.((3 * moon) + 1) <- acc.((3 * moon) + 1) +. (fe *. s *. uy);
    acc.((3 * moon) + 2) <- acc.((3 * moon) + 2) +. (fe *. s *. uz);
    acc.(3 * earth) <- acc.(3 * earth) -. (fm *. s *. ux);
    acc.((3 * earth) + 1) <- acc.((3 * earth) + 1) -. (fm *. s *. uy);
    acc.((3 * earth) + 2) <- acc.((3 * earth) + 2) -. (fm *. s *. uz)
  end

(* Störmer–Cowell weights: integrate the Lagrange basis through accelerations at s = 0, −1, …, −(order−1)
   against the second-difference kernel (1 − |s|) on [−1, 1] (positions) and against 1 on [0, 1]
   (the velocity at the new step from the mean displacement). *)
let order = 10

let weights moment =
  Array.init order (fun j ->
      (* basis polynomial L_j(s) with nodes s = 0, −1, …, −7, coefficients in s *)
      let poly = Array.make order 0.0 in
      poly.(0) <- 1.0;
      for m = 0 to order - 1 do
        if m <> j then
          for k = order - 1 downto 0 do
            let prev = if k = 0 then 0.0 else poly.(k - 1) in
            poly.(k) <- (prev +. (float_of_int m *. poly.(k))) /. float_of_int (m - j)
          done
      done;
      let acc = ref 0.0 in
      Array.iteri (fun k c -> acc := !acc +. (c *. moment k)) poly;
      !acc)

let axis_weights = weights (fun k -> 1.0 /. float_of_int (k + 1))
let position_weights = weights (fun k -> if k land 1 = 1 then 0.0 else 2.0 /. float_of_int ((k + 1) * (k + 2)))
let velocity_weights = weights (fun k -> 1.0 /. float_of_int (k + 2))

(** Integrate from the epoch state with step [h] (negative for backward) and call
    [visit step p v k] after every step until [steps] steps. [p], [v], [k] are live buffers. *)
let integrate ?(opts = full) ?(axis = [| 0.0; 0.0; 1.0 |]) sys ~h ~steps visit =
  let n = Array.length sys.gm in
  let w = 3 * n in
  let earth = index sys "Earth" and moon = index sys "Moon" in
  let tide = tidal_at sys in
  let p = Array.make w 0.0 and v = Array.make w 0.0 in
  for b = 0 to n - 1 do
    for k = 0 to 2 do
      p.((3 * b) + k) <- sys.initial.((6 * b) + k);
      v.((3 * b) + k) <- sys.initial.((6 * b) + 3 + k)
    done
  done;
  let k = Array.copy axis in
  let time = ref 0.0 in
  let accel p v k a dk = accelerations sys opts ~earth ~moon ~tide ~time:!time p v k a dk in
  let history = Array.init order (fun _ -> Array.make w 0.0) in
  let axis_history = Array.init order (fun _ -> Array.make 3 0.0) in
  let delta = Array.make w 0.0 in
  let cdelta = Array.make w 0.0 and cpos = Array.make w 0.0 in
  visit 0 p v k;
  (* startup: order − 1 steps of RK4 at h/8 *)
  let k1 = Array.make w 0.0 and k2 = Array.make w 0.0 and k3 = Array.make w 0.0
  and k4 = Array.make w 0.0 in
  let q1 = Array.make w 0.0 and q2 = Array.make w 0.0 and q3 = Array.make w 0.0
  and u1 = Array.make w 0.0 and u2 = Array.make w 0.0 and u3 = Array.make w 0.0 in
  let d1 = Array.make 3 0.0 and d2 = Array.make 3 0.0 and d3 = Array.make 3 0.0
  and d4 = Array.make 3 0.0 and c1 = Array.make 3 0.0 and c2 = Array.make 3 0.0
  and c3 = Array.make 3 0.0 in
  let rk4 t dt =
    time := t;
    accel p v k k1 d1;
    for i = 0 to w - 1 do
      q1.(i) <- p.(i) +. (0.5 *. dt *. v.(i));
      u1.(i) <- v.(i) +. (0.5 *. dt *. k1.(i))
    done;
    for i = 0 to 2 do c1.(i) <- k.(i) +. (0.5 *. dt *. d1.(i)) done;
    time := t +. (0.5 *. dt);
    accel q1 u1 c1 k2 d2;
    for i = 0 to w - 1 do
      q2.(i) <- p.(i) +. (0.5 *. dt *. u1.(i));
      u2.(i) <- v.(i) +. (0.5 *. dt *. k2.(i))
    done;
    for i = 0 to 2 do c2.(i) <- k.(i) +. (0.5 *. dt *. d2.(i)) done;
    accel q2 u2 c2 k3 d3;
    time := t +. dt;
    for i = 0 to w - 1 do
      q3.(i) <- p.(i) +. (dt *. u2.(i));
      u3.(i) <- v.(i) +. (dt *. k3.(i))
    done;
    for i = 0 to 2 do c3.(i) <- k.(i) +. (dt *. d3.(i)) done;
    accel q3 u3 c3 k4 d4;
    for i = 0 to w - 1 do
      p.(i) <- p.(i) +. (dt /. 6.0 *. (v.(i) +. (2.0 *. u1.(i)) +. (2.0 *. u2.(i)) +. u3.(i)));
      v.(i) <- v.(i) +. (dt /. 6.0 *. (k1.(i) +. (2.0 *. k2.(i)) +. (2.0 *. k3.(i)) +. k4.(i)))
    done;
    for i = 0 to 2 do
      k.(i) <- k.(i) +. (dt /. 6.0 *. (d1.(i) +. (2.0 *. d2.(i)) +. (2.0 *. d3.(i)) +. d4.(i)))
    done
  in
  let prev = Array.make w 0.0 in
  for s = 1 to min steps (order - 1) do
    time := float_of_int (s - 1) *. h;
    accel p v k history.((s - 1) mod order) axis_history.((s - 1) mod order);
    Array.blit p 0 prev 0 w;
    for sub = 0 to 7 do
      rk4 ((float_of_int (s - 1) *. h) +. (float_of_int sub *. h /. 8.0)) (h /. 8.0)
    done;
    if s = order - 1 then for i = 0 to w - 1 do delta.(i) <- p.(i) -. prev.(i) done;
    visit s p v k
  done;
  for s = order to steps do
    let cur = history.((s - 1) mod order) in
    time := float_of_int (s - 1) *. h;
    accel p v k cur axis_history.((s - 1) mod order);
    for i = 0 to 2 do
      let dk = ref 0.0 in
      for j = 0 to order - 1 do
        dk := !dk +. (axis_weights.(j) *. axis_history.((s - 1 - j + order) mod order).(i))
      done;
      k.(i) <- k.(i) +. (h *. !dk)
    done;
    for i = 0 to w - 1 do
      let dp = ref 0.0 and dv = ref 0.0 in
      for k = 0 to order - 1 do
        let a = history.((s - 1 - k + order) mod order).(i) in
        dp := !dp +. (position_weights.(k) *. a);
        dv := !dv +. (velocity_weights.(k) *. a)
      done;
      (* compensated (Kahan) summation of the increment and of the position: the barycentric
         positions are ≈ 1 AU while the Earth–Moon separation is 0.0026 AU, so plain summation
         accumulates a biased roundoff of ≈ 0.1″/century in the Moon's phase *)
      let y = (h *. h *. !dp) -. cdelta.(i) in
      let d = delta.(i) +. y in
      cdelta.(i) <- (d -. delta.(i)) -. y;
      delta.(i) <- d;
      let y = d -. cpos.(i) in
      let q = p.(i) +. y in
      cpos.(i) <- (q -. p.(i)) -. y;
      p.(i) <- q;
      v.(i) <- (d /. h) +. (h *. !dv)
    done;
    visit s p v k
  done

(** Newtonian energy Σ μᵢvᵢ²/2 − Σ μᵢμⱼ/rᵢⱼ (in μ units), conserved by the Newtonian equations. *)
let energy sys p v =
  let n = Array.length sys.gm in
  let e = ref 0.0 in
  for i = 0 to n - 1 do
    let vx = v.(3 * i) and vy = v.((3 * i) + 1) and vz = v.((3 * i) + 2) in
    e := !e +. (0.5 *. sys.gm.(i) *. ((vx *. vx) +. (vy *. vy) +. (vz *. vz)));
    for j = i + 1 to n - 1 do
      let dx = p.(3 * j) -. p.(3 * i) and dy = p.((3 * j) + 1) -. p.((3 * i) + 1)
      and dz = p.((3 * j) + 2) -. p.((3 * i) + 2) in
      e := !e -. (sys.gm.(i) *. sys.gm.(j) /. Float.sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz)))
    done
  done;
  !e
