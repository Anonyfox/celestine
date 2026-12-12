open Moon_series
open Lunar_arguments
open Observation

type angular_term = {
  i : float;
  j : float;
  k : float;
  n : float;
  amplitude : float; [@mel.as "a"]
  radius : float; [@mel.as "r"]
}

type linear_term = {
  amp : float; [@mel.as "a"]
  phase : float; [@mel.as "p"]
  w : float;
  rc : float;
  rs : float;
}

(* Decode the integer tables together on first lunar use. Explicit
   sequencing preserves the order of the packed fields on both compilers. *)
let tables =
  lazy
    (let read = Packed_integers.reader ~radix:38 Moon_series.data (ref 0) in
     let next () = (read () [@u]) in
     let rows f = Array.init (int_of_float (next ())) (fun _ -> f ()) in
     let amplitude () = next () +. 26. in
     let radians_per_unit = Angular_geometry.pi /. 32768. in
     let frequency = ref 0. in
     let linear paired () =
       let a = amplitude () in
       let phase = next () in
       frequency := !frequency +. next ();
       let phase = phase /. 64. and w = !frequency *. radians_per_unit in
       let b = if paired then next () else 0. in
       let offset = if b = 0. then 0. else next () *. radians_per_unit in
       { amp = a; phase; w; rc = -.b *. sin offset; rs = b *. cos offset }
     in
     let planetary = rows (linear true) in
     let previous = ref 0 in
     let angular paired () =
       let key = !previous + int_of_float (next ()) in
       previous := key;
       let dml = key / 10 in
       let dm = dml / 11 in
       let amplitude = next () in
       let radius = if paired then next () else 0. in
       {
         i = float_of_int (dm / 8);
         j = float_of_int ((dm land 7) - 4);
         k = float_of_int ((dml mod 11) - 5);
         n = float_of_int ((key mod 10) - 4);
         amplitude;
         radius;
       }
     in
     let latitude = rows (angular false) in
     let latitude_pert = rows (linear false) in
     let distance_pert = rows (linear false) in
     let longitude_range = rows (angular true) in
     (planetary, latitude, latitude_pert, distance_pert, longitude_range))

let[@inline always] sine table rotation angle =
  Phase_grid.evaluate_steps table rotation angle;
  rotation.s

(* Truncated ELP/MPP02 lunar series. Differentiate the longitude series in the same pass
   that supplies distance. Rates below use Julian centuries until the final division. *)
