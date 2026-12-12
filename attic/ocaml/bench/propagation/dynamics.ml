(* Private fixed-width arrays. Every index below comes from the state dimension,
   the eight-entry ring, or a target index checked by Trial.scan. *)
external ( .%() ) : 'a array -> int -> 'a = "%array_unsafe_get"
external ( .%()<- ) : 'a array -> int -> 'a -> unit = "%array_unsafe_set"

(* Fixed-grid barycentric propagation in AU and TDB days. Each unordered pair
   contributes once to both accelerations. The solar Schwarzschild term uses
   heliocentric position and velocity, including the radial-velocity term. *)
let width = Array.length Seeds.state

let initialize state out =
  for body = 0 to Array.length Seeds.gm - 1 do
    let i = 6 * body in
    for axis = 0 to 2 do
      out.%(i + axis) <- state.%(i + 3 + axis);
      out.%(i + 3 + axis) <- 0.
    done
  done

let pairs state out =
  for body = 0 to Array.length Seeds.gm - 2 do
    let i = 6 * body and mu = Seeds.gm.%(body) in
    let px = state.%(i) and py = state.%(i + 1) and pz = state.%(i + 2) in
    let ax = ref out.%(i + 3) and ay = ref out.%(i + 4) and az = ref out.%(i + 5) in
    for other = body + 1 to Array.length Seeds.gm - 1 do
      let j = 6 * other in
      let x = state.%(j) -. px and y = state.%(j + 1) -. py and z = state.%(j + 2) -. pz in
      let r2 = (x *. x) +. (y *. y) +. (z *. z) in
      let r = sqrt r2 in
      let inv3 = 1. /. (r2 *. r) in
      let a = Seeds.gm.%(other) *. inv3 and b = mu *. inv3 in
      ax := !ax +. (a *. x);
      ay := !ay +. (a *. y);
      az := !az +. (a *. z);
      out.%(j + 3) <- out.%(j + 3) -. (b *. x);
      out.%(j + 4) <- out.%(j + 4) -. (b *. y);
      out.%(j + 5) <- out.%(j + 5) -. (b *. z);
      if body = 0 then begin
        let vx = state.%(j + 3) -. state.%(3)
        and vy = state.%(j + 4) -. state.%(4)
        and vz = state.%(j + 5) -. state.%(5) in
        let radial = 4. *. ((x *. vx) +. (y *. vy) +. (z *. vz))
        and central = (4. *. mu /. r) -. ((vx *. vx) +. (vy *. vy) +. (vz *. vz)) in
        let g = b /. (173.144632674240 *. 173.144632674240) in
        out.%(j + 3) <- out.%(j + 3) +. (g *. ((central *. x) +. (radial *. vx)));
        out.%(j + 4) <- out.%(j + 4) +. (g *. ((central *. y) +. (radial *. vy)));
        out.%(j + 5) <- out.%(j + 5) +. (g *. ((central *. z) +. (radial *. vz)))
      end
    done;
    out.%(i + 3) <- !ax;
    out.%(i + 4) <- !ay;
    out.%(i + 5) <- !az
  done

let derivative state out =
  initialize state out;
  pairs state out

type path = {
  delta : float array;
  h : float;
  mutable n : int;
  history : float array array;
  mutable now : float array;
  mutable last : float array;
  mutable older : float array;
}

let zeros () = Array.make width 0.

let create h =
  {
    delta = zeros ();
    h;
    n = 0;
    history = Array.init 8 (fun _ -> zeros ());
    now = Array.copy Seeds.state;
    last = Array.copy Seeds.state;
    older = Array.copy Seeds.state;
  }

