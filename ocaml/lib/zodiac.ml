(* Tropical zodiac: sign split, degrees/minutes/seconds, sign properties, essential dignities.
   Spec: formal/Spec/Zodiac.lean (Spec.Zodiac). Field names are the public JS names (Melange
   compiles records to plain objects with these keys). *)

(** Sign names, index = [Spec.Zodiac.signIndex] (0 Aries … 11 Pisces). *)
let sign_names =
  [|
    "Aries";
    "Taurus";
    "Gemini";
    "Cancer";
    "Leo";
    "Virgo";
    "Libra";
    "Scorpio";
    "Sagittarius";
    "Capricorn";
    "Aquarius";
    "Pisces";
  |]

(** Unicode sign symbols U+2648 … U+2653. *)
let sign_symbols =
  [|
    {js|♈|js};
    {js|♉|js};
    {js|♊|js};
    {js|♋|js};
    {js|♌|js};
    {js|♍|js};
    {js|♎|js};
    {js|♏|js};
    {js|♐|js};
    {js|♑|js};
    {js|♒|js};
    {js|♓|js};
  |]

(** [Spec.Zodiac.element], [modality], [polarity]: index = sign mod 4, 3, 2. *)
let element_names = [| "Fire"; "Earth"; "Air"; "Water" |]

let modality_names = [| "Cardinal"; "Fixed"; "Mutable" |]
let polarity_names = [| "Positive"; "Negative" |]
let element s = Array.unsafe_get element_names (s mod 4)
let modality s = Array.unsafe_get modality_names (s mod 3)
let polarity s = Array.unsafe_get polarity_names (s mod 2)

type position = {
  sign : int;
  signName : string;
  longitude : float;
  degreeInSign : float;
  degree : int;
  minute : int;
  second : int;
  formatted : string;
}

(** [Spec.Numerics.normDeg]; inputs already in [\[0, 360)] are returned unchanged, which is the
    value by [Spec.Numerics.normDeg_unique] with k = 0, and skips the remainder. *)
let[@inline] norm l = if l >= 0.0 && l < 360.0 then l else Numerics.norm_deg l

(* fl(1/30). For l in [0, 360), floor(fl(l * inv30)) is the sign: the product is monotone in l
   and equals k exactly at l = 30k and is below k + 1 at the largest double below 30(k + 1),
   which the tests check for every k, so no l is misplaced. *)
let inv30 = 1.0 /. 30.0

(* Labels of 0–59 with and without a leading zero: lookups instead of allocating number strings.
   Formatting only. *)
let two_digit =
  [|
    "00";
    "01";
    "02";
    "03";
    "04";
    "05";
    "06";
    "07";
    "08";
    "09";
    "10";
    "11";
    "12";
    "13";
    "14";
    "15";
    "16";
    "17";
    "18";
    "19";
    "20";
    "21";
    "22";
    "23";
    "24";
    "25";
    "26";
    "27";
    "28";
    "29";
    "30";
    "31";
    "32";
    "33";
    "34";
    "35";
    "36";
    "37";
    "38";
    "39";
    "40";
    "41";
    "42";
    "43";
    "44";
    "45";
    "46";
    "47";
    "48";
    "49";
    "50";
    "51";
    "52";
    "53";
    "54";
    "55";
    "56";
    "57";
    "58";
    "59";
  |]

let digits =
  [|
    "0";
    "1";
    "2";
    "3";
    "4";
    "5";
    "6";
    "7";
    "8";
    "9";
    "10";
    "11";
    "12";
    "13";
    "14";
    "15";
    "16";
    "17";
    "18";
    "19";
    "20";
    "21";
    "22";
    "23";
    "24";
    "25";
    "26";
    "27";
    "28";
    "29";
    "30";
    "31";
    "32";
    "33";
    "34";
    "35";
    "36";
    "37";
    "38";
    "39";
    "40";
    "41";
    "42";
    "43";
    "44";
    "45";
    "46";
    "47";
    "48";
    "49";
    "50";
    "51";
    "52";
    "53";
    "54";
    "55";
    "56";
    "57";
    "58";
    "59";
  |]

