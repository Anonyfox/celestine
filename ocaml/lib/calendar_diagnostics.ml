(* Match ECMAScript's shortest round-tripping decimal, including its fixed vs
   scientific thresholds. This slow path is for diagnostics only. *)
let shortest x =
  let power_of_two = fst (Float.frexp x) = 0.5 in
  let candidate precision =
    let s = Printf.sprintf "%.*e" (precision - 1) x in
    if float_of_string s = x then Some s
    else if power_of_two then begin
      (* At a power of two the upper rounding interval is wider. The nearest
         decimal can miss the lower endpoint while the next larger one fits. *)
      let exponent = String.index s 'e' in
      let digits = String.sub s 0 exponent |> String.split_on_char '.' |> String.concat "" in
      let shift =
        int_of_string (String.sub s (exponent + 1) (String.length s - exponent - 1))
        - precision + 1
      in
      let higher = Int64.succ (Int64.of_string digits) |> Int64.to_string in
      let alternative = higher ^ "e" ^ string_of_int shift in
      if float_of_string alternative = x then Some alternative else None
    end
    else None
  in
  (* High-precision inputs usually need 16 or 17 digits. Keep a known
     round-trip as the upper bound so a successful format is never repeated. *)
  let rec shorten low high best =
    if low = high then best
    else
      let mid = (low + high) / 2 in
      match candidate mid with
      | None -> shorten (mid + 1) high best
      | Some s -> shorten low mid s
  in
  match candidate 16 with
  | None -> Printf.sprintf "%.16e" x (* 17 significant digits round-trip every binary64. *)
  | Some at_16 -> ( match candidate 15 with None -> at_16 | Some at_15 -> shorten 1 15 at_15)

let finite_positive x =
  let s = shortest x in
  let e = String.index s 'e' in
  let mantissa = String.sub s 0 e in
  let point = Option.value (String.index_opt mantissa '.') ~default:e in
  let decimal = point + int_of_string (String.sub s (e + 1) (String.length s - e - 1)) in
  let digits = String.concat "" (String.split_on_char '.' mantissa) in
  let rec trim n = if n > 1 && digits.[n - 1] = '0' then trim (n - 1) else n in
  let digits = String.sub digits 0 (trim (String.length digits)) in
  let n = String.length digits in
  if decimal <= -6 || decimal > 21 then
    let tail = if n = 1 then "" else "." ^ String.sub digits 1 (n - 1) in
    String.sub digits 0 1 ^ tail ^ "e"
    ^ (if decimal > 0 then "+" else "")
    ^ string_of_int (decimal - 1)
  else if decimal <= 0 then "0." ^ String.make (-decimal) '0' ^ digits
  else if decimal >= n then digits ^ String.make (decimal - n) '0'
  else String.sub digits 0 decimal ^ "." ^ String.sub digits decimal (n - decimal)

let to_string x =
  if Float.is_nan x then "NaN"
  else if x = infinity then "Infinity"
  else if x = neg_infinity then "-Infinity"
  else if x = 0. then "0"
  else if x < 0. then "-" ^ finite_positive (-.x)
  else finite_positive x

(* ECMAScript toFixed(6) rounds the positive magnitude upward at a tie.
   TimeDiagnostics.fixed_units identifies exactly the ties rounded downward
   by the native nearest-even decimal formatter. The last digit is then even,
   so the correction never carries. *)
let fixed_six x =
  if not (abs_float x < 1e21) then to_string x
  else
    let text = Printf.sprintf "%.6f" (if x = 0. then 0. else x) in
    if mod_float (abs_float x *. 128.) 4. <> 1. then text
    else
      let buf = Bytes.of_string text in
      let last = Bytes.length buf - 1 in
      Bytes.set buf last (Char.chr (Char.code (Bytes.get buf last) + 1));
      Bytes.unsafe_to_string buf

(* A nonpositive working value covers min_int without overflowing on abs.
   Each remainder is in [-9, 0]. The width pass reserves the sign and every
   digit before we fill the one private buffer from right to left. *)
let rec write_digits buffer pos x =
  let quotient = x / 10 in
  let digit = (quotient * 10) - x in
  Bytes.unsafe_set buffer pos (Char.unsafe_chr (Char.code '0' + digit));
  if quotient <> 0 then write_digits buffer (pos - 1) quotient

(* [whole] is nonpositive so it can also represent the magnitude of min_int.
   The separate sign preserves negatives between -1 and 0. *)
let fixed_message prefix ~negative ~whole ~hundredths suffix =
  let rec width x count = if x > -10 then count else width (x / 10) (count + 1) in
  let start = String.length prefix in
  let stop = start + width whole (if negative then 2 else 1) in
  let hundredth = hundredths mod 10 in
  let tail = stop + if hundredths = 0 then 0 else if hundredth = 0 then 2 else 3 in
  let out = Bytes.create (tail + String.length suffix) in
  Bytes.blit_string prefix 0 out 0 start;
  if negative then Bytes.set out start '-';
  write_digits out (stop - 1) whole;
  if hundredths <> 0 then begin
    Bytes.set out stop '.';
    Bytes.set out (stop + 1) (Char.chr (Char.code '0' + (hundredths / 10)));
    if hundredth <> 0 then Bytes.set out (stop + 2) (Char.chr (Char.code '0' + hundredth))
  end;
  if suffix <> "" then Bytes.blit_string suffix 0 out tail (String.length suffix);
  Bytes.unsafe_to_string out

let integer_message prefix n suffix =
  fixed_message prefix ~negative:(n < 0) ~whole:(if n > 0 then -n else n) ~hundredths:0 suffix

let decimal_message prefix x suffix =
  if Float.is_integer x && abs_float x < 1e9 then integer_message prefix (int_of_float x) suffix
  else if abs_float x < 1e6 then begin
    (* In this range distinct hundredths are many ulps apart. Comparing the
       reconstructed value also rejects adjacent floats and tiny nonzero inputs. *)
    let cents = int_of_float (Float.round (abs_float x *. 100.)) in
    if float_of_int cents /. 100. = abs_float x then
      fixed_message prefix ~negative:(x < 0.)
        ~whole:(-(cents / 100))
        ~hundredths:(cents mod 100) suffix
    else prefix ^ to_string x ^ suffix
  end
  else prefix ^ to_string x ^ suffix

type validation = { valid : bool; errors : string array }

let validate ?(timezone = 0.) (date : Calendar_validation.calendar) =
  let messages = ref [] in
  Calendar_validation.iter_fields
    ~integer:(fun[@u] r prefix n -> r := integer_message prefix n "" :: !r)
    ~decimal:(fun[@u] r prefix x -> r := decimal_message prefix x "" :: !r)
    ~offset:(fun[@u] r prefix x suffix -> r := decimal_message prefix x suffix :: !r)
    ~text:(fun[@u] out msg -> out := msg :: !out)
    messages date.year date.month date.day date.hour date.minute date.second timezone;
  (* Errors arrive in reverse order. Array literals avoid a second list while
     restoring reporting order for the common short results. *)
  let invalid errors = { valid = false; errors } in
  match !messages with
  | [] -> { valid = true; errors = [||] }
  | [ a ] -> invalid [| a |]
  | [ b; a ] -> invalid [| a; b |]
  | [ c; b; a ] -> invalid [| a; b; c |]
  | [ d; c; b; a ] -> invalid [| a; b; c; d |]
  | rest -> invalid (Array.of_list (List.rev rest))
