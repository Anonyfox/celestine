open Celestine

let positions =
  Array.init 1024 (fun i ->
      Position.
        {
          longitude = float i *. 0.35;
          latitude = float (i mod 101) -. 50.;
          distance = 1. +. (float i *. 0.002);
          longitude_speed = 0.;
          is_retrograde = false;
        })

let () =
  let count = 1048576 and sum = ref 0. in
  let start = Sys.time () in
  for i = 0 to count - 1 do
    let j = i land 1023 in
    let v = Frames.equatorial (20. +. (float j *. 0.01)) positions.(j) in
    sum := !sum +. v.x +. v.y +. v.z
  done;
  let elapsed = Sys.time () -. start in
  Printf.printf "%.3f %.12g\n" (elapsed *. 1e9 /. float count) !sum
