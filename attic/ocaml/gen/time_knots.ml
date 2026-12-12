(* USNO fit used by the existing time module. Each pair advances the epoch
   in quarter years and delta T in tenths of a second. *)
let increments =
  [
    (66, 1);
    (66, -50);
    (100, 12);
    (72, -128);
    (60, -10);
    (20, 37);
    (44, 143);
    (10, 38);
    (22, 55);
    (18, 24);
    (14, 11);
    (18, -5);
    (30, 1);
    (42, 50);
    (22, 21);
    (4, 2);
    (6, 6);
    (10, 13);
    (14, 15);
    (6, 10);
    (16, 35);
    (12, 30);
    (6, 18);
    (18, 45);
    (2, 6);
    (8, 19);
    (14, 28);
    (8, 11);
    (12, 14);
    (6, 9);
    (6, 11);
    (18, 37);
    (8, 13);
    (8, 7);
    (12, 6);
    (10, 2);
    (14, 12);
    (6, 3);
    (8, 6);
    (8, 7);
    (6, 8);
    (6, 6);
    (6, 4);
    (8, 0);
    (14, -3);
    (5, 0);
    (2, 1);
  ]

(* The initial bridge is specified to eight decimal places. Later rows
   are quarter-years and tenths of a second. Only the model parameters
   enter the runtime package. Independent observations are test inputs. *)
let () =
  let spans =
    List.map
      (fun (quarters, tenths) -> [ float quarters /. 4.; float tenths /. 10. ])
      increments
  in
  let steps = [ 4.; -2.65612436 ] @ List.concat spans in
  Printf.printf "let steps = [|%s|]\n"
    (String.concat ";" (List.map (Printf.sprintf "%.17e") steps));
  let end_year, end_tenths =
    List.fold_left (fun (y, d) (q, r) -> (y +. (float q /. 4.), d + r)) (1804., 111) increments
  in
  let cutoff year d =
    2451545. +. ((year -. 2000.) *. 365.25) +. (floor (d *. 0x1p31 /. 86400.) /. 0x1p31)
  in
  Printf.printf "let first_tt = %.17e\nlet last_tt = %.17e\n" (cutoff 1800. 13.75612436)
    (cutoff end_year (float end_tenths /. 10.))
