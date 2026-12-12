(* Independent reference: differentiate each retained Fourier monomial directly.
   This checks offline interpolation, rotations and both derivatives, including
   every join. It deliberately does not use the runtime Horner or phase kernel. *)
let day = 1. /. 365250.

let direct orders t =
  let p = Array.make 3 0. and v = Array.make 3 0. and a = Array.make 3 0. in
  Array.iteri
    (fun k (xy, xyz) ->
      let pow j = if j < 0 then 0. else t ** float_of_int j in
      let h = pow k
      and dh = float_of_int k *. pow (k - 1)
      and ddh = float_of_int (k * (k - 1)) *. pow (k - 2) in
      let sum width terms =
        for j = 0 to (Array.length terms / width) - 1 do
          let i = j * width in
          let w = terms.(i) in
          let sn = sin (w *. t) and cs = cos (w *. t) in
          for axis = 0 to (width / 2) - 1 do
            let c = terms.(i + 1 + (2 * axis)) *. 1e-11
            and s = terms.(i + 2 + (2 * axis)) *. 1e-11 in
            let f = (c *. cs) +. (s *. sn) and df = w *. ((s *. cs) -. (c *. sn)) in
            p.(axis) <- p.(axis) +. (h *. f);
            v.(axis) <- v.(axis) +. (((dh *. f) +. (h *. df)) *. day);
            a.(axis) <-
              a.(axis) +. (((ddh *. f) +. (2. *. dh *. df) -. (h *. w *. w *. f)) *. day *. day)
          done
        done
      in
      sum 5 xy;
      sum 7 xyz)
    orders;
  (p, v, a)

(* Fingerprints of the original, uncompressed Fourier-band patches. Include
   the raw IEEE-754 bits so a single changed coefficient fails this check on
   either backend, including changes smaller than one AU quantum. *)
let patch_fingerprint bands =
  let hash = ref 0xcbf29ce484222325L in
  let add value =
    hash := Int64.mul (Int64.logxor !hash (Int64.bits_of_float value)) 0x100000001b3L
  in
  Array.iter (fun (b : Barycentric_series.band) ->
      Array.iter (Array.iter (Array.iter add)) b.patches) bands;
  !hash

let () =
  let grid = Phase_grid.table () in
  let maxima = Array.make 3 0. and samples = ref 0 in
  List.iter
    (fun (series, fingerprint) ->
      let model : Barycentric_series.t = Immutable_table.get series in
      assert (patch_fingerprint model.bands = fingerprint);
      assert (not (Lazy.is_val model.full));
      let spectra = model.exact () in
      Array.iteri
        (fun i (band : Barycentric_series.band) ->
          let exact = spectra.(i) in
          let check t =
            let p, v, a = direct exact t in
            let x, y, z = Barycentric_series.contribution grid band t day in
            let px, py, pz =
              Barycentric_series.contribution ~acceleration:false grid band t day
            in
            List.iter2
              (fun (position, rate, _) (fast_position, fast_rate, skipped) ->
                assert (position = fast_position && rate = fast_rate && skipped = 0.))
              [ x; y; z ] [ px; py; pz ];
            Array.iteri
              (fun i (pi, vi, ai) ->
                List.iteri
                  (fun k e ->
                    let e = abs_float e in
                    assert (e <= [| 1.25e-13; 8.3e-15; 3.8e-16 |].(k));
                    maxima.(k) <- max maxima.(k) e)
                  [ pi -. p.(i); vi -. v.(i); ai -. a.(i) ])
              [| x; y; z |];
            incr samples
          in
          let span = Barycentric_series.span and n = Array.length band.patches in
          for j = 0 to n * 257 do
            check (span *. ((2. *. float_of_int j /. float_of_int (n * 257)) -. 1.))
          done;
          for j = 0 to n do
            let t = span *. ((2. *. float_of_int j /. float_of_int n) -. 1.) in
            List.iter
              (fun u -> if Barycentric_series.contains u then check u)
              [ t -. 1e-12; t; t +. 1e-12 ]
          done)
        model.bands)
    [
      (Barycentric_earth_series.orders, 0x78c0f4b7690c8ecbL);
      (Venus_series.orders, 0x62d5f08e371d87b1L);
      (Mars_series.orders, 0x849d9e7fc0c0f710L);
      (Saturn_series.orders, 0x42cc13836fac0728L);
    ];
  assert (not (Barycentric_series.contains (Barycentric_series.span +. 1e-12)));
  assert (not (Barycentric_series.contains (-.Barycentric_series.span -. 1e-12)));
  Printf.printf "%d Fourier band samples; maximum AU, AU/day, AU/day^2 errors %.4g %.4g %.4g\n"
    !samples maxima.(0) maxima.(1) maxima.(2)

(* All 4560 patch coefficients must decode bit for bit as before the
   constant and linear terms were removed from the stream. *)
let () =
  let check model expected =
    let _, bands = Immutable_table.get model in
    assert (patch_fingerprint bands = expected)
  in
  check Giant_model.jupiter 0xd558bb340150ae69L;
  check Giant_model.saturn 0x561a7d24fa01945aL
