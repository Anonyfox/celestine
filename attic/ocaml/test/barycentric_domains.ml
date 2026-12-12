open Celestine

(* Start with cold tables in a fresh native process. The first epoch exercises
   simultaneous publication of the same block, subsequent epochs exercise
   different blocks and the final one also reaches the Fourier fallback. *)
let () =
  let ready = Atomic.make 0 in
  let bodies = [| `Mars; `Saturn; `Venus; `Chiron; `Ceres; `Pallas; `Juno; `Vesta |] in
  let at jd = Ephemeris.get_all_positions bodies (Time.tt_of_jd jd) in
  let dates = [| 2390000.; 2430000.; 2470000.; 2510000.; 2300000. |] in
  let run rank =
    Atomic.incr ready;
    while Atomic.get ready < 4 do
      Domain.cpu_relax ()
    done;
    let common = at 2451545. in
    let sampled =
      Array.init (Array.length dates) (fun n ->
          let index = (n + rank) mod Array.length dates in
          (index, at dates.(index)))
    in
    (common, sampled)
  in
  let workers = Array.init 3 (fun i -> Domain.spawn (fun () -> run (i + 1))) in
  let first = run 0 in
  let rows = Array.map Domain.join workers in
  let expected = Array.map at dates and common = at 2451545. in
  let check (hit, sampled) =
    assert (hit = common);
    Array.iter (fun (i, sample) -> assert (sample = expected.(i))) sampled
  in
  check first;
  Array.iter check rows
