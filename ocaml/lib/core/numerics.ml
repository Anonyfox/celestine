(* Shared numeric kernels. Spec: formal/Spec/Numerics.lean (Spec.Numerics). *)

(** [Spec.Numerics.turn]: degrees per turn. *)
let turn = 360.0

(** pi rounded to binary64 (= [Float.pi]); a literal so Melange does not link its Float runtime. *)
let pi = 3.141592653589793

(** Degrees to radians: [Spec.Numerics.rad]. *)
let deg_to_rad = pi /. 180.0

let rad_to_deg = 180.0 /. pi

(** [Spec.Numerics.normDeg], runtime form [Spec.Numerics.normDeg_of_rem]: [Float.rem] is exact, so
    [r = x - 360k] with [|r| < 360]; the one rounding in [r + 360] can only reach 360 itself, which
    is mapped to 0. Non-finite input yields nan. *)
let[@inline] norm_deg x =
  let r = Float.rem x 360.0 in
  if r < 0.0 then
    let s = r +. 360.0 in
    if s >= 360.0 then 0.0 else s
  else r

(** [Spec.Numerics.signedDeg]: signed difference in [\[-180, 180)]. *)
let[@inline] signed_deg x = norm_deg (x +. 180.0) -. 180.0

(** [Spec.Numerics.horner] with coefficients in ascending order [c.(0) + c.(1) t + ...]. *)
let horner (c : float array) t =
  let n = Array.length c in
  if n = 0 then 0.0
  else begin
    let acc = ref (Array.unsafe_get c (n - 1)) in
    for i = n - 2 downto 0 do
      acc := Array.unsafe_get c i +. (t *. !acc)
    done;
    !acc
  end

(** [Spec.Numerics.sinCosMul]: writes [sin (k x)] and [cos (k x)] for [k = 0 .. n-1] into [sn] and
    [cs] (caller-owned, length >= n) given [s = sin x], [c = cos x]. *)
let sin_cos_multiples s c n (sn : float array) (cs : float array) =
  if n > 0 then begin
    Array.unsafe_set sn 0 0.0;
    Array.unsafe_set cs 0 1.0;
    for k = 1 to n - 1 do
      let ps = Array.unsafe_get sn (k - 1) and pc = Array.unsafe_get cs (k - 1) in
      Array.unsafe_set sn k ((ps *. c) +. (pc *. s));
      Array.unsafe_set cs k ((pc *. c) -. (ps *. s))
    done
  end

(* Fast sine and cosine: Spec.Numerics.FastTrig. Cody–Waite reduction by π/2 in two parts
   (pio2_hi has its low 33 bits zero, so k·pio2_hi is exact for |k| < 2^20), then the Taylor
   polynomials with error below 2.2e-11 on |r| ≤ π/4 (sinPoly_bound, cosPoly_bound) and the quadrant
   identities (quadrant). *)
let pio2_hi = 1.5707963267341256
let pio2_lo = 6.077100506506192e-11
let two_over_pi = 0.6366197723675814

(** [Spec.Numerics.FastTrig.sinPoly] by Horner in r². *)
let[@inline] sin_poly r =
  let z = r *. r in
  r
  +. r *. z
     *. (-0.16666666666666666
        +. z *. (0.008333333333333333
           +. z *. (-0.0001984126984126984 +. z *. (2.7557319223985893e-06 +. z *. -2.505210838544172e-08))))

(** [Spec.Numerics.FastTrig.cosPoly] by Horner in r². *)
let[@inline] cos_poly r =
  let z = r *. r in
  1.0
  +. z
     *. (-0.5
        +. z *. (0.041666666666666664
           +. z *. (-0.001388888888888889
              +. z *. (2.48015873015873e-05 +. z *. (-2.755731922398589e-07 +. z *. 2.08767569878681e-09)))))

(** sin x and cos x written to [out.(i)] and [out.(i + 1)] with one shared reduction. *)
let sin_cos_into x (out : float array) i =
  let k = Float.floor ((x *. two_over_pi) +. 0.5) in
  let r = x -. (k *. pio2_hi) -. (k *. pio2_lo) in
  let s = sin_poly r and c = cos_poly r in
  match int_of_float k land 3 with
  | 0 -> Array.unsafe_set out i s; Array.unsafe_set out (i + 1) c
  | 1 -> Array.unsafe_set out i c; Array.unsafe_set out (i + 1) (-.s)
  | 2 -> Array.unsafe_set out i (-.s); Array.unsafe_set out (i + 1) (-.c)
  | _ -> Array.unsafe_set out i (-.c); Array.unsafe_set out (i + 1) s

(** sin x alone. *)
let sin_fast x =
  let k = Float.floor ((x *. two_over_pi) +. 0.5) in
  let r = x -. (k *. pio2_hi) -. (k *. pio2_lo) in
  match int_of_float k land 3 with
  | 0 -> sin_poly r
  | 1 -> cos_poly r
  | 2 -> -.sin_poly r
  | _ -> -.cos_poly r
