(* HarmonicReduction.reduction and HarmonicSeries.fast cover this path.
   Fast harmonic series evaluation. For |x| <= 2^20, the nearest multiple n of pi
   fits in 19 bits. The high part of pi has 31 significant bits, so its product is exact.
   Subtracting the trailing part recovers the small remainder, including near
   zeros of sine. Outside this interval use the platform's argument reduction. *)
let limit = 1048576.

(* 1.5 * 2^52 has unit spacing. Adding it and subtracting it rounds a
   bounded quotient to the nearest integer under binary64 round-to-nearest. *)
let[@inline always] multiple x =
  (x *. 0.3183098861837907) +. 6755399441055744. -. 6755399441055744.

let[@inline always] remainder x n =
  x -. (n *. 3.1415926534682512) -. (n *. 1.2154201013012384e-10)

let[@inline always] sign n = float_of_int (1 - ((int_of_float n land 1) lsl 1))

(* Degree-eight interpolants in z = r² on [0, (π/2)²]. The two Horner
   chains can proceed independently before the final multiply by z⁴.
   gen/harmonic_polynomials.py reproduces the coefficients. *)
let[@inline hint] cos_poly z =
  let lo =
    1.0 +. (z *. (-0.5 +. (z *. (0.04166666666666666 +. (z *. -0.001388888888888477)))))
  in
  let hi =
    2.48015872989136e-05
    +. z
       *. (-2.755731857337e-07
          +. (z *. (2.0876681559e-09 +. (z *. (-1.146625226e-11 +. (z *. 4.646436e-14))))))
  in
  let z2 = z *. z in
  lo +. (z2 *. z2 *. hi)

let[@inline hint] sin_poly r z =
  let lo =
    1.0
    +. z
       *. (-0.16666666666666666 +. (z *. (0.008333333333333186 +. (z *. -0.000198412698412087))))
  in
  let hi =
    2.755731921123e-06
    +. z
       *. (-2.50521068906e-08
          +. (z *. (1.605894088e-10 +. (z *. (-7.6430266e-13 +. (z *. 2.72157e-15))))))
  in
  let z2 = z *. z in
  r *. (lo +. (z2 *. z2 *. hi))

let[@inline hint] cosine x =
  if abs_float x <= limit then
    let n = multiple x in
    let r = remainder x n in
    sign n *. cos_poly (r *. r)
  else cos x

let[@inline always] sine x =
  if abs_float x <= limit then
    let n = multiple x in
    let r = remainder x n in
    let s = sin_poly r (r *. r) in
    sign n *. s
  else sin x

let sin_cos x =
  if abs_float x <= limit then
    let n = multiple x in
    let r = remainder x n in
    let z = r *. r and s = sign n in
    (s *. sin_poly r z, s *. cos_poly z)
  else (sin x, cos x)

(* HarmonicSeries.full_rate and derivative_step cover this recurrence.
   The same Horner recurrence serves two rate contracts. Earth uses the
   full derivative when centered speed samples are requested; planetary
   light time needs mean motion and six leading order-zero harmonics. *)
let series ~full ~leading ~mean orders tau =
  let grid = Phase_grid.table () in
  let p = Phase_grid.{ s = 0.; c = 0. } in
  let value = ref 0. and deriv = ref mean in
  for i = Array.length orders - 1 downto 0 do
    let terms = Array.unsafe_get orders i in
    let sum = ref 0. and rate = ref 0. and k = ref 0 in
    (* OrbitKernel.split_loop and GridError.total. Only the prefix
       accumulates a derivative. Preserve the order of both sums. *)
    let n = Array.length terms in
    let paired = if full then n else if i <> 0 then 0 else if leading < n then leading else n in
    while !k < paired do
      let a = Array.unsafe_get terms !k and c = Array.unsafe_get terms (!k + 2) in
      Phase_grid.evaluate grid p (Array.unsafe_get terms (!k + 1) +. (c *. tau));
      rate := !rate -. (a *. c *. p.s);
      sum := !sum +. (a *. p.c);
      k := !k + 3
    done;
    while !k < n do
      let a = Array.unsafe_get terms !k and c = Array.unsafe_get terms (!k + 2) in
      let arg = Array.unsafe_get terms (!k + 1) +. (c *. tau) in
      Phase_grid.evaluate grid p arg;
      sum := !sum +. (a *. p.c);
      k := !k + 3
    done;
    deriv := (if full then (!deriv *. tau) +. !value else mean) +. !rate;
    value := (!value *. tau) +. !sum
  done;
  (!value /. 1e8, !deriv /. 36525000000000. (* coefficient scale times Julian millennium *))
