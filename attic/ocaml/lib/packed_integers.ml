(* All callers supply generated, validated printable streams. Each terminal
   occupies one of two ASCII ranges on either side of the backslash. *)
let reader ~radix data offset =
  let first = 35 + radix and terminals = 90 - radix in
  let digit i = Char.code (String.unsafe_get data i) in
  let terminal c = c - if c < 92 then first else first + 1 in
  fun[@u] () ->
    let i = !offset in
    let c = digit i in
    if c >= first then (
      offset := i + 1;
      let z = terminal c in
      float_of_int ((z lsr 1) lxor -(z land 1)))
    else
      let low = c - 35 + terminals in
      let rec more i place sum =
        let c = digit i in
        if c < first then
          more (i + 1)
            (place *. float_of_int radix)
            (sum +. (float_of_int (c - 35 + terminals) *. place))
        else (
          offset := i + 1;
          let z = sum +. (float_of_int (terminal c) *. place) in
          (* All deployed radices are even, so the first digit determines parity
             even for integers wider than a JavaScript bitwise operation. *)
          if low land 1 = 0 then z *. 0.5 else (z +. 1.) *. -0.5)
      in
      more (i + 1) (float_of_int radix) (float_of_int low)
