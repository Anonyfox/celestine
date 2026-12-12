open Observation
open Vsop

let table =
  lazy
    (let read = Packed_integers.reader ~radix:32 Jupiter_series.data (ref 0) in
     let count () = int_of_float (read () [@u]) in
     let sum = ref 0. in
     let freq =
       Array.init (count ()) (fun _ ->
           sum := !sum +. (read () [@u]);
           !sum /. 1e6)
     in
     let coordinate () =
       Array.init (count ()) (fun _ ->
           let n = count () in
           let terms = Array.make (3 * n) 0. in
           for i = 0 to n - 1 do
             let j = 3 * i in
             terms.(j) <- (read () [@u]);
             terms.(j + 1) <- (read () [@u]) /. min terms.(j) 1e8;
             terms.(j + 2) <- freq.(count ())
           done;
           terms)
     in
     let l = coordinate () in
     let b = coordinate () in
     let r = coordinate () in
     (l, b, r))

(* Evaluate the state and its analytic velocity once at reception. Both
   centered speed samples and the retarded emission use this local state. *)
let position epoch =
  let jd =
    match epoch.last with None -> epoch.first.jd | Some s -> (s.jd +. epoch.first.jd) *. 0.5
  in
  let l, b, r = Immutable_table.get table in
  let t = tau jd in
  let eval terms = Harmonics.series ~full:true ~leading:0 ~mean:0. terms t in
  let lon, dl = eval l and lat, db = eval b and rad, dr = eval r in
  let state dt = { lon = lon +. (dt *. dl); lat = lat +. (dt *. db); r = rad +. (dt *. dr) } in
  observed
    (fun[@u] s ->
      let earth = cartesian s.earth and offset = s.jd -. jd in
      let delay = light_time (state offset) earth in
      let r = displacement (state (offset -. delay)) earth in
      let bent, _ = Barycentric.deflect r earth None in
      let lon = atan2 bent.y bent.x and distance = Frames.norm r in
      apparent s
        (s.earth.lon +. Angular_geometry.pi -. lon)
        lon
        (asin (bent.z /. Frames.norm bent))
        distance)
    epoch
