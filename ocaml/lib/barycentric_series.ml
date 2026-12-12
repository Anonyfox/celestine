(* Expand immutable Fourier tables once, on first use of each body. Frequencies are
   integer multiples of 1e-8 radians/millennium. Both the frequency dictionary
   and the rotated XY coefficients use lossless integer predictors. *)
type orders = (float array * float array) array
type band = { carrier : float; patches : float array array array }

type t = {
  high : orders;
  bands : band array;
  exact : unit -> orders array;
  full : orders Lazy.t;
}

let span = 0.201
let contains t = abs_float t <= span

let frequencies =
  lazy
    (let read = Packed_integers.reader ~radix:24 Barycentric_frequencies.data (ref 0) in
     let frequencies = Array.make (int_of_float (read () [@u])) 0. and last = ref 0. in
     let bound = float_of_int (4 * Array.length frequencies) in
     for i = 0 to Array.length frequencies - 1 do
       let d = (read () [@u]) in
       let w =
         if d >= bound then !last +. (d -. bound)
         else if d >= 0. then
           let index = int_of_float d in
           frequencies.(index / 4) +. frequencies.(i - 1 - (index mod 4))
         else
           let j = -1 - int_of_float d and code = int_of_float (read () [@u]) in
           frequencies.(j) +. frequencies.(i - 1 - (code / 3)) +. float_of_int ((code mod 3) - 1)
       in
       Array.unsafe_set frequencies i w;
       last := w
     done;
     for i = 0 to Array.length frequencies - 1 do
       Array.unsafe_set frequencies i (Array.unsafe_get frequencies i /. 1e8)
     done;
     frequencies)

(* Store the three coordinates of each Chebyshev order side by side. A
   carrier contributes a second Cartesian series in quadrature. *)
let cartesian_patch ~quantum ~direction axes =
  let read row k = if k < Array.length row then Array.unsafe_get row k else 0. in
  let count = Array.fold_left (fun n row -> max n (Array.length row)) 0 axes in
  let xyz offset =
    let result = Array.make (3 * count) 0. in
    for k = 0 to count - 1 do
      let x = read axes.(offset) k and y = read axes.(offset + 1) k in
      (* The quadrature's XY rows store signed differences from the
         fundamental. Restore integer coefficients before physical scaling. *)
      let x = if offset = 0 then x else x -. (direction *. read axes.(1) k) in
      let y = if offset = 0 then y else y +. (direction *. read axes.(0) k) in
      Array.unsafe_set result (3 * k) (quantum *. x);
      Array.unsafe_set result ((3 * k) + 1) (quantum *. y);
      Array.unsafe_set result ((3 * k) + 2) (quantum *. read axes.(offset + 2) k)
    done;
    result
  in
  if Array.length axes = 3 then [| xyz 0 |] else [| xyz 0; xyz 3 |]

let decode ?earth data =
  (* The parent model is forced while holding Immutable_table's publication
     lock, which protects this shared dictionary on first use as well. *)
  let frequencies = Lazy.force frequencies in
  let offset = ref 0 in
  let read = Packed_integers.reader ~radix:44 data offset in
  let group read tagged source width =
    let count = int_of_float (read () [@u]) in
    let terms = Array.create_float (count * width) and index = ref 0 and earth_row = ref 0 in
    for j = 0 to count - 1 do
      let i = j * width and delta = (read () [@u]) in
      (* Fallback references use a forward row offset into Earth's full spectrum.
         Odd codes restore each coefficient from its exact integer difference.
         Direct rows maintain their own independent frequency cursor. *)
      if tagged && delta < 0. then (
        let code = -1 - int_of_float delta in
        earth_row := !earth_row + (code lsr 1);
        Array.blit source (!earth_row * width) terms i width;
        if code land 1 <> 0 then
          for j = 1 to width - 1 do
            Array.unsafe_set terms (i + j) (Array.unsafe_get terms (i + j) +. (read () [@u]))
          done)
      else
        let delta =
          if not tagged then delta
          else
            let code = int_of_float delta in
            float_of_int (if code land 1 = 0 then code lsr 1 else -1 - (code lsr 1))
        in
        let sign = if delta < 0. then -1. else 1. in
        index := !index + int_of_float (if delta < 0. then -.delta -. 1. else delta);
        let x = (read () [@u]) in
        let y = (read () [@u]) in
        (* The row width fixes each output slot. Keep input dictionary lookup checked. *)
        Array.unsafe_set terms i frequencies.(!index);
        Array.unsafe_set terms (i + 1) x;
        Array.unsafe_set terms (i + 2) y;
        Array.unsafe_set terms (i + 3) ((read () [@u]) -. (sign *. y));
        Array.unsafe_set terms (i + 4) ((read () [@u]) +. (sign *. x));
        if width = 7 then (
          Array.unsafe_set terms (i + 5) (read () [@u]);
          Array.unsafe_set terms (i + 6) (read () [@u]))
    done;
    terms
  in
  let spectrum read source =
    let tagged = Array.length source <> 0 in
    Array.init
      (int_of_float (read () [@u]))
      (fun i ->
        let xy_source, xyz_source = if tagged then source.(i) else ([||], [||]) in
        let xy = group read tagged xy_source 5 in
        (xy, group read tagged xyz_source 7))
  in
  let count = int_of_float (read () [@u]) in
  let high = spectrum read [||] in
  let bands =
    Array.init count (fun _ ->
        let carrier = (read () [@u]) /. 1e8 in
        let patches =
          Array.init
            (int_of_float (read () [@u]))
            (fun _ ->
              let direction = if carrier = 0. then 0. else read () [@u] in
              let coeffs =
                Array.init
                  (if carrier = 0. then 3 else 6)
                  (fun _ ->
                    let a = Array.create_float (int_of_float (read () [@u])) in
                    for i = 0 to Array.length a - 1 do
                      Array.unsafe_set a i (read () [@u])
                    done;
                    a)
              in
              cartesian_patch ~quantum:2e-14 ~direction coeffs)
        in
        { carrier; patches })
  in
  (* The rest of the stream is needed only outside the interpolation interval. *)
  let start = !offset in
  let exact () =
    let offset = ref start in
    let read = Packed_integers.reader ~radix:44 data offset in
    let source = match earth with None -> [||] | Some e -> Lazy.force (Lazy.force e).full in
    let groups = Array.init count (fun _ -> spectrum read source) in
    assert (!offset = String.length data);
    groups
  in
  let full =
    lazy
      (Array.fold_left
         (Array.map2 (fun (x, y) (a, b) -> (Array.append x a, Array.append y b)))
         high (exact ()))
  in
  { high; bands; exact; full }

