(* Projection of a sampled function of our own model onto a chosen basis (stage D derivations).
   Least squares by normal equations and Cholesky; polynomials in Legendre form on u = T/scale for
   conditioning, converted to plain powers of T for Horner evaluation at runtime; a radix-2 FFT to
   locate spectral lines. No observation data ever enters here. *)

(** Solve the symmetric positive definite system [a x = b] (n×n, row-major) by Cholesky. *)
let cholesky_solve n (a : float array) (b : float array) =
  let l = Array.make (n * n) 0.0 in
  for i = 0 to n - 1 do
    for j = 0 to i do
      let s = ref a.((i * n) + j) in
      for k = 0 to j - 1 do
        s := !s -. (l.((i * n) + k) *. l.((j * n) + k))
      done;
      if i = j then begin
        if !s <= 0.0 then failwith "cholesky: matrix not positive definite";
        l.((i * n) + i) <- Float.sqrt !s
      end
      else l.((i * n) + j) <- !s /. l.((j * n) + j)
    done
  done;
  let y = Array.make n 0.0 in
  for i = 0 to n - 1 do
    let s = ref b.(i) in
    for k = 0 to i - 1 do s := !s -. (l.((i * n) + k) *. y.(k)) done;
    y.(i) <- !s /. l.((i * n) + i)
  done;
  let x = Array.make n 0.0 in
  for i = n - 1 downto 0 do
    let s = ref y.(i) in
    for k = i + 1 to n - 1 do s := !s -. (l.((k * n) + i) *. x.(k)) done;
    x.(i) <- !s /. l.((i * n) + i)
  done;
  x

(** Least squares: [basis t out] fills [out] (length m) with basis values at sample [t];
    returns coefficients minimising Σ (y − Σ cⱼ φⱼ)². *)
let least_squares ?(ridge = 0.0) m (basis : float -> float array -> unit) (ts : float array) (ys : float array) =
  let a = Array.make (m * m) 0.0 and b = Array.make m 0.0 in
  let phi = Array.make m 0.0 in
  Array.iteri
    (fun s t ->
      basis t phi;
      let y = ys.(s) in
      for i = 0 to m - 1 do
        let pi = phi.(i) in
        b.(i) <- b.(i) +. (pi *. y);
        for j = 0 to i do
          a.((i * m) + j) <- a.((i * m) + j) +. (pi *. phi.(j))
        done
      done)
    ts;
  for i = 0 to m - 1 do
    for j = i + 1 to m - 1 do
      a.((i * m) + j) <- a.((j * m) + i)
    done
  done;
  if ridge > 0.0 then begin
    let tr = ref 0.0 in
    for i = 0 to m - 1 do tr := !tr +. a.((i * m) + i) done;
    for i = 0 to m - 1 do a.((i * m) + i) <- a.((i * m) + i) +. (ridge *. !tr /. float_of_int m) done
  end;
  cholesky_solve m a b

(** Legendre polynomials P₀..P_d at u into [out] from offset [o]. *)
let legendre d u (out : float array) o =
  out.(o) <- 1.0;
  if d >= 1 then out.(o + 1) <- u;
  for k = 2 to d do
    let kf = float_of_int k in
    out.(o + k) <- (((2.0 *. kf) -. 1.0) *. u *. out.(o + k - 1) -. ((kf -. 1.0) *. out.(o + k - 2))) /. kf
  done

(** Convert Σ cₖ Pₖ(T/scale) to plain coefficients of Tⁿ (ascending). *)
let legendre_to_power d scale (c : float array) =
  (* power coefficients of each Pₖ in u by the recurrence *)
  let p = Array.make_matrix (d + 1) (d + 1) 0.0 in
  p.(0).(0) <- 1.0;
  if d >= 1 then p.(1).(1) <- 1.0;
  for k = 2 to d do
    let kf = float_of_int k in
    for n = 0 to d do
      let a = if n >= 1 then ((2.0 *. kf) -. 1.0) *. p.(k - 1).(n - 1) else 0.0 in
      p.(k).(n) <- (a -. ((kf -. 1.0) *. p.(k - 2).(n))) /. kf
    done
  done;
  Array.init (d + 1) (fun n ->
      let s = ref 0.0 in
      for k = 0 to d do s := !s +. (c.(k) *. p.(k).(n)) done;
      !s /. (scale ** float_of_int n))