let[@inline] in60 n = n >= 0 && n < 60

(* [n.toString().padStart(2, "0")] for any integer (format_position takes caller objects). *)
let pad2 n =
  if in60 n then Array.unsafe_get two_digit n
  else
    let s = string_of_int n in
    if String.length s < 2 then "0" ^ s else s

let[@inline] label n = if in60 n then Array.unsafe_get digits n else string_of_int n

(** [Spec.Zodiac.signIndex], [inSign] (runtime form [Spec.Zodiac.inSign_of_rem]: [l − 30k] is exact
    by Sterbenz, so it is the exact remainder) and [Spec.Zodiac.dms]: truncated degrees and minutes,
    seconds rounded half up ([Spec.Zodiac.roundHalfUp]; [Float.round] is half away from zero, the
    same for the non-negative seconds) and clamped to 59 ([Spec.Zodiac.dms_range], [dms_error]).
    Finite input only (the binding rejects the rest). *)
let ecliptic_to_zodiac lon =
  let l = norm lon in
  let k = Float.floor (l *. inv30) in
  let x = l -. (30.0 *. k) in
  let sign = int_of_float k in
  let degree = int_of_float x in
  let mf = (x -. float_of_int degree) *. 60.0 in
  let minute = int_of_float mf in
  let s = int_of_float (Float.round ((mf -. float_of_int minute) *. 60.0)) in
  let second = if s > 59 then 59 else s in
  let name = Array.unsafe_get sign_names sign in
  {
    sign;
    signName = name;
    longitude = l;
    degreeInSign = x;
    degree;
    minute;
    second;
    formatted =
      (* degree in [0, 29], minute and second in [0, 59]: Spec.Zodiac.dms_range *)
      Array.unsafe_get digits degree ^ {js|°|js} ^ Array.unsafe_get two_digit minute ^ "'"
      ^ Array.unsafe_get two_digit second ^ "\" " ^ name;
  }

type format_options = {
  includeSeconds : bool option;
  includeSign : bool option;
  useSymbol : bool option;
  decimalDegrees : bool option;
}

(* [x.toFixed(2)] for 0 <= x < 1e6: round half up of 100x. Formatting only. *)
let fixed2 x =
  let n = int_of_float (Float.round (x *. 100.0)) in
  string_of_int (n / 100) ^ "." ^ pad2 (n mod 100)

let[@inline] flag (o : bool option) default = match o with Some b -> b | None -> default

