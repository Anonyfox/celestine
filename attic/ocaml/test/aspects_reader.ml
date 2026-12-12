open Celestine.Aspects

let () =
  try
    while true do
      Scanf.sscanf (read_line ()) "%s %f %f %f" (fun kind a b velocity ->
          let k =
            (Array.find_opt (fun (d : definition) -> d.name = kind) (catalogue ()) |> Option.get)
              .kind
          in
          let hit =
            detect (config ~types:[| k |] ())
              { name = "a"; longitude = a; speed = Some 0. }
              { name = "b"; longitude = b; speed = Some velocity }
            |> Option.get
          in
          Printf.printf "%.17g %.17g %b\n" hit.separation hit.deviation
            (Option.get hit.applying))
    done
  with End_of_file -> ()