let patch polys t =
  let n = Array.length polys in
  let scale = float_of_int n /. span in
  let u = (t *. scale) +. float_of_int n in
  let seg = min (n - 1) (int_of_float (u *. 0.5)) in
  let x = u -. float_of_int ((2 * seg) + 1) in
  (Array.unsafe_get polys seg, scale, x)

(* T'_n = n U_(n-1). The identity U_n = U_(n-2) + 2 T_n and its
   derivative give both rates using additions. The three coordinates
   share these basis values, including at the endpoints x = ±1. *)
let coordinates ~acceleration scale x coefficients =
  let px = ref 0.
  and py = ref 0.
  and pz = ref 0.
  and vx = ref 0.
  and vy = ref 0.
  and vz = ref 0.
  and ax = ref 0.
  and ay = ref 0.
  and az = ref 0. in
  let previous_t = ref x and basis_t = ref 1. in
  (* Start with U_(-2) = -1 and U_(-1) = 0. Both are constant. *)
  let previous_u = ref (-1.)
  and basis_u = ref 0.
  and previous_du = ref 0.
  and basis_du = ref 0. in
  let twice = 2. *. x in
  for degree = 0 to (Array.length coefficients / 3) - 1 do
    let i = 3 * degree and n = float_of_int degree in
    let v = !basis_t and rate = n *. !basis_u in
    let cx = Array.unsafe_get coefficients i
    and cy = Array.unsafe_get coefficients (i + 1)
    and cz = Array.unsafe_get coefficients (i + 2) in
    px := !px +. (v *. cx);
    py := !py +. (v *. cy);
    pz := !pz +. (v *. cz);
    vx := !vx +. (rate *. cx);
    vy := !vy +. (rate *. cy);
    vz := !vz +. (rate *. cz);
    if acceleration then (
      let second = n *. !basis_du in
      ax := !ax +. (second *. cx);
      ay := !ay +. (second *. cy);
      az := !az +. (second *. cz);
      let next_du = !previous_du +. (2. *. rate) in
      previous_du := !basis_du;
      basis_du := next_du);
    let next_u = !previous_u +. (2. *. v) and next_t = (twice *. v) -. !previous_t in
    previous_u := !basis_u;
    basis_u := next_u;
    previous_t := v;
    basis_t := next_t
  done;
  let square = scale *. scale in
  ( (!px, !vx *. scale, !ax *. square),
    (!py, !vy *. scale, !ay *. square),
    (!pz, !vz *. scale, !az *. square) )

(* Values and derivatives in the unrotated coordinate, in AU and Julian days. *)
let contribution ?(acceleration = true) grid band t dayscale =
  let poly, scale, x = patch band.patches t in
  let sample i = coordinates ~acceleration (scale *. dayscale) x (Array.unsafe_get poly i) in
  let cx, cy, cz = sample 0 in
  if band.carrier = 0. then (cx, cy, cz)
  else
    let sx, sy, sz = sample 1 in
    let sn, cs = Phase_grid.sin_cos grid (band.carrier *. t) in
    let w = band.carrier *. dayscale in
    let axis (a, da, dda) (b, db, ddb) =
      let p = (a *. cs) +. (b *. sn) in
      ( p,
        (da *. cs) +. (db *. sn) +. (w *. ((b *. cs) -. (a *. sn))),
        if acceleration then
          (dda *. cs) +. (ddb *. sn) +. (2. *. w *. ((db *. cs) -. (da *. sn))) -. (w *. w *. p)
        else 0. )
    in
    (axis cx sx, axis cy sy, axis cz sz)