(** Main's [formatZodiacPosition]: DMS or two decimals, then the sign name or symbol. *)
let format_position (p : position) (o : format_options option) =
  let seconds = match o with Some o -> flag o.includeSeconds true | None -> true in
  let with_sign = match o with Some o -> flag o.includeSign true | None -> true in
  let symbol = match o with Some o -> flag o.useSymbol false | None -> false in
  let decimal = match o with Some o -> flag o.decimalDegrees false | None -> false in
  let deg =
    if decimal then fixed2 p.degreeInSign ^ {js|°|js}
    else if seconds then label p.degree ^ {js|°|js} ^ pad2 p.minute ^ "'" ^ pad2 p.second ^ "\""
    else label p.degree ^ {js|°|js} ^ pad2 p.minute ^ "'"
  in
  if not with_sign then deg
  else deg ^ " " ^ if symbol then Array.unsafe_get sign_symbols p.sign else p.signName

(* ---- Essential dignities: Spec.Zodiac.rulerships, exaltation, dignity ---- *)

let planet_names =
  [| "Sun"; "Moon"; "Mercury"; "Venus"; "Mars"; "Jupiter"; "Saturn"; "Uranus"; "Neptune"; "Pluto" |]

let planet_symbols =
  [|
    {js|☉|js};
    {js|☽|js};
    {js|☿|js};
    {js|♀|js};
    {js|♂|js};
    {js|♃|js};
    {js|♄|js};
    {js|♅|js};
    {js|♆|js};
    {js|♇|js};
  |]

(** [Spec.Zodiac.rulerships]: signs ruled, in main's order (traditional first). *)
let rulerships =
  [|
    [| 4 |];
    [| 3 |];
    [| 2; 5 |];
    [| 1; 6 |];
    [| 0; 7 |];
    [| 8; 11 |];
    [| 9; 10 |];
    [| 10 |];
    [| 11 |];
    [| 7 |];
  |]

(** [Spec.Zodiac.exaltation]: sign and degree, -1 for none. *)
let exaltation_sign = [| 0; 1; 5; 11; 9; 3; 6; -1; -1; -1 |]

let exaltation_degree = [| 19; 3; 15; 27; 28; 15; 21; -1; -1; -1 |]

(** Primary ruler of each sign (modern where one exists) and the traditional ruler, as planet
    indices; [SIGN_DATA] in main. *)
let sign_ruler = [| 4; 3; 2; 1; 0; 2; 3; 9; 5; 6; 7; 8 |]

let sign_traditional_ruler = [| 4; 3; 2; 1; 0; 2; 3; 4; 5; 6; 6; 5 |]

(** Index of a planet name, -1 if unknown. *)
let planet_index (p : string) =
  let r = ref (-1) in
  for i = 9 downto 0 do
    if Array.unsafe_get planet_names i = p then r := i
  done;
  !r

(** [Spec.Zodiac.opposite]. *)
let[@inline] opposite s = (s + 6) mod 12

let rules p s =
  let r = Array.unsafe_get rulerships p in
  Array.unsafe_get r 0 = s || (Array.length r > 1 && Array.unsafe_get r 1 = s)

(** Index into [rulerships p] of the ruled sign opposite [s], or -1: [Spec.Zodiac.isDetriment]. *)
let detriment_of p s =
  let r = Array.unsafe_get rulerships p in
  if opposite (Array.unsafe_get r 0) = s then 0
  else if Array.length r > 1 && opposite (Array.unsafe_get r 1) = s then 1
  else -1

(** [Spec.Zodiac.State] names and [Spec.Zodiac.strength]. *)
let state_names = [| "Domicile"; "Exaltation"; "Peregrine"; "Detriment"; "Fall" |]

let state_strength = [| 5; 4; 0; -5; -4 |]

(** [Spec.Zodiac.dignity] as a state index into [state_names] (planet index [p], sign [s]). *)
let dignity_state p s =
  if rules p s then 0
  else if detriment_of p s >= 0 then 3
  else
    let e = Array.unsafe_get exaltation_sign p in
    if e = s then 1 else if e >= 0 && opposite e = s then 4 else 2

type dignity = { planet : string; sign : int; state : string; strength : int; description : string }

(** Main's [getPlanetaryDignity] without the [exaltationDegree] key (the binding adds it for the
    exaltation state). [p] must be a known planet index. *)
let planetary_dignity (planet : string) p s (degree : float option) =
  let st = dignity_state p s in
  let name = Array.unsafe_get sign_names s in
  let description =
    match st with
    | 0 -> planet ^ " rules " ^ name
    | 3 ->
        let r = Array.unsafe_get (Array.unsafe_get rulerships p) (detriment_of p s) in
        planet ^ " in detriment (opposite " ^ Array.unsafe_get sign_names r ^ ")"
    | 1 -> (
        let d = Array.unsafe_get exaltation_degree p in
        match degree with
        | Some x when Float.floor x = float_of_int d ->
            planet ^ " exalted in " ^ name ^ " at exact degree (" ^ string_of_int d ^ {js|°)|js}
        | _ -> planet ^ " exalted in " ^ name)
    | 4 ->
        planet ^ " in fall (opposite "
        ^ Array.unsafe_get sign_names (Array.unsafe_get exaltation_sign p)
        ^ ")"
    | _ -> planet ^ " peregrine in " ^ name
  in
  {
    planet;
    sign = s;
    state = Array.unsafe_get state_names st;
    strength = Array.unsafe_get state_strength st;
    description;
  }

let is_ruler p s = rules p s
let is_detriment p s = detriment_of p s >= 0
let is_exalted p s = Array.unsafe_get exaltation_sign p = s && s >= 0

let is_fall p s =
  let e = Array.unsafe_get exaltation_sign p in
  e >= 0 && opposite e = s
