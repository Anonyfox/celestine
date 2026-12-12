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
