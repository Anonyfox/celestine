open Vsop

type segment = { start_day : float; length : float; coefficients : float array }

type packed = {
  mutable decoded : segment array option array option;
  directory : int array;
  start : float;
  grain : float;
  quantum : float;
  scale : float;
  degrees : int array;
  kepler : float array;
  count : int;
  rice : string;
  data : string;
}

(* Each pair of printable digits carries 13 bits. With k <= 18 each refill
   fits in a 31-bit OCaml integer on both targets. *)
let decode model block =
  let offset = ref model.directory.((2 * block) + 1) and word = ref 0 and available = ref 0 in
  let digit i =
    let c = Char.code (String.unsafe_get model.data i) in
    c - if c < 92 then 35 else 36
  in
  let bits n =
    while !available < n do
      let v = digit !offset + (91 * digit (!offset + 1)) in
      word := !word lor (v lsl !available);
      offset := !offset + 2;
      available := !available + 13
    done;
    let v = !word land ((1 lsl n) - 1) in
    word := !word lsr n;
    available := !available - n;
    v
  in
  let integer col =
    let k = Char.code (String.unsafe_get model.rice col) - 65 in
    let head = bits (k + 1) in
    let low = head land ((1 lsl k) - 1) in
    let u =
      if head lsr k <> 0 then low
      else
        let q = ref 1 in
        while bits 1 = 0 do
          incr q
        done;
        (!q lsl k) lor low
    in
    float_of_int ((u lsr 1) lxor -(u land 1))
  in
  let previous = [| 0.; 0.; 0. |] in
  let width = String.length model.rice - 4 in
  let start = ref (model.start +. (float model.directory.(2 * block) *. model.grain)) in
  Array.init
    (min 8 (model.count - (8 * block)))
    (fun row ->
      let length = integer 0 *. model.grain in
      let coefficients = Array.make width 0. and k = ref 0 in
      for axis = 0 to 2 do
        let degree = model.degrees.(axis) in
        let first = integer (if row = 0 then width + 1 + axis else !k + 1) in
        let alternating = ref 0. and sum = ref 0. in
        for j = 1 to degree do
          let c = integer (!k + j + 1) in
          sum := !sum +. c;
          alternating := !alternating +. if j land 1 = 0 then c else -.c;
          Array.unsafe_set coefficients (!k + j) (c *. model.quantum)
        done;
        let c0 = if row = 0 then first else previous.(axis) +. first -. !alternating in
        previous.(axis) <- c0 +. !sum;
        Array.unsafe_set coefficients !k (c0 *. model.quantum);
        k := !k + degree + 1
      done;
      let start_day = !start in
      start := start_day +. length;
      { start_day; length; coefficients })

let mean_orbit p jd =
  (* Generated packed models carry exactly twelve Kepler elements and rates. *)
  let element = Array.unsafe_get p in
  let days = jd -. Time_constants.j2000_epoch in
  let t = days /. Time_constants.days_per_century in
  let e = element 1 +. (element 7 *. t)
  and i = element 2 +. (element 8 *. t)
  and node = element 3 +. (element 9 *. t)
  and peri = element 4 +. (element 10 *. t)
  and a = element 0 +. (element 11 *. t) in
  Minor_planet.from_elements ~a ~e ~inc:i ~node ~peri
    ~mean_anomaly:(element 5 +. (element 6 *. days))

let series coefficients x offset degree =
  let twice_x = 2. *. x in

  let b1 = ref 0. and b2 = ref 0. in
  for j = degree downto 1 do
    let b = (twice_x *. !b1) -. !b2 +. Array.unsafe_get coefficients (offset + j) in
    b2 := !b1;
    b1 := b
  done;
  (x *. !b1) -. !b2 +. Array.unsafe_get coefficients offset

let segment model jd =
  let groups = Array.length model.directory / 2 in
  let rec group lo hi =
    if lo = hi then lo
    else
      let mid = (lo + hi + 1) / 2 in
      if jd > model.start +. (float model.directory.(2 * mid) *. model.grain) then group mid hi
      else group lo (mid - 1)
  in
  let block = group 0 (groups - 1) in
  let table =
    Immutable_table.with_lock (fun () ->
        let cache =
          match model.decoded with
          | Some a -> a
          | None ->
              let a = Array.make groups None in
              model.decoded <- Some a;
              a
        in
        match cache.(block) with
        | Some rows -> rows
        | None ->
            let rows = decode model block in
            cache.(block) <- Some rows;
            rows)
  in
  (* At a shared endpoint use the earlier segment, as in the fitted model. *)
  let rec locate lo hi =
    if lo = hi then table.(lo)
    else
      let mid = (lo + hi) / 2 in
      let s = table.(mid) in
      if jd > s.start_day +. s.length then locate (mid + 1) hi else locate lo mid
  in
  locate 0 (Array.length table - 1)

(* The light-time and speed samples usually share a fitted segment. A
   retarded sample on a shared endpoint still belongs to the earlier one. *)
let trajectory model epoch =
  let current = segment model epoch in
  let limit = current.start_day +. current.length in
  fun jd ->
    let s = if jd > current.start_day && jd <= limit then current else segment model jd in
    let x = (2. *. (jd -. s.start_day) /. s.length) -. 1. in
    let p = mean_orbit model.kepler jd in
    let l = model.degrees.(0) and b = model.degrees.(1) in
    {
      lon = p.lon +. (series s.coefficients x 0 l /. model.scale);
      lat = p.lat +. (series s.coefficients x (l + 1) b /. model.scale);
      r = p.r +. series s.coefficients x (l + b + 2) model.degrees.(2);
    }