let startup h state next =
  let temp = Array.copy state in
  let slopes = Array.init 4 (fun _ -> zeros ()) in
  Array.blit state 0 next 0 width;
  let dt = h /. 8. in
  for _ = 1 to 8 do
    for k = 0 to 3 do
      if k > 0 then begin
        let d = if k = 3 then dt else dt *. 0.5 in
        for i = 0 to width - 1 do
          temp.%(i) <- next.%(i) +. (d *. slopes.%(k - 1).%(i))
        done
      end;
      derivative (if k = 0 then next else temp) slopes.%(k)
    done;
    for i = 0 to width - 1 do
      next.%(i) <-
        next.%(i)
        +. dt /. 6.
           *. (slopes.%(0).%(i)
              +. (2. *. (slopes.%(1).%(i) +. slopes.%(2).%(i)))
              +. slopes.%(3).%(i))
    done
  done

(* Integrate each Lagrange basis against the triangular Störmer kernel for
   displacement, and against s on [0,1] for the endpoint velocity. *)
let quadrature moment =
  Array.init 8 (fun j ->
      let poly = Array.make 8 0. in
      poly.%(0) <- 1.;
      for m = 0 to 7 do
        if m <> j then
          for k = 7 downto 0 do
            poly.%(k) <-
              ((if k = 0 then 0. else poly.%(k - 1)) +. (float m *. poly.%(k))) /. float (m - j)
          done
      done;
      let v = ref 0. in
      Array.iteri (fun k c -> v := !v +. (c *. moment k)) poly;
      !v)

let displacement_weights =
  quadrature (fun k -> if k land 1 = 1 then 0. else 2. /. float ((k + 1) * (k + 2)))

let velocity_weights = quadrature (fun k -> 1. /. float (k + 2))

let stormer path next =
  let h = path.h in
  for i = 0 to (width / 6) - 1 do
    for axis = 0 to 2 do
      let pos = (6 * i) + axis in
      let vel = pos + 3 in
      let acc = ref 0. and slope = ref 0. in
      for k = 0 to 7 do
        let a = path.history.%((path.n - k) land 7).%(vel) in
        acc := !acc +. (displacement_weights.%(k) *. a);
        slope := !slope +. (velocity_weights.%(k) *. a)
      done;
      let d = path.delta.%(pos) +. (h *. h *. !acc) in
      path.delta.%(pos) <- d;
      next.%(pos) <- path.now.%(pos) +. d;
      next.%(vel) <- (d /. h) +. (h *. !slope)
    done
  done

let advance path =
  derivative path.now path.history.%(path.n land 7);
  let next = path.older in
  let startup_steps = 7 in
  if path.n < startup_steps then begin
    startup path.h path.now next;
    if path.n = startup_steps - 1 then
      for i = 0 to width - 1 do
        path.delta.%(i) <- next.%(i) -. path.now.%(i)
      done
  end
  else stormer path next;
  path.older <- path.last;
  path.last <- path.now;
  path.now <- next;
  path.n <- path.n + 1

let epoch = 2451545.

let locate path jd =
  let t = (jd -. epoch) /. path.h in
  let stop = int_of_float (ceil t) in
  while path.n < stop do
    advance path
  done;
  if stop < path.n - 1 || t < 0. then invalid_arg "propagation path requires outward scan order";
  if t = 0. && path.n = 0 then (path.now, path.now, 0.)
  else if stop = path.n then (path.last, path.now, t -. float (path.n - 1))
  else (path.older, path.last, t -. float (path.n - 2))

let spherical path body jd =
  let a, b, u = locate path jd in
  let v = 1. -. u and j = 6 * body in
  let coordinate k =
    let p = a.%(j + k) -. a.%(k) and q = b.%(j + k) -. b.%(k) in
    p
    +. (u *. u *. (3. -. (2. *. u)) *. (q -. p))
    +. path.h *. u *. v
       *. ((v *. (a.%(j + k + 3) -. a.%(k + 3))) -. (u *. (b.%(j + k + 3) -. b.%(k + 3))))
  in
  let x = coordinate 0 and y = coordinate 1 and z = coordinate 2 in
  let xy = sqrt ((x *. x) +. (y *. y)) in
  Vsop.{ lon = atan2 y x; lat = atan2 z xy; r = sqrt ((xy *. xy) +. (z *. z)) }