let horner (c : float array) t =
  let r = ref 0.0 in
  for i = Array.length c - 1 downto 0 do r := c.(i) +. (t *. !r) done;
  !r

(** In-place radix-2 complex FFT of length 2^k (re, im). *)
let fft (re : float array) (im : float array) =
  let n = Array.length re in
  let j = ref 0 in
  for i = 0 to n - 2 do
    if i < !j then begin
      let t = re.(i) in re.(i) <- re.(!j); re.(!j) <- t;
      let t = im.(i) in im.(i) <- im.(!j); im.(!j) <- t
    end;
    let m = ref (n lsr 1) in
    while !m >= 1 && !j land !m <> 0 do j := !j lxor !m; m := !m lsr 1 done;
    j := !j lor !m
  done;
  let len = ref 2 in
  while !len <= n do
    let ang = -2.0 *. Float.pi /. float_of_int !len in
    let wr = Float.cos ang and wi = Float.sin ang in
    let i = ref 0 in
    while !i < n do
      let cr = ref 1.0 and ci = ref 0.0 in
      for k = 0 to (!len / 2) - 1 do
        let a = !i + k and b = !i + k + (!len / 2) in
        let tr = (re.(b) *. !cr) -. (im.(b) *. !ci) and ti = (re.(b) *. !ci) +. (im.(b) *. !cr) in
        re.(b) <- re.(a) -. tr; im.(b) <- im.(a) -. ti;
        re.(a) <- re.(a) +. tr; im.(a) <- im.(a) +. ti;
        let nr = (!cr *. wr) -. (!ci *. wi) in
        ci := (!cr *. wi) +. (!ci *. wr);
        cr := nr
      done;
      i := !i + !len
    done;
    len := !len * 2
  done

(** Unwrap an angle series (radians) to a continuous one. *)
let unwrap (a : float array) =
  let out = Array.copy a in
  for i = 1 to Array.length a - 1 do
    let d = ref (out.(i) -. out.(i - 1)) in
    let turns = Float.round (!d /. (2.0 *. Float.pi)) in
    out.(i) <- out.(i) -. (turns *. 2.0 *. Float.pi);
    d := 0.0
  done;
  out

(** Least squares for several right-hand sides sharing one basis: the normal matrix is built
    once. [ridge] regularises only the columns from [ridge_from] on (scaled by their mean diagonal),
    so polynomial columns, e.g. a mean longitude's large linear term, are never shrunk. *)
let least_squares_multi ?(ridge = 0.0) ?(ridge_from = 0) m (basis : float -> float array -> unit)
    (ts : float array) (yss : float array array) =
  let a = Array.make (m * m) 0.0 in
  let nr = Array.length yss in
  let b = Array.init nr (fun _ -> Array.make m 0.0) in
  let phi = Array.make m 0.0 in
  Array.iteri
    (fun s t ->
      basis t phi;
      for i = 0 to m - 1 do
        let pi = phi.(i) in
        for r = 0 to nr - 1 do b.(r).(i) <- b.(r).(i) +. (pi *. yss.(r).(s)) done;
        for j = 0 to i do
          a.((i * m) + j) <- a.((i * m) + j) +. (pi *. phi.(j))
        done
      done)
    ts;
  for i = 0 to m - 1 do
    for j = i + 1 to m - 1 do
      a.((i * m) + j) <- a.((j * m) + i)
    done
  done;
  if ridge > 0.0 && ridge_from < m then begin
    let tr = ref 0.0 in
    for i = ridge_from to m - 1 do tr := !tr +. a.((i * m) + i) done;
    let d = ridge *. !tr /. float_of_int (m - ridge_from) in
    for i = ridge_from to m - 1 do a.((i * m) + i) <- a.((i * m) + i) +. d done
  end;
  Array.map (fun bb -> cholesky_solve m a bb) b
