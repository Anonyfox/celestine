open Celestine

let system = function
  | "equal" -> `equal
  | "whole-sign" -> `whole_sign
  | "porphyry" -> `porphyry
  | "placidus" -> `placidus
  | "koch" -> `koch
  | "regiomontanus" -> `regiomontanus
  | "campanus" -> `campanus
  | _ -> invalid_arg "system"

let () =
  try
    while true do
      Scanf.sscanf (read_line ()) "%f %f %f %s" (fun armc latitude obliquity s ->
          let d = Houses.divide (Houses.frame ~armc ~latitude ~obliquity) (system s) in
          Array.iteri
            (fun i c ->
              assert (Houses.house_of d c = i + 1);
              Printf.printf "%.17g " c)
            d.cusps;
          print_newline ())
    done
  with End_of_file -> ()
