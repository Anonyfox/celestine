include Aspect_kernel
include Aspect_patterns
include Aspect_analysis

type index = {
  by_body : (string * aspect array) array; [@mel.as "byBody"]
  by_type : (string * aspect array) array; [@mel.as "byType"]
}

let index aspects =
  let groups () = (Hashtbl.create 16, ref []) in
  let bodies = groups () and types = groups () in
  let add (table, order) key aspect =
    match Hashtbl.find_opt table key with
    | Some xs -> xs := aspect :: !xs
    | None ->
        let xs = ref [ aspect ] in
        Hashtbl.add table key xs;
        order := (key, xs) :: !order
  in
  iter_groups ~body:(fun[@u] k a -> add bodies k a) ~kind:(fun[@u] k a -> add types k a) aspects;
  let finish (_, order) =
    Array.of_list (List.rev_map (fun (k, v) -> (k, Array.of_list (List.rev !v))) !order)
  in
  { by_body = finish bodies; by_type = finish types }