let evaluate ~with_latitude ~apparent ~include_speed ~include_nutation jd =
  let planetary, latitude, latitude_pert, distance_pert, longitude_range =
    Immutable_table.get tables
  in
  let rotation = Phase_grid.{ s = 0.; c = 0. } in
  let phase_table = Phase_grid.table () in
  let t = centuries jd in
  let steps law = value law t *. (1024. /. 1296000.) in
  let phase_time = Phase_grid.steps_per_radian *. t in
  let l = mean_longitude t
  and d = steps elongation_law
  and m = steps solar_anomaly_law
  and mp = steps lunar_anomaly_law
  and f = steps latitude_argument_law in
  let e = 1. -. (0.002516 *. t) -. (0.0000074 *. t *. t) in
  let scale m = if m = 0. then 1. else if abs_float m = 1. then e else e *. e in
  let lon = ref 0. and radius = ref 0. in
  let dl = mean_longitude_rate t
  and dr = angular_rate elongation_law t
  and mr = angular_rate solar_anomaly_law t
  and mpr = angular_rate lunar_anomaly_law t
  and fr = angular_rate latitude_argument_law t in
  let rate = ref 0. and acceleration = ref 0. and radius_rate = ref 0. in
  for idx = 0 to Array.length planetary - 1 do
    let { amp = amplitude; phase; w; rc; rs } = Array.unsafe_get planetary idx in
    Phase_grid.evaluate_steps phase_table rotation (phase +. (w *. phase_time));
    let x = rotation.s and y = rotation.c in
    radius := !radius +. ((rc *. x) +. (rs *. y));
    lon := !lon +. (amplitude *. x);
    rate := !rate +. (amplitude *. y *. w);
    if include_speed then begin
      radius_rate := !radius_rate +. (w *. ((rc *. y) -. (rs *. x)));
      acceleration := !acceleration -. (amplitude *. x *. w *. w)
    end
  done;
  let de = -0.002516 -. (0.0000148 *. t) in
  let scale_rate j = if j = 0. then 0. else if abs_float j = 1. then de else 2. *. e *. de in
  for i_term = 0 to Array.length longitude_range - 1 do
    let { i; j; k; n; amplitude = sl; radius = sr } = Array.unsafe_get longitude_range i_term in
    let a = (i *. d) +. (j *. m) +. (k *. mp) +. (n *. f) and factor = scale j in
    Phase_grid.evaluate_steps phase_table rotation a;
    let x = rotation.s and y = rotation.c in
    lon := !lon +. (sl *. factor *. x);
    radius := !radius +. (sr *. factor *. y);
    let w = (i *. dr) +. (j *. mr) +. (k *. mpr) +. (n *. fr) in
    let df = scale_rate j in
    rate := !rate +. (sl *. ((factor *. y *. w) +. (df *. x)));
    if include_speed then begin
      acceleration := !acceleration -. (sl *. factor *. x *. w *. w);
      radius_rate := !radius_rate +. (sr *. ((df *. y) -. (factor *. x *. w)))
    end
  done;
  for idx = 0 to Array.length distance_pert - 1 do
    let { amp; phase; w; _ } = Array.unsafe_get distance_pert idx in
    let arg = phase +. (w *. phase_time) in
    Phase_grid.evaluate_steps phase_table rotation arg;
    if include_speed then radius_rate := !radius_rate +. (amp *. rotation.c *. w);
    radius := !radius +. (amp *. rotation.s)
  done;
  let distance = (Moon_series.mean_range_km +. (!radius /. 1000.)) /. Frames.au_km in
  let velocity = (dl +. (!rate /. 1e6)) /. 36525. in
  (* The apparent lunar direction uses geocentric motion over the light time;
     retain the geometric range for parallax and for the osculating orbit. *)
  let light = if apparent then light_days_per_au else 0. in
  let delay = light *. distance in
  let latitude =
    if not with_latitude then 0.
    else
      let dt = delay *. (Phase_grid.steps_per_radian /. 36525.) in
      let d = d -. (dt *. dr)
      and m = m -. (dt *. mr)
      and mp = mp -. (dt *. mpr)
      and f = f -. (dt *. fr) in
      let lat = ref 0. in
      for i = 0 to Array.length latitude_pert - 1 do
        let { amp; phase; w; _ } = Array.unsafe_get latitude_pert i in
        lat := !lat +. (amp *. sine phase_table rotation (phase +. (w *. phase_time)))
      done;
      for idx = 0 to Array.length latitude - 1 do
        let { i; j; k; n; amplitude = amp; _ } = Array.unsafe_get latitude idx in
        lat :=
          !lat
          +. amp *. scale j
             *. sine phase_table rotation ((i *. d) +. (j *. m) +. (k *. mp) +. (n *. f))
      done;
      !lat /. 1e6
  in
  let nutation = if include_nutation then Nutation.longitude t else 0. in
  let speed =
    if include_speed then
      velocity
      -. (delay *. !acceleration /. (1e6 *. 36525. *. 36525.))
      -. (velocity *. light *. !radius_rate /. (1000. *. Frames.au_km *. 36525.))
      +. if include_nutation then Nutation.longitude_rate t else 0.
    else 0.
  in
  observed_position
    (l +. (!lon /. 1e6) -. (velocity *. delay) +. nutation)
    latitude distance speed

let position = evaluate ~with_latitude:true ~apparent:true
let geometric = evaluate ~with_latitude:true ~apparent:false

(* Event roots need the same apparent longitude, light time and speed, but
   never the separate latitude harmonics. *)
let track ~include_nutation jd =
  let p =
    evaluate ~with_latitude:false ~apparent:true ~include_speed:true ~include_nutation jd
  in
  (p.longitude, p.longitude_speed)
