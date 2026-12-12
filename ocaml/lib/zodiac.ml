let names =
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

let check_longitude longitude =
  if not (Float.is_finite longitude) then invalid_arg "Invalid longitude"

let sign longitude =
  check_longitude longitude;
  Angular_geometry.sign_of_principal (Angular_geometry.principal longitude)

let sign_name longitude = names.(sign longitude)

let local_degree longitude =
  let r = mod_float longitude 30. in
  (* If the negative remainder rounds up to 30, stay inside the sign. *)
  if r < 0. then min 0x1.dffffffffffffp+4 (30. +. r) else abs_float r

let degree_in_sign longitude =
  check_longitude longitude;
  local_degree longitude

type planet =
  [ `Sun | `Moon | `Mercury | `Venus | `Mars | `Jupiter | `Saturn | `Uranus | `Neptune | `Pluto ]

type info = {
  sign : int;
  name : string;
  symbol : string;
  element : [ `Fire | `Earth | `Air | `Water ];
  modality : [ `Cardinal | `Fixed | `Mutable ];
  polarity : [ `Positive | `Negative ];
  ruler : planet;
  traditional_ruler : planet; [@mel.as "traditionalRuler"]
  modern_ruler : planet option; [@mel.as "modernRuler"]
  start_degree : int; [@mel.as "startDegree"]
  end_degree : int; [@mel.as "endDegree"]
}

let make_info i =
  if i < 0 || i >= 12 then invalid_arg "Invalid sign";
  let traditional =
    [|
      `Mars;
      `Venus;
      `Mercury;
      `Moon;
      `Sun;
      `Mercury;
      `Venus;
      `Mars;
      `Jupiter;
      `Saturn;
      `Saturn;
      `Jupiter;
    |].(i)
  in
  let modern =
    match i with 7 -> Some `Pluto | 10 -> Some `Uranus | 11 -> Some `Neptune | _ -> None
  in
  {
    sign = i;
    name = names.(i);
    symbol =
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
      |].(i);
    element = [| `Fire; `Earth; `Air; `Water |].(i mod 4);
    modality = [| `Cardinal; `Fixed; `Mutable |].(i mod 3);
    polarity = (if i mod 2 = 0 then `Positive else `Negative);
    ruler = Option.value modern ~default:traditional;
    traditional_ruler = traditional;
    modern_ruler = modern;
    start_degree = 30 * i;
    end_degree = 30 * (i + 1);
  }

let catalogue = Array.init 12 make_info
let info i = if i < 0 || i > 11 then invalid_arg "Invalid sign" else catalogue.(i)

type position = {
  sign : int;
  sign_name : string; [@mel.as "signName"]
  longitude : float;
  degree_in_sign : float; [@mel.as "degreeInSign"]
  degree : int;
  minute : int;
  second : int;
  formatted : string;
}

let padded = Array.init 100 (fun n -> if n < 10 then "0" ^ string_of_int n else string_of_int n)
let two n = padded.(n)
let degrees = Array.init 30 (fun n -> string_of_int n ^ {js|°|js})
let minutes = Array.init 60 (fun n -> two n ^ "'")
let seconds = Array.init 60 (fun n -> two n ^ "\" ")
let dms degree minute second = degrees.(degree) ^ minutes.(minute) ^ two second ^ "\""

let position longitude =
  check_longitude longitude;
  let r = if abs_float longitude < 360. then longitude else mod_float longitude 360. in
  let sign = Angular_geometry.sign_of_principal (Angular_geometry.short_arc r) in
  let base = float (sign * 30) in
  (* Subtract on the input side of zero. Adding 360 first can round a negative
     remainder onto the next cusp. *)
  let degree_in_sign =
    abs_float (min 0x1.dffffffffffffp+4 (if r < 0. then r -. (base -. 360.) else r -. base))
  in
  let wrapped = if r < 0. then r +. 360. else r in
  let upper = base +. 30. in
  (* Each positive sign boundary lies strictly between powers of two. This
     subtraction rounds to its immediate binary64 predecessor on both targets. *)
  let longitude = if wrapped >= upper then upper -. (upper *. 0x1p-53) else abs_float wrapped in
  let degree = int_of_float degree_in_sign in
  let m = (degree_in_sign -. float degree) *. 60. in
  let minute = int_of_float m in
  let second = min 59 (int_of_float (floor (((m -. float minute) *. 60.) +. 0.5))) in
  (* These indexes were decomposed above from a finite longitude into
     sign [0,11], degree [0,29], and minute/second [0,59]. *)
  let sign_name = Array.unsafe_get names sign in
  let formatted =
    Array.unsafe_get degrees degree ^ Array.unsafe_get minutes minute
    ^ Array.unsafe_get seconds second ^ sign_name
  in
  { sign; sign_name; longitude; degree_in_sign; degree; minute; second; formatted }

let format ?(seconds = true) ?(with_sign = true) ?(symbol = false) ?(decimal = false) p =
  let text =
    if decimal then
      (* Work in quarter degrees before rounding the remainder to hundredths.
       Reducing before scaling keeps values adjacent to a half-cent distinct. *)
      let quarters = p.degree_in_sign *. 4. in
      let q = int_of_float quarters in
      let rem = quarters -. float q in
      let f = rem *. 25. in
      let whole = int_of_float f in
      let half = float whole +. 0.5 in
      (* At a rounded tie compare 25*rem exactly as 16*rem + 8*rem + rem.
       The subtractions of near-equal binary numbers are exact. *)
      let up =
        if f = half then (rem *. 16.) -. half +. (rem *. 8.) +. rem >= 0. else f > half
      in
      let cents = (q * 25) + whole + if up then 1 else 0 in
      string_of_int (cents / 100) ^ "." ^ two (cents mod 100) ^ {js|°|js}
    else if seconds then dms p.degree p.minute p.second
    else string_of_int p.degree ^ {js|°|js} ^ two p.minute ^ "'"
  in
  if not with_sign then text
  else text ^ " " ^ if symbol then (info p.sign).symbol else p.sign_name

let exaltation = function
  | `Sun -> Some (0, 19)
  | `Moon -> Some (1, 3)
  | `Mercury -> Some (5, 15)
  | `Venus -> Some (11, 27)
  | `Mars -> Some (9, 28)
  | `Jupiter -> Some (3, 15)
  | `Saturn -> Some (6, 21)
  | `Uranus | `Neptune | `Pluto -> None

let is_ruler p i =
  let s = info i in
  p = s.ruler || p = s.traditional_ruler

let opposite i = if i < 6 then i + 6 else i - 6

let is_detriment p i =
  ignore (info i);
  is_ruler p (opposite i)

let is_exalted p i =
  ignore (info i);
  match exaltation p with Some (s, _) -> i = s | None -> false

let is_fall p i =
  ignore (info i);
  match exaltation p with Some (s, _) -> i = opposite s | None -> false

type dignity = {
  planet : planet;
  sign : int;
  state : [ `Domicile | `Exaltation | `Detriment | `Fall | `Peregrine ];
  strength : int;
  description : string;
  exaltation_degree : int option; [@mel.as "exaltationDegree"]
}

let dignity_strength = function
  | `Domicile -> 5
  | `Detriment -> -5
  | `Exaltation -> 4
  | `Fall -> -4
  | `Peregrine -> 0

let dignity ?degree planet sign =
  let s = info sign in
  let state, phrase, exaltation_degree =
    if is_ruler planet sign then (`Domicile, " rules " ^ s.name, None)
    else if is_detriment planet sign then
      (`Detriment, " in detriment (opposite " ^ names.(opposite sign) ^ ")", None)
    else
      match exaltation planet with
      | Some (i, d) when i = sign ->
          let suffix =
            match degree with
            | Some x when floor x = float d ->
                " at exact degree (" ^ string_of_int d ^ {js|°)|js}
            | _ -> ""
          in
          (`Exaltation, " exalted in " ^ s.name ^ suffix, Some d)
      | Some (i, _) when opposite i = sign ->
          (`Fall, " in fall (opposite " ^ names.(i) ^ ")", None)
      | _ -> (`Peregrine, " peregrine in " ^ s.name, None)
  in
  {
    planet;
    sign;
    state;
    strength = dignity_strength state;
    description = Body_catalog.body_name (planet :> Body_catalog.body) ^ phrase;
    exaltation_degree;
  }

let planet_symbol : planet -> string = function
  | `Sun -> {js|☉|js}
  | `Moon -> {js|☽|js}
  | `Mercury -> {js|☿|js}
  | `Venus -> {js|♀|js}
  | `Mars -> {js|♂|js}
  | `Jupiter -> {js|♃|js}
  | `Saturn -> {js|♄|js}
  | `Uranus -> {js|♅|js}
  | `Neptune -> {js|♆|js}
  | `Pluto -> {js|♇|js}
