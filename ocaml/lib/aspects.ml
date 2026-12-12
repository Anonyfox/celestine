(* Aspects: angular separation, matching, strength, applying/separating, out-of-sign, patterns.
   Spec: formal/Spec/Aspects.lean (Spec.Aspects). Records carry the public JS field names
   (Melange compiles them to plain objects), so the engine reads the caller's objects and returns
   the public shapes directly. *)

(* JS [null] has no portable OCaml literal: functions that return or store a nullable value take
   it as their first argument (the binding passes [null]; native tests pass a fresh sentinel). *)
type 'a nullable

external nullable : 'a -> 'a nullable = "%identity"
external of_null : Obj.t -> 'a nullable = "%identity"
external to_obj : 'a nullable -> Obj.t = "%identity"

let[@inline] is_null (null : Obj.t) (x : 'a nullable) = to_obj x == null

(* ---- Aspect types, in main's ALL_ASPECTS order (Spec.Aspects.signSeparations indices) ---- *)

let type_names =
  [|
    "conjunction";
    "sextile";
    "square";
    "trine";
    "opposition";
    "semi-sextile";
    "semi-square";
    "quintile";
    "sesquiquadrate";
    "biquintile";
    "quincunx";
    "septile";
    "novile";
    "decile";
  |]

(** Enum keys of [AspectType]. *)
let type_keys =
  [|
    "Conjunction";
    "Sextile";
    "Square";
    "Trine";
    "Opposition";
    "SemiSextile";
    "SemiSquare";
    "Quintile";
    "Sesquiquadrate";
    "Biquintile";
    "Quincunx";
    "Septile";
    "Novile";
    "Decile";
  |]

(** Harmonic numbers [n] with angle [k·360/n] for [k] below: conjunction is the 0 multiple. *)
let harmonics = [| 1.0; 6.0; 4.0; 3.0; 2.0; 12.0; 8.0; 5.0; 8.0; 5.0; 12.0; 7.0; 9.0; 10.0 |]

let multiples = [| 0.0; 1.0; 1.0; 1.0; 1.0; 1.0; 1.0; 1.0; 3.0; 2.0; 5.0; 1.0; 1.0; 1.0 |]

(** Exact angles [k·360/n]; the septile is fl(360/7), as main computes it. Written as literals so
    the bundler sees constants; the tests check them against [multiples] and [harmonics]. *)
let angles =
  [|
    0.0;
    60.0;
    90.0;
    120.0;
    180.0;
    30.0;
    45.0;
    72.0;
    135.0;
    144.0;
    150.0;
    51.42857142857143;
    40.0;
    36.0;
  |]

let default_orbs = [| 8.0; 6.0; 7.0; 8.0; 8.0; 2.0; 2.0; 2.0; 2.0; 2.0; 3.0; 1.0; 1.0; 1.0 |]

let symbols =
  [|
    {js|☌|js};
    {js|⚹|js};
    {js|□|js};
    {js|△|js};
    {js|☍|js};
    {js|⚺|js};
    {js|∠|js};
    "Q";
    {js|⚼|js};
    "bQ";
    {js|⚻|js};
    "S";
    "N";
    "D";
  |]

(** [Spec.Aspects.signSeparations] as bit masks: bit [d] set iff sign distance [d] is in sign. *)
let sign_masks =
  [|
    1;
    (1 lsl 2) lor (1 lsl 10);
    (1 lsl 3) lor (1 lsl 9);
    (1 lsl 4) lor (1 lsl 8);
    1 lsl 6;
    (1 lsl 1) lor (1 lsl 11);
    (1 lsl 1) lor (1 lsl 2) lor (1 lsl 10) lor (1 lsl 11);
    (1 lsl 2) lor (1 lsl 3) lor (1 lsl 9) lor (1 lsl 10);
    (1 lsl 4) lor (1 lsl 5) lor (1 lsl 7) lor (1 lsl 8);
    (1 lsl 4) lor (1 lsl 5) lor (1 lsl 7) lor (1 lsl 8);
    (1 lsl 5) lor (1 lsl 7);
    (1 lsl 1) lor (1 lsl 2) lor (1 lsl 10) lor (1 lsl 11);
    (1 lsl 1) lor (1 lsl 2) lor (1 lsl 10) lor (1 lsl 11);
    (1 lsl 1) lor (1 lsl 2) lor (1 lsl 10) lor (1 lsl 11);
  |]

(** Sign distances of a mask, ascending ([ASPECT_SIGN_SEPARATIONS]). *)
let sign_separations i =
  let m = Array.unsafe_get sign_masks i in
  let n = ref 0 in
  for d = 0 to 11 do
    if m land (1 lsl d) <> 0 then incr n
  done;
  let out = Array.make !n 0 in
  let k = ref 0 in
  for d = 0 to 11 do
    if m land (1 lsl d) <> 0 then begin
      Array.unsafe_set out !k d;
      incr k
    end
  done;
  out

let display_names =
  [|
    "Conjunction";
    "Sextile";
    "Square";
    "Trine";
    "Opposition";
    "Semi-sextile";
    "Semi-square";
    "Quintile";
    "Sesquiquadrate";
    "Biquintile";
    "Quincunx";
    "Septile";
    "Novile";
    "Decile";
  |]

let natures =
  [|
    "neutral";
    "harmonious";
    "dynamic";
    "harmonious";
    "dynamic";
    "neutral";
    "dynamic";
    "harmonious";
    "dynamic";
    "harmonious";
    "neutral";
    "neutral";
    "harmonious";
    "harmonious";
  |]

type definition = {
  type_ : string; [@mel.as "type"]
  angle : float;
  symbol : string;
  defaultOrb : float;
  classification : string;
  nature : string;
  name : string;
  harmonic : float;
}
(** An [ASPECT_DEFINITIONS] row. The binding builds the 14 rows once from the tables above
    (classification "major" for the first five; harmonic 1/0 for the conjunction, as in main) and
    passes them to the functions that return one. *)

(** Index of an aspect type name, -1 if unknown. *)
let type_index (t : string) =
  let r = ref (-1) in
  for i = 13 downto 0 do
    if Array.unsafe_get type_names i = t then r := i
  done;
  !r

(* ---- Separation: Spec.Aspects.separation and its runtime forms ---- *)

(** Main's tolerance: separations and signed angles below 1e-4° (0.36″) read as 0. *)
let epsilon = 1e-4

(** [Spec.Numerics.normDeg], skipping the remainder for inputs already in range
    ([Spec.Numerics.normDeg_unique] with k = 0). *)
let[@inline] norm l = if l >= 0.0 && l < 360.0 then l else Numerics.norm_deg l

(** [Spec.Aspects.separation_of_norm] on normalised longitudes, before the 1e-4 snap. *)
let[@inline] fold_sep n1 n2 =
  let d = Float.abs (n1 -. n2) in
  if d > 180.0 then 360.0 -. d else d

(** [Spec.Aspects.separation] with main's snap to 0 below [epsilon]. *)
let angular_separation a b =
  let s = fold_sep (norm a) (norm b) in
  if s < epsilon then 0.0 else s

(** [Spec.Aspects.signed_of_norm]: [b − a] in [\[-180, 180)]. *)
let[@inline] signed_norm n1 n2 =
  let e = n2 -. n1 in
  if e >= 180.0 then e -. 360.0 else if e < -180.0 then e +. 360.0 else e

(** Main's [signedAngle]: [b − a] in [(-180, 180\]] (the negated [signedDeg (a − b)]), snapped. *)
let signed_angle a b =
  let e = norm b -. norm a in
  let e = if e > 180.0 then e -. 360.0 else if e <= -180.0 then e +. 360.0 else e in
  if Float.abs e < epsilon then 0.0 else e

let angles_are_equal a b eps = angular_separation a b < eps

(** Midpoint of the shorter arc. *)
let midpoint a b =
  let n1 = norm a in
  norm (n1 +. (signed_angle n1 (norm b) /. 2.0))

(** [Spec.Zodiac.signIndex]: monotone [floor (l · fl(1/30))], exact at every sign boundary (checked
    by the tests, as in [Zodiac.ecliptic_to_zodiac]). *)
let[@inline] sign_of_norm l = int_of_float (Float.floor (l *. Zodiac.inv30))

let sign_index l = sign_of_norm (norm l)

(** Forward sign distance in [0, 11]. *)
let[@inline] sign_distance s1 s2 =
  let d = s2 - s1 in
  if d < 0 then d + 12 else d

let sign_separation a b = sign_distance (sign_index a) (sign_index b)

(** [Spec.Aspects.outOfSign]. *)
let[@inline] out_of_sign_signs t s1 s2 =
  Array.unsafe_get sign_masks t land (1 lsl sign_distance s1 s2) = 0

let is_out_of_sign a b (t : string) =
  let i = type_index t in
  i >= 0 && out_of_sign_signs i (sign_index a) (sign_index b)

(* ---- Strength ---- *)

(** JS [Math.round] (half up) for any sign; [Float.round] is half away from zero. *)
let[@inline] round_half_up x =
  let r = Float.round x in
  if r -. x = -0.5 then r +. 1.0 else r

(** [Spec.Aspects.strength]: linear from 100 at exact to 0 at the orb, rounded half up
    ([Spec.Aspects.strength_range]). *)
let calculate_strength dev orb =
  if orb <= 0.0 then if dev = 0.0 then 100.0 else 0.0
  else
    let dev = Float.abs dev in
    if dev >= orb then 0.0 else round_half_up (100.0 *. (1.0 -. (dev /. orb)))

let is_within_orb sep angle orb = Float.abs (sep -. angle) <= orb

let apply_out_of_sign_penalty strength out penalty =
  if (not out) || penalty <= 0.0 then strength
  else
    let p = if penalty > 1.0 then 1.0 else penalty in
    round_half_up (strength *. (1.0 -. p))

(* ---- Applying / separating: Spec.Aspects.devRate, applying_iff ---- *)

(** [Spec.Aspects.absRate]. *)
let[@inline] abs_rate a b = if a > 0.0 then b else if a < 0.0 then -.b else Float.abs b

(** Applying iff [Spec.Aspects.devRate < 0] ([Spec.Aspects.applying_iff]): [y] is the signed
    difference [body2 − body1] in [\[-180, 180)] ([signed_norm]), [w] the relative speed, [a] the
    angle. [Float.abs y] is bit-identical to the unsnapped folded separation. *)
let[@inline] applying y w a =
  let sep_rate = if y = -180.0 then -.Float.abs w else abs_rate y w in
  abs_rate (Float.abs y -. a) sep_rate < 0.0

(* ---- Records: the public shapes ---- *)

type body = { name : string; longitude : float; longitudeSpeed : float option }

type orbs = {
  conjunction : float option;
  sextile : float option;
  square : float option;
  trine : float option;
  opposition : float option;
  semiSextile : float option; [@mel.as "semi-sextile"]
  semiSquare : float option; [@mel.as "semi-square"]
  quintile : float option;
  sesquiquadrate : float option;
  biquintile : float option;
  quincunx : float option;
  septile : float option;
  novile : float option;
  decile : float option;
}

type config = {
  aspectTypes : string array option;
  orbs : orbs option;
  includeOutOfSign : bool option;
  outOfSignPenalty : float option;
  minimumStrength : float option;
  includeApplying : bool option;
}

type aspect = {
  body1 : string;
  body2 : string;
  type_ : string; [@mel.as "type"]
  angle : float;
  separation : float;
  deviation : float;
  orb : float;
  strength : float;
  isApplying : bool nullable;
  isOutOfSign : bool;
  symbol : string;
}

(** Custom orb for type index [i]. *)
let orb_override (o : orbs) i =
  match i with
  | 0 -> o.conjunction
  | 1 -> o.sextile
  | 2 -> o.square
  | 3 -> o.trine
  | 4 -> o.opposition
  | 5 -> o.semiSextile
  | 6 -> o.semiSquare
  | 7 -> o.quintile
  | 8 -> o.sesquiquadrate
  | 9 -> o.biquintile
  | 10 -> o.quincunx
  | 11 -> o.septile
  | 12 -> o.novile
  | _ -> o.decile

(** Main's [getOrb]. *)
let get_orb i (c : config option) =
  match c with
  | Some { orbs = Some o; _ } -> (
      match orb_override o i with Some x -> x | None -> Array.unsafe_get default_orbs i)
  | _ -> Array.unsafe_get default_orbs i

(* Resolved request: triples (type index, angle, orb) per requested type, in request order.
   Unknown type names are skipped (main throws on them). *)
let table_of types (c : config option) =
  let n = Array.length types in
  let k = ref 0 in
  for t = 0 to n - 1 do
    if type_index (Array.unsafe_get types t) >= 0 then incr k
  done;
  let tab = Array.make (3 * !k) 0.0 in
  let j = ref 0 in
  for t = 0 to n - 1 do
    let i = type_index (Array.unsafe_get types t) in
    if i >= 0 then begin
      Array.unsafe_set tab !j (float_of_int i);
      Array.unsafe_set tab (!j + 1) (Array.unsafe_get angles i);
      Array.unsafe_set tab (!j + 2) (get_orb i c);
      j := !j + 3
    end
  done;
  tab

let major_types = [| "conjunction"; "sextile"; "square"; "trine"; "opposition" |]

(* [table_of major_types None], written out (checked by the tests). *)
let major_table =
  [| 0.0; 0.0; 8.0; 1.0; 60.0; 6.0; 2.0; 90.0; 7.0; 3.0; 120.0; 8.0; 4.0; 180.0; 8.0 |]

let resolve (c : config option) =
  match c with
  | None | Some { aspectTypes = None; orbs = None; _ } -> major_table
  | Some { aspectTypes = Some types; _ } -> table_of types c
  | Some { aspectTypes = None; _ } -> table_of major_types c

(* JS truthiness of an optional number: present, non-zero, not NaN. *)
let[@inline] truthy (x : float option) = match x with Some v -> v <> 0.0 && v = v | None -> false

(** Best match over the resolved table: the first type of least deviation within its orb
    ([Spec.Aspects.best], [best_some], [best_none]); returns the table offset or -1. *)
let[@inline] best_match tab sep =
  let best = ref (-1) and best_dev = ref 0.0 in
  let j = ref 0 in
  let n = Array.length tab in
  while !j < n do
    let dev = Float.abs (sep -. Array.unsafe_get tab (!j + 1)) in
    if dev <= Array.unsafe_get tab (!j + 2) && (!best < 0 || dev < !best_dev) then begin
      best := !j;
      best_dev := dev
    end;
    j := !j + 3
  done;
  !best

(* Main's [detectAspect] on normalised longitudes [n1], [n2] and their signs. Returns [null] when
   no requested aspect is within orb or a filter rejects it. *)
let detect null tab penalty min_strength with_oos with_applying (b1 : body) (b2 : body) n1 s1 n2 s2
    : aspect nullable =
  let raw = fold_sep n1 n2 in
  let sep = if raw < epsilon then 0.0 else raw in
  let j = best_match tab sep in
  if j < 0 then of_null null
  else
    let i = int_of_float (Array.unsafe_get tab j) in
    let angle = Array.unsafe_get tab (j + 1) and orb = Array.unsafe_get tab (j + 2) in
    let dev = Float.abs (sep -. angle) in
    let strength = calculate_strength dev orb in
    let oos = out_of_sign_signs i s1 s2 in
    let strength =
      if oos && penalty <> 0.0 && penalty = penalty then round_half_up (strength *. (1.0 -. penalty))
      else strength
    in
    if
      (min_strength <> 0.0 && min_strength = min_strength && strength < min_strength)
      || (oos && not with_oos)
    then of_null null
    else
      let is_applying =
        if not with_applying then of_null null
        else
          match (b1.longitudeSpeed, b2.longitudeSpeed) with
          | Some v1, Some v2 -> nullable (applying (signed_norm n1 n2) (v2 -. v1) angle)
          | _ -> of_null null
      in
      nullable
        {
          body1 = b1.name;
          body2 = b2.name;
          type_ = Array.unsafe_get type_names i;
          angle;
          separation = sep;
          deviation = dev;
          orb;
          strength;
          isApplying = is_applying;
          isOutOfSign = oos;
          symbol = Array.unsafe_get symbols i;
        }

let[@inline] penalty_of (c : config option) =
  match c with Some { outOfSignPenalty = Some p; _ } -> p | _ -> 0.0

let[@inline] min_strength_of (c : config option) =
  match c with Some { minimumStrength = Some p; _ } -> p | _ -> 0.0

let[@inline] with_oos_of (c : config option) =
  match c with Some { includeOutOfSign = Some false; _ } -> false | _ -> true

let[@inline] with_applying_of (c : config option) =
  match c with Some { includeApplying = Some false; _ } -> false | _ -> true

(** Main's [detectAspect]. *)
let detect_aspect null (b1 : body) (b2 : body) (c : config option) =
  let n1 = norm b1.longitude and n2 = norm b2.longitude in
  detect null (resolve c) (penalty_of c) (min_strength_of c) (with_oos_of c) (with_applying_of c) b1
    b2 n1 (sign_of_norm n1) n2 (sign_of_norm n2)

(* Stable sort by strength, strongest first (main sorts with [b.strength − a.strength]).
   [msort src dst lo hi] sorts the equal ranges [src.(lo..hi-1)] = [dst.(lo..hi-1)] into [dst]. *)
let rec msort (src : aspect array) (dst : aspect array) lo hi =
  if hi - lo <= 8 then
    for i = lo + 1 to hi - 1 do
      let x = Array.unsafe_get dst i in
      let j = ref (i - 1) in
      while !j >= lo && (Array.unsafe_get dst !j).strength < x.strength do
        Array.unsafe_set dst (!j + 1) (Array.unsafe_get dst !j);
        decr j
      done;
      Array.unsafe_set dst (!j + 1) x
    done
  else begin
    let mid = (lo + hi) lsr 1 in
    msort dst src lo mid;
    msort dst src mid hi;
    let p = ref lo and q = ref mid in
    for i = lo to hi - 1 do
      if
        !q >= hi
        || !p < mid
           && not ((Array.unsafe_get src !p).strength < (Array.unsafe_get src !q).strength)
      then begin
        Array.unsafe_set dst i (Array.unsafe_get src !p);
        incr p
      end
      else begin
        Array.unsafe_set dst i (Array.unsafe_get src !q);
        incr q
      end
    done
  end

(** Main's [findAllAspects]: every unordered pair once (i < j), sorted by strength. Longitudes are
    normalised and signs found once per body, not once per pair. *)
let find_all_aspects null (bodies : body array) (c : config option) : aspect array =
  let n = Array.length bodies in
  let pairs = n * (n - 1) / 2 in
  if pairs <= 0 then [||]
  else begin
    let tab = resolve c in
    let penalty = penalty_of c and min_strength = min_strength_of c in
    let with_oos = with_oos_of c and with_applying = with_applying_of c in
    let pos = Array.make (2 * n) 0.0 in
    for i = 0 to n - 1 do
      let l = norm (Array.unsafe_get bodies i).longitude in
      Array.unsafe_set pos (2 * i) l;
      Array.unsafe_set pos ((2 * i) + 1) (Float.floor (l *. Zodiac.inv30))
    done;
    let found : aspect array = Array.make pairs (Obj.magic 0) in
    let k = ref 0 in
    for i = 0 to n - 2 do
      let b1 = Array.unsafe_get bodies i in
      let n1 = Array.unsafe_get pos (2 * i) in
      let s1 = int_of_float (Array.unsafe_get pos ((2 * i) + 1)) in
      for j = i + 1 to n - 1 do
        let a =
          detect null tab penalty min_strength with_oos with_applying b1 (Array.unsafe_get bodies j)
            n1 s1
            (Array.unsafe_get pos (2 * j))
            (int_of_float (Array.unsafe_get pos ((2 * j) + 1)))
        in
        if not (is_null null a) then begin
          Array.unsafe_set found !k (Obj.magic a : aspect);
          incr k
        end
      done
    done;
    let k = !k in
    let out = Array.make k (Obj.magic 0) in
    for i = 0 to k - 1 do
      Array.unsafe_set out i (Array.unsafe_get found i)
    done;
    msort found out 0 k;
    out
  end

type matching = { aspect : definition; deviation : float }

(** Main's [findMatchingAspect]. *)
let find_matching_aspect null (defs : definition array) sep (c : config option) : matching nullable
    =
  let tab = resolve c in
  let j = best_match tab sep in
  if j < 0 then of_null null
  else
    nullable
      {
        aspect = Array.unsafe_get defs (int_of_float (Array.unsafe_get tab j));
        deviation = Float.abs (sep -. Array.unsafe_get tab (j + 1));
      }

(** Main's [findAllMatchingAspects]: every match, by deviation (stable). *)
let find_all_matching_aspects (defs : definition array) sep (c : config option) : matching array =
  let tab = resolve c in
  let n = Array.length tab / 3 in
  let k = ref 0 in
  for t = 0 to n - 1 do
    if Float.abs (sep -. Array.unsafe_get tab ((3 * t) + 1)) <= Array.unsafe_get tab ((3 * t) + 2)
    then incr k
  done;
  let out = Array.make !k (Obj.magic 0) in
  let m = ref 0 in
  for t = 0 to n - 1 do
    let dev = Float.abs (sep -. Array.unsafe_get tab ((3 * t) + 1)) in
    if dev <= Array.unsafe_get tab ((3 * t) + 2) then begin
      let x =
        {
          aspect = Array.unsafe_get defs (int_of_float (Array.unsafe_get tab (3 * t)));
          deviation = dev;
        }
      in
      let j = ref (!m - 1) in
      while !j >= 0 && (Array.unsafe_get out !j).deviation > dev do
        Array.unsafe_set out (!j + 1) (Array.unsafe_get out !j);
        decr j
      done;
      Array.unsafe_set out (!j + 1) x;
      incr m
    end
  done;
  out

(* ---- Summaries, filters, formatting ---- *)

(** Main's [getAspectSummary] as counts per type index (the binding names them). *)
let aspect_counts (aspects : aspect array) =
  let c = Array.make 14 0 in
  for i = 0 to Array.length aspects - 1 do
    let t = type_index (Array.unsafe_get aspects i).type_ in
    if t >= 0 then Array.unsafe_set c t (Array.unsafe_get c t + 1)
  done;
  c

let[@inline] mem (xs : string array) (x : string) =
  let r = ref false in
  for i = 0 to Array.length xs - 1 do
    if Array.unsafe_get xs i = x then r := true
  done;
  !r

let[@inline] involves (a : aspect) (b : string) = a.body1 = b || a.body2 = b

(* Order-preserving filters (count, then fill), one per predicate: a predicate passed as a
   closure would make Melange route every call through its currying runtime. *)
let filter_by_type (aspects : aspect array) (types : string array) =
  let n = Array.length aspects in
  let k = ref 0 in
  for i = 0 to n - 1 do
    if mem types (Array.unsafe_get aspects i).type_ then incr k
  done;
  let out = Array.make !k (Obj.magic 0) in
  let k = ref 0 in
  for i = 0 to n - 1 do
    let a = Array.unsafe_get aspects i in
    if mem types a.type_ then begin
      Array.unsafe_set out !k a;
      incr k
    end
  done;
  out

let filter_by_body (aspects : aspect array) (b : string) =
  let n = Array.length aspects in
  let k = ref 0 in
  for i = 0 to n - 1 do
    if involves (Array.unsafe_get aspects i) b then incr k
  done;
  let out = Array.make !k (Obj.magic 0) in
  let k = ref 0 in
  for i = 0 to n - 1 do
    let a = Array.unsafe_get aspects i in
    if involves a b then begin
      Array.unsafe_set out !k a;
      incr k
    end
  done;
  out

(** Index of the first aspect involving [b] (the strongest when sorted), or -1. *)
let strongest_index (aspects : aspect array) (b : string) =
  let r = ref (-1) in
  for i = Array.length aspects - 1 downto 0 do
    if involves (Array.unsafe_get aspects i) b then r := i
  done;
  !r

let[@inline] two_digits n = if n < 10 then "0" ^ string_of_int n else string_of_int n

(** Main's [formatAspect]: [Body1 sym Body2 (D°MM', S%, applying, out-of-sign)]. *)
let format_aspect null (a : aspect) =
  let deg = Float.floor a.deviation in
  let min = int_of_float (round_half_up ((a.deviation -. deg) *. 60.0)) in
  let applying =
    if is_null null a.isApplying then ""
    else if (Obj.magic a.isApplying : bool) then ", applying"
    else ", separating"
  in
  a.body1 ^ " " ^ a.symbol ^ " " ^ a.body2 ^ " ("
  ^ string_of_int (int_of_float deg)
  ^ {js|°|js} ^ two_digits min ^ "', "
  ^ string_of_int (int_of_float a.strength)
  ^ "%" ^ applying
  ^ (if a.isOutOfSign then ", out-of-sign" else "")
  ^ ")"

(* ---- Patterns: Spec.Aspects.GrandTrine, TSquare, GrandCross, Yod, Kite, MysticRectangle ----
   The detectors work on integer body ids: every body name is interned once per call (string
   equality, as main compares names), and the aspects are bucketed by type in input order. All
   iteration orders are main's, so the patterns, their order and their aspects are identical. *)

type pattern = {
  type_ : string; [@mel.as "type"]
  bodies : string array;
  aspects : aspect array;
  description : string;
}

let pattern_names =
  [| "T-Square"; "Grand Trine"; "Grand Cross"; "Yod"; "Kite"; "Mystic Rectangle"; "Stellium" |]

let pattern_keys =
  [| "TSquare"; "GrandTrine"; "GrandCross"; "Yod"; "Kite"; "MysticRectangle"; "Stellium" |]

let join (xs : string array) sep =
  let n = Array.length xs in
  if n = 0 then ""
  else begin
    let s = ref (Array.unsafe_get xs 0) in
    for i = 1 to n - 1 do
      s := !s ^ sep ^ Array.unsafe_get xs i
    done;
    !s
  end

(* Type buckets used by the patterns. *)
let s_conj = 0
let s_sext = 1
let s_square = 2
let s_trine = 3
let s_opp = 4
let s_qx = 5

let slot_of (t : string) =
  match t with
  | "conjunction" -> 0
  | "sextile" -> 1
  | "square" -> 2
  | "trine" -> 3
  | "opposition" -> 4
  | "quincunx" -> 5
  | _ -> 6

type index = {
  src : aspect array;
  data : int array;
      (** per position (positions grouped by bucket, input order inside): index in [src], body id of
          [body1], body id of [body2] *)
  names : string array;  (** id → name *)
  count : int;  (** number of ids *)
  start : int array;  (** bucket [s] holds positions [start.(s) .. start.(s+1) - 1] *)
}

let find_name (names : string array) m (x : string) =
  let r = ref m and i = ref 0 in
  while !i < m do
    if Array.unsafe_get names !i = x then begin
      r := !i;
      i := m
    end
    else incr i
  done;
  !r

let[@inline] wanted mask (a : aspect) =
  let s = slot_of a.type_ in
  if s < 6 && mask land (1 lsl s) <> 0 then s else 6

(* [mask]: the buckets a detector reads; only their aspects are indexed and their bodies
   interned. [start.(8 + s)] is the fill cursor of bucket [s] while building. *)
let index (src : aspect array) mask =
  let n = Array.length src in
  let start = Array.make 16 0 in
  let slot = Array.make n 6 in
  for k = 0 to n - 1 do
    let s = wanted mask (Array.unsafe_get src k) in
    Array.unsafe_set slot k s;
    Array.unsafe_set start (s + 1) (Array.unsafe_get start (s + 1) + 1)
  done;
  for s = 1 to 7 do
    let v = Array.unsafe_get start s + Array.unsafe_get start (s - 1) in
    Array.unsafe_set start s v;
    Array.unsafe_set start (8 + s) v
  done;
  let r = Array.unsafe_get start 6 in
  let data = Array.make (3 * r) 0 in
  let names = Array.make ((2 * r) + 1) "" in
  let m = ref 0 in
  for k = 0 to n - 1 do
    let s = Array.unsafe_get slot k in
    if s < 6 then begin
      let a = Array.unsafe_get src k in
      let pos = Array.unsafe_get start (8 + s) in
      Array.unsafe_set start (8 + s) (pos + 1);
      let x = find_name names !m a.body1 in
      if x = !m then begin
        Array.unsafe_set names x a.body1;
        incr m
      end;
      let y = find_name names !m a.body2 in
      if y = !m then begin
        Array.unsafe_set names y a.body2;
        incr m
      end;
      Array.unsafe_set data (3 * pos) k;
      Array.unsafe_set data ((3 * pos) + 1) x;
      Array.unsafe_set data ((3 * pos) + 2) y
    end
  done;
  { src; data; names; count = !m; start }

let[@inline] size ix s = Array.unsafe_get ix.start (s + 1) - Array.unsafe_get ix.start s
let[@inline] nth ix s i = Array.unsafe_get ix.start s + i
let[@inline] p1 ix k = Array.unsafe_get ix.data ((3 * k) + 1)
let[@inline] p2 ix k = Array.unsafe_get ix.data ((3 * k) + 2)
let[@inline] other_id ix k v = if p1 ix k = v then p2 ix k else p1 ix k
let[@inline] name ix v = Array.unsafe_get ix.names v
let[@inline] asp ix k = Array.unsafe_get ix.src (Array.unsafe_get ix.data (3 * k))

(** First aspect (position) of bucket [s] between bodies [x] and [y] in either order, or -1. *)
let between ix s x y =
  let r = ref (-1) and k = ref (Array.unsafe_get ix.start s) in
  let e = Array.unsafe_get ix.start (s + 1) in
  while !k < e do
    let p = p1 ix !k and q = p2 ix !k in
    if (p = x && q = y) || (p = y && q = x) then begin
      r := !k;
      k := e
    end
    else incr k
  done;
  !r

(* Body multisets already listed (main compares sorted copies). Up to four ids, -1 = absent. *)
type key = { k1 : int; k2 : int; k3 : int; k4 : int }

let[@inline] imin (a : int) b = if a < b then a else b
let[@inline] imax (a : int) b = if a > b then a else b

let key3 a b c =
  let lo = imin a (imin b c) and hi = imax a (imax b c) in
  { k1 = lo; k2 = a + b + c - lo - hi; k3 = hi; k4 = -1 }

let key4 a b c d =
  let l1 = imin a b and h1 = imax a b and l2 = imin c d and h2 = imax c d in
  let m1 = imax l1 l2 and m2 = imin h1 h2 in
  { k1 = imin l1 l2; k2 = imin m1 m2; k3 = imax m1 m2; k4 = imax h1 h2 }

let rec listed (k : key) = function
  | [] -> false
  | (x : key) :: rest -> (x.k1 = k.k1 && x.k2 = k.k2 && x.k3 = k.k3 && x.k4 = k.k4) || listed k rest

let rec length n = function [] -> n | _ :: rest -> length (n + 1) rest

let to_array (l : 'a list) : 'a array =
  let n = length 0 l in
  let out = Array.make n (Obj.magic 0) in
  let rec fill i = function
    | [] -> ()
    | x :: rest ->
        Array.unsafe_set out i x;
        fill (i - 1) rest
  in
  fill (n - 1) l;
  out

(** Base aspect (opposition / sextile) with arms (squares / quincunxes) from both ends to one apex:
    main's [detectTSquare] and [detectYod]. The first arm from the second end is the first one
    main's inner loop accepts; later ones repeat the same bodies and are dropped by its duplicate
    check. *)
let apex_patterns ix yod =
  let base = if yod then s_sext else s_opp and arm = if yod then s_qx else s_square in
  let acc = ref [] and keys = ref [] in
  for o = 0 to size ix base - 1 do
    let k = nth ix base o in
    let a = p1 ix k and b = p2 ix k in
    for p = 0 to size ix arm - 1 do
      let k1 = nth ix arm p in
      if p1 ix k1 = a || p2 ix k1 = a then begin
        let apex = other_id ix k1 a in
        if apex <> a && apex <> b then begin
          let k2 = between ix arm b apex in
          if k2 >= 0 then begin
            let key = key3 a b apex in
            if not (listed key !keys) then begin
              keys := key :: !keys;
              let na = name ix a and nb = name ix b and nx = name ix apex in
              acc :=
                {
                  type_ = (if yod then "Yod" else "T-Square");
                  bodies = [| na; nb; nx |];
                  aspects = [| asp ix k; asp ix k1; asp ix k2 |];
                  description =
                    (if yod then "Yod with " ^ nx ^ " as apex (Finger of God)"
                     else "T-Square with " ^ nx ^ " as apex, " ^ na ^ "-" ^ nb ^ " opposition");
                }
                :: !acc
            end
          end
        end
      end
    done
  done;
  to_array !acc

let t_squares ix = apex_patterns ix false
let yods ix = if size ix s_sext < 1 || size ix s_qx < 2 then [||] else apex_patterns ix true

(* Bodies of bucket [s] in order of first appearance (main's Set of trine / conjunction bodies). *)
let bodies_of ix s =
  let m = ix.count in
  let mark = Array.make m false in
  let ord = Array.make m 0 in
  let c = ref 0 in
  for i = 0 to size ix s - 1 do
    let k = nth ix s i in
    let x = p1 ix k and y = p2 ix k in
    if not (Array.unsafe_get mark x) then begin
      Array.unsafe_set mark x true;
      Array.unsafe_set ord !c x;
      incr c
    end;
    if not (Array.unsafe_get mark y) then begin
      Array.unsafe_set mark y true;
      Array.unsafe_set ord !c y;
      incr c
    end
  done;
  (ord, !c)

type trine = { x : int; y : int; z : int; ab : int; bc : int; ac : int }

(** Main's [detectGrandTrine] on ids: every triple i < j < k of trine bodies pairwise in trine. *)
let grand_trines ix =
  if size ix s_trine < 3 then [||]
  else begin
    let ord, m = bodies_of ix s_trine in
    (* first trine between the i-th and j-th trine body ([between], as a table: filled from the
       back so the earliest trine wins) *)
    let local = Array.make ix.count 0 in
    for i = 0 to m - 1 do
      Array.unsafe_set local (Array.unsafe_get ord i) i
    done;
    let first = Array.make (m * m) (-1) in
    for t = size ix s_trine - 1 downto 0 do
      let k = nth ix s_trine t in
      let x = Array.unsafe_get local (p1 ix k) and y = Array.unsafe_get local (p2 ix k) in
      Array.unsafe_set first ((x * m) + y) k;
      Array.unsafe_set first ((y * m) + x) k
    done;
    let found = ref [] in
    for i = 0 to m - 3 do
      for j = i + 1 to m - 2 do
        let a = Array.unsafe_get ord i and b = Array.unsafe_get ord j in
        let ab = Array.unsafe_get first ((i * m) + j) in
        if ab >= 0 then
          for k = j + 1 to m - 1 do
            let c = Array.unsafe_get ord k in
            let bc = Array.unsafe_get first ((j * m) + k) in
            if bc >= 0 then begin
              let ac = Array.unsafe_get first ((i * m) + k) in
              if ac >= 0 then found := { x = a; y = b; z = c; ab; bc; ac } :: !found
            end
          done
      done
    done;
    to_array !found
  end

let trine_patterns ix (gts : trine array) : pattern array =
  let out = Array.make (Array.length gts) (Obj.magic 0) in
  for i = 0 to Array.length gts - 1 do
    let g = Array.unsafe_get gts i in
    let a = name ix g.x and b = name ix g.y and c = name ix g.z in
    Array.unsafe_set out i
      {
        type_ = "Grand Trine";
        bodies = [| a; b; c |];
        aspects = [| asp ix g.ab; asp ix g.bc; asp ix g.ac |];
        description = "Grand Trine: " ^ a ^ ", " ^ b ^ ", " ^ c;
      }
  done;
  out

let[@inline] shares ix k l =
  let a = p1 ix k and b = p2 ix k and c = p1 ix l and d = p2 ix l in
  a = c || a = d || b = c || b = d

(** Main's [detectGrandCross]: two oppositions on disjoint pairs and all four squares. *)
let grand_crosses ix =
  let no = size ix s_opp in
  if size ix s_square < 4 || no < 2 then [||]
  else begin
    let acc = ref [] in
    for i = 0 to no - 1 do
      for j = i + 1 to no - 1 do
        let o1 = nth ix s_opp i and o2 = nth ix s_opp j in
        if not (shares ix o1 o2) then begin
          let a = p1 ix o1 and b = p2 ix o1 and c = p1 ix o2 and d = p2 ix o2 in
          let s1 = between ix s_square a c and s2 = between ix s_square a d in
          let s3 = between ix s_square b c and s4 = between ix s_square b d in
          if s1 >= 0 && s2 >= 0 && s3 >= 0 && s4 >= 0 then begin
            let bodies = [| name ix a; name ix b; name ix c; name ix d |] in
            acc :=
              {
                type_ = "Grand Cross";
                bodies;
                aspects = [| asp ix o1; asp ix o2; asp ix s1; asp ix s2; asp ix s3; asp ix s4 |];
                description = "Grand Cross: " ^ join bodies ", ";
              }
              :: !acc
          end
        end
      done
    done;
    to_array !acc
  end

(** Main's kites: for each vertex of each grand trine, the first opposition to a body outside the
    trine, then sextiles from that tail to the other two vertices. *)
let kites ix (gts : trine array) =
  let acc = ref [] in
  for g = 0 to Array.length gts - 1 do
    let gt = Array.unsafe_get gts g in
    for v = 0 to 2 do
      let vertex = if v = 0 then gt.x else if v = 1 then gt.y else gt.z in
      let found = ref (-1) and o = ref 0 in
      while !o < size ix s_opp do
        let k = nth ix s_opp !o in
        if p1 ix k = vertex || p2 ix k = vertex then begin
          let t = other_id ix k vertex in
          if t <> gt.x && t <> gt.y && t <> gt.z then begin
            found := k;
            o := size ix s_opp
          end
          else incr o
        end
        else incr o
      done;
      if !found >= 0 then begin
        let opp = !found in
        let tail = other_id ix opp vertex in
        let v1 = if v = 0 then gt.y else gt.x and v2 = if v = 2 then gt.y else gt.z in
        let x1 = between ix s_sext tail v1 and x2 = between ix s_sext tail v2 in
        if x1 >= 0 && x2 >= 0 then
          acc :=
            {
              type_ = "Kite";
              bodies = [| name ix gt.x; name ix gt.y; name ix gt.z; name ix tail |];
              aspects =
                [| asp ix gt.ab; asp ix gt.bc; asp ix gt.ac; asp ix opp; asp ix x1; asp ix x2 |];
              description =
                "Kite with " ^ name ix tail ^ " as tail, " ^ name ix vertex ^ " opposite";
            }
            :: !acc
      end
    done
  done;
  to_array !acc

(** Main's [detectMysticRectangle]: both diagonal assignments per pair of disjoint oppositions; the
    second is skipped when the same four bodies are already listed. *)
let mystic_rectangles ix =
  let no = size ix s_opp in
  if no < 2 || size ix s_trine < 2 || size ix s_sext < 2 then [||]
  else begin
    let acc = ref [] and keys = ref [] in
    let push o1 o2 t1 t2 x1 x2 a b c d =
      let bodies = [| name ix a; name ix b; name ix c; name ix d |] in
      keys := key4 a b c d :: !keys;
      acc :=
        {
          type_ = "Mystic Rectangle";
          bodies;
          aspects = [| asp ix o1; asp ix o2; asp ix t1; asp ix t2; asp ix x1; asp ix x2 |];
          description = "Mystic Rectangle: " ^ join bodies ", ";
        }
        :: !acc
    in
    for i = 0 to no - 1 do
      for j = i + 1 to no - 1 do
        let o1 = nth ix s_opp i and o2 = nth ix s_opp j in
        if not (shares ix o1 o2) then begin
          let a = p1 ix o1 and b = p2 ix o1 and c = p1 ix o2 and d = p2 ix o2 in
          let t1a = between ix s_trine a c and t1b = between ix s_trine b d in
          if t1a >= 0 && t1b >= 0 then begin
            let x1 = between ix s_sext a d and x2 = between ix s_sext b c in
            if x1 >= 0 && x2 >= 0 then push o1 o2 t1a t1b x1 x2 a b c d
          end;
          let t2a = between ix s_trine a d and t2b = between ix s_trine b c in
          if t2a >= 0 && t2b >= 0 then begin
            let x1 = between ix s_sext a c and x2 = between ix s_sext b d in
            if x1 >= 0 && x2 >= 0 && not (listed (key4 a b c d) !keys) then
              push o1 o2 t2a t2b x1 x2 a b c d
          end
        end
      done
    done;
    to_array !acc
  end

(** Main's [detectStellium]: connected components (breadth first from each body in order of first
    appearance) of three or more bodies in the conjunction graph. *)
let stelliums ix =
  let nc = size ix s_conj in
  if nc < 2 then [||]
  else begin
    let ord, m = bodies_of ix s_conj in
    let total = ix.count in
    let comp = Array.make total (-1) in
    let queue = Array.make ((2 * nc) + 1) 0 in
    let members = Array.make m 0 in
    let acc = ref [] in
    for st = 0 to m - 1 do
      let start = Array.unsafe_get ord st in
      if Array.unsafe_get comp start < 0 then begin
        let head = ref 0 and tail = ref 1 and size = ref 0 in
        Array.unsafe_set queue 0 start;
        while !head < !tail do
          let u = Array.unsafe_get queue !head in
          incr head;
          if Array.unsafe_get comp u < 0 then begin
            Array.unsafe_set comp u st;
            Array.unsafe_set members !size u;
            incr size;
            for t = 0 to nc - 1 do
              let k = nth ix s_conj t in
              if p1 ix k = u || p2 ix k = u then begin
                let v = other_id ix k u in
                if Array.unsafe_get comp v < 0 then begin
                  Array.unsafe_set queue !tail v;
                  incr tail
                end
              end
            done
          end
        done;
        let size = !size in
        if size >= 3 then begin
          let bodies = Array.make size "" in
          for i = 0 to size - 1 do
            Array.unsafe_set bodies i (name ix (Array.unsafe_get members i))
          done;
          let cnt = ref 0 in
          for t = 0 to nc - 1 do
            let k = nth ix s_conj t in
            if Array.unsafe_get comp (p1 ix k) = st && Array.unsafe_get comp (p2 ix k) = st then
              incr cnt
          done;
          let asps = Array.make !cnt (Obj.magic 0) in
          let c = ref 0 in
          for t = 0 to nc - 1 do
            let k = nth ix s_conj t in
            if Array.unsafe_get comp (p1 ix k) = st && Array.unsafe_get comp (p2 ix k) = st then begin
              Array.unsafe_set asps !c (asp ix k);
              incr c
            end
          done;
          acc :=
            {
              type_ = "Stellium";
              bodies;
              aspects = asps;
              description =
                "Stellium: " ^ string_of_int size ^ " planets conjunct (" ^ join bodies ", " ^ ")";
            }
            :: !acc
        end
      end
    done;
    to_array !acc
  end

let bit s = 1 lsl s

let detect_t_square (aspects : aspect array) =
  t_squares (index aspects (bit s_opp lor bit s_square))

let detect_yod (aspects : aspect array) = yods (index aspects (bit s_sext lor bit s_qx))

let detect_grand_trine (aspects : aspect array) =
  let ix = index aspects (bit s_trine) in
  trine_patterns ix (grand_trines ix)

let detect_grand_cross (aspects : aspect array) =
  grand_crosses (index aspects (bit s_opp lor bit s_square))

let detect_kite (aspects : aspect array) =
  let ix = index aspects (bit s_trine lor bit s_opp lor bit s_sext) in
  kites ix (grand_trines ix)

let detect_mystic_rectangle (aspects : aspect array) =
  mystic_rectangles (index aspects (bit s_opp lor bit s_trine lor bit s_sext))

let detect_stellium (aspects : aspect array) = stelliums (index aspects (bit s_conj))

let append (parts : pattern array array) =
  let n = ref 0 in
  for i = 0 to Array.length parts - 1 do
    n := !n + Array.length (Array.unsafe_get parts i)
  done;
  let out = Array.make !n (Obj.magic 0) in
  let k = ref 0 in
  for i = 0 to Array.length parts - 1 do
    let p = Array.unsafe_get parts i in
    for j = 0 to Array.length p - 1 do
      Array.unsafe_set out !k (Array.unsafe_get p j);
      incr k
    done
  done;
  out

(** Main's [findPatterns]: grand crosses, kites, mystic rectangles, grand trines, T-squares, yods,
    stelliums, in that order; one index and one set of grand trines for all of them. *)
let find_patterns (aspects : aspect array) =
  let ix = index aspects 63 in
  let gts = grand_trines ix in
  append
    [|
      grand_crosses ix;
      kites ix gts;
      mystic_rectangles ix;
      trine_patterns ix gts;
      t_squares ix;
      yods ix;
      stelliums ix;
    |]

(** Main's [getPatternSummary] as counts per pattern type index. *)
let pattern_counts (patterns : pattern array) =
  let c = Array.make 7 0 in
  for i = 0 to Array.length patterns - 1 do
    let t = (Array.unsafe_get patterns i).type_ in
    for j = 0 to 6 do
      if Array.unsafe_get pattern_names j = t then Array.unsafe_set c j (Array.unsafe_get c j + 1)
    done
  done;
  c

let format_pattern (p : pattern) = p.type_ ^ ": " ^ join p.bodies " - "
