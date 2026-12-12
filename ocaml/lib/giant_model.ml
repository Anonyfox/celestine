let decode data : Barycentric_series.orders * Barycentric_series.band array =
  let read = Packed_integers.reader ~radix:32 data (ref 0) in
  let next () = (read () [@u]) in
  let count = int_of_float (next ()) in
  let width = 3 * int_of_float (next ()) in
  let terms = int_of_float (next ()) in
  let waves =
    Array.init (7 * terms) (fun i ->
        let n = next () in
        if i mod 7 = 0 then n /. 1e8 else n)
  in
  (* Equal-duration Chebyshev patches meet in value and derivative. Restore
     the two missing modes per axis in exact nano-AU before scaling once.
     OrbitKernel.join, endpoint_step, join_exact and join_index. *)
  let patches = Array.init count (fun _ -> [| Array.make width 0. |]) in
  for patch = 0 to count - 1 do
    let row = patches.(patch).(0) in
    for i = if patch = 0 then 0 else 6 to width - 1 do
      Array.unsafe_set row i (next ())
    done;
    if patch > 0 then
      let previous = patches.(patch - 1).(0) in
      for axis = 0 to 2 do
        let value = ref 0. and slope = ref 0. in
        for k = 0 to (width / 3) - 1 do
          let i = (3 * k) + axis in
          let a = Array.unsafe_get previous i and raw = Array.unsafe_get row i in
          let b = if k land 1 = 0 then raw else -.raw in
          value := !value +. (a -. b);
          slope := !slope +. (float (k * k) *. (a +. b))
        done;
        Array.unsafe_set row (axis + 3) !slope;
        Array.unsafe_set row axis (!value +. !slope)
      done
  done;
  Array.iter
    (fun patch ->
      let row = patch.(0) in
      for i = 0 to width - 1 do
        Array.unsafe_set row i (Array.unsafe_get row i *. 1e-9)
      done)
    patches;
  ([| ([||], waves) |], [| { Barycentric_series.carrier = 0.; patches } |])

let jupiter = lazy (decode Giant_state_data.jupiter)
let saturn = lazy (decode Giant_state_data.saturn)
