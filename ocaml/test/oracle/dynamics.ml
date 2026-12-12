(* Oracle for Spec.Dynamics: fixed-step 8th-order Störmer–Cowell integration of the N-body system
   from one epoch state, in AU, AU/day, TDB days, barycentric ICRF.
   Forces: Newton for every pair (Spec.Dynamics.pull, one reciprocal cube per pair:
   pair_reaction), solar 1PN (Spec.Dynamics.schwarzschild) on every other body, and the tidal
   along-track acceleration of the Moon about the Earth (Spec.Dynamics.tidal_along_track), and
   Earth's J2 field on the Moon and the Sun with its reaction on Earth and the torque turning the
   spin axis k (Spec.Dynamics.quad, quad_torque). The axis starts at the ICRF pole (0, 0, 1). *)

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

type options = { relativity : bool; tides : bool; oblateness : bool; figure : bool }

let full = { relativity = true; tides = true; oblateness = true; figure = true }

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
let accelerations sys opts ~earth ~moon ~tide p v k acc dk =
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
  if opts.oblateness then begin
    let mu_e = sys.gm.(earth) in
    let r_e = I.earth_radius /. au_km in
    let kk = 1.5 *. mu_e *. I.earth_j2 *. r_e *. r_e in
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
        let g = 3.0 *. sys.gm.(b) *. I.earth_j2 *. kr *. w /. (I.earth_polar_moment *. spin) in
        dk.(0) <- dk.(0) +. (g *. ((y *. k2) -. (z *. k1)));
        dk.(1) <- dk.(1) +. (g *. ((z *. k0) -. (x *. k2)));
        dk.(2) <- dk.(2) +. (g *. ((x *. k1) -. (y *. k0))))
      [ moon; 0 ]
  end;
  if opts.figure then begin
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
  if opts.tides then begin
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

(* Störmer–Cowell weights: integrate the Lagrange basis through accelerations at s = 0, −1, …, −7
   against the second-difference kernel (1 − |s|) on [−1, 1] (positions) and against 1 on [0, 1]
   (the velocity at the new step from the mean displacement). *)
let order = 8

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
let integrate ?(opts = full) sys ~h ~steps visit =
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
  let k = [| 0.0; 0.0; 1.0 |] in
  let accel p v k a dk = accelerations sys opts ~earth ~moon ~tide p v k a dk in
  let history = Array.init order (fun _ -> Array.make w 0.0) in
  let axis_history = Array.init order (fun _ -> Array.make 3 0.0) in
  let delta = Array.make w 0.0 in
  visit 0 p v k;
  (* startup: 7 steps of RK4 at h/8 *)
  let k1 = Array.make w 0.0 and k2 = Array.make w 0.0 and k3 = Array.make w 0.0
  and k4 = Array.make w 0.0 in
  let q1 = Array.make w 0.0 and q2 = Array.make w 0.0 and q3 = Array.make w 0.0
  and u1 = Array.make w 0.0 and u2 = Array.make w 0.0 and u3 = Array.make w 0.0 in
  let d1 = Array.make 3 0.0 and d2 = Array.make 3 0.0 and d3 = Array.make 3 0.0
  and d4 = Array.make 3 0.0 and c1 = Array.make 3 0.0 and c2 = Array.make 3 0.0
  and c3 = Array.make 3 0.0 in
  let rk4 dt =
    accel p v k k1 d1;
    for i = 0 to w - 1 do
      q1.(i) <- p.(i) +. (0.5 *. dt *. v.(i));
      u1.(i) <- v.(i) +. (0.5 *. dt *. k1.(i))
    done;
    for i = 0 to 2 do c1.(i) <- k.(i) +. (0.5 *. dt *. d1.(i)) done;
    accel q1 u1 c1 k2 d2;
    for i = 0 to w - 1 do
      q2.(i) <- p.(i) +. (0.5 *. dt *. u1.(i));
      u2.(i) <- v.(i) +. (0.5 *. dt *. k2.(i))
    done;
    for i = 0 to 2 do c2.(i) <- k.(i) +. (0.5 *. dt *. d2.(i)) done;
    accel q2 u2 c2 k3 d3;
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
    accel p v k history.((s - 1) mod order) axis_history.((s - 1) mod order);
    Array.blit p 0 prev 0 w;
    for _ = 1 to 8 do
      rk4 (h /. 8.0)
    done;
    if s = order - 1 then for i = 0 to w - 1 do delta.(i) <- p.(i) -. prev.(i) done;
    visit s p v k
  done;
  for s = order to steps do
    let cur = history.((s - 1) mod order) in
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
      let d = delta.(i) +. (h *. h *. !dp) in
      delta.(i) <- d;
      p.(i) <- p.(i) +. d;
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
