open Time_knots_data

external rounded_product : float -> float = "%opaque"

let first = 1800.
let final_year = 2026.75
let year_index = Array.make 228 ([||], [||])

(* Rows contain UT year, offset in seconds, UT epoch JD, last representable
   JD at or before the TT cutoff, inverse slope, inverse intercept in days, forward rise
   in seconds and UT span in years. Compute the forward rise from the
   decoded endpoints to preserve the established binary64 operation order.
   Affine.decode_step, rounded_width, stored_slope and day_anchor bound
   the rounding errors. One pair of row references serves all buckets
   straddling the same knot. *)
let () =
  let year = ref first and offset = ref 13.75612436 in
  let previous = ref [||] and bucket = ref 0 in
  for i = 0 to 47 do
    let a = !offset in
    let epoch = 2451545. +. ((!year -. 2000.) *. 365.25) in
    let span = Array.unsafe_get steps (2 * i) and rise = Array.unsafe_get steps ((2 * i) + 1) in
    let slope = rise /. ((span *. 31557600.) +. rise) in
    let next = a +. rise in
    let row =
      [|
        !year;
        a;
        epoch;
        (* Affine.shifted_cutoff and nearest_cutoff: round down on the JD grid. *)
        epoch +. ((a /. 86400.) -. 0x1p-32);
        slope;
        (a -. rounded_product (a *. slope)) /. 86400.;
        next -. a;
        span;
      |]
    in
    year := !year +. span;
    offset := next;
    if i > 0 then begin
      (* Affine.bucket_table certifies the two candidate rows on both axes. *)
      let bracket = (!previous, row) in
      while !bucket < 228 && (i = 47 || 1800.125 +. float !bucket <= !year) do
        Array.unsafe_set year_index !bucket bracket;
        incr bucket
      done
    end;
    previous := row
  done
