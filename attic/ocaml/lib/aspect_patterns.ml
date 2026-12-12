open Aspect_kernel

type pattern_kind =
  [ `GrandCross | `Kite | `MysticRectangle | `GrandTrine | `TSquare | `Yod | `Stellium ]

type pattern = {
  pattern_type : string; [@mel.as "type"]
  bodies : string array;
  aspects : aspect array;
  description : string;
}

let pattern_name = function
  | `GrandCross -> "Grand Cross"
  | `Kite -> "Kite"
  | `MysticRectangle -> "Mystic Rectangle"
  | `GrandTrine -> "Grand Trine"
  | `TSquare -> "T-Square"
  | `Yod -> "Yod"
  | `Stellium -> "Stellium"

type relation = Conj | Sex | Sq | Tri | Opp | Quinc

let slot = function Conj -> 0 | Sex -> 1 | Sq -> 2 | Tri -> 3 | Opp -> 4 | Quinc -> 5

type vertex = { id : int; name : string; links : neighbor list array; mutable visited : bool }
and neighbor = { dst : vertex; evidence : aspect }

(* Every vertex and group table has one slot for each relation. *)
let bucket table relation = Array.unsafe_get table (slot relation)
let adj v relation = bucket v.links relation

let rec lookup id = function
  | [] -> None
  | n :: rest -> if n.dst.id = id then Some n.evidence else lookup id rest

let edge r a b = lookup b.id (adj a r)

(* One sparse, undirected index per call. Integer vertex identities are private:
   names and the first original record for each labeled edge survive in the result. *)
let graph edges =
  (* The number of distinct vertices cannot exceed twice the edge count.
    Bucket by literal name; the user can supply any string, including "__proto__". *)
  let names = Array.make (Array.length edges) []
  and count = ref 0
  and groups = Array.make 6 [] in
  let vertex name =
    let h = ref 0 in
    for k = 0 to String.length name - 1 do
      h := ((!h * 31) + Char.code (String.unsafe_get name k)) land 0x3fffffff
    done;
    let i = !h mod Array.length names in
    let rec find = function
      | v :: rest -> if String.equal v.name name then v else find rest
      | [] ->
          let v = { name; id = !count; links = Array.make 6 []; visited = false } in
          incr count;
          names.(i) <- v :: names.(i);
          v
    in
    find names.(i)
  in
  let insert r e =
    let a = vertex e.body1 in
    let b = vertex e.body2 in
    if a.id <> b.id && Option.is_none (edge r a b) then (
      let i = slot r in
      Array.unsafe_set a.links i ({ dst = b; evidence = e } :: Array.unsafe_get a.links i);
      Array.unsafe_set b.links i ({ dst = a; evidence = e } :: Array.unsafe_get b.links i);
      Array.unsafe_set groups i ((a, b, e) :: Array.unsafe_get groups i))
  in
  Array.iter
    (fun e ->
      match e.kind with
      | "conjunction" -> insert Conj e
      | "trine" -> insert Tri e
      | "opposition" -> insert Opp e
      | "square" -> insert Sq e
      | "sextile" -> insert Sex e
      | "quincunx" -> insert Quinc e
      | _ -> ())
    edges;
  Array.map List.rev groups

let patterns ?only edges =
  let groups = graph edges and hits = ref [] in
  let wanted p = match only with None -> true | Some k -> p = k in
  let emit k bodies aspects description =
    hits := { pattern_type = pattern_name k; bodies; aspects; description } :: !hits
  in
  let joined bs =
    Array.fold_left (fun s name -> if s = "" then name else s ^ ", " ^ name) "" bs
  in
  let oppositions = bucket groups Opp in
  let quads k side1 side2 =
    let rec pairs = function
      | [] -> ()
      | (a, b, ab) :: rest ->
          List.iter
            (fun (c, d, cd) ->
              if a.id <> c.id && a.id <> d.id && b.id <> c.id && b.id <> d.id then
                let rectangle x y =
                  match edge side1 a x with
                  | None -> false
                  | Some ax -> (
                      match (edge side1 b y, edge side2 a y, edge side2 b x) with
                      | Some by, Some ay, Some bx ->
                          let bs = [| a.name; b.name; c.name; d.name |] in
                          emit k bs
                            (if k = `GrandCross then [| ab; cd; ax; ay; bx; by |]
                             else [| ab; cd; ax; by; ay; bx |])
                            (pattern_name k ^ ": " ^ joined bs);
                          true
                      | _ -> false)
                in
                if (not (rectangle c d)) && k = `MysticRectangle then ignore (rectangle d c))
            rest;
          pairs rest
    in
    if wanted k then pairs oppositions
  in
  let triangles base side visit =
    List.iter
      (fun (a, b, ab) ->
        List.iter
          (fun ac ->
            if ac.dst.id <> b.id then
              match edge side b ac.dst with
              | Some bc -> visit a b ac.dst ab ac.evidence bc [@u]
              | None -> ())
          (adj a side))
      (bucket groups base)
  in
  quads `GrandCross Sq Sq;
  (* A trine can seed several kites. Inspect every opposing tail; two bodies
    can occupy the same longitude without being the same vertex. *)
  let grand = ref [] in
  if wanted `GrandTrine || wanted `Kite then
    triangles Tri Tri (fun[@u] a b c ab ac bc ->
        if c.id > a.id && c.id > b.id then (
          let bs = [| a.name; b.name; c.name |] and es = [| ab; bc; ac |] in
          if wanted `GrandTrine then grand := (bs, es) :: !grand;
          let tails v x y =
            List.iter
              (fun n ->
                let t = n.dst in
                if t.id <> x.id && t.id <> y.id then
                  match (edge Sex t x, edge Sex t y) with
                  | Some tx, Some ty ->
                      emit `Kite
                        [| a.name; b.name; c.name; t.name |]
                        [| ab; bc; ac; n.evidence; tx; ty |]
                        ("Kite with " ^ t.name ^ " as tail, " ^ v.name ^ " opposite")
                  | _ -> ())
              (adj v Opp)
          in
          if wanted `Kite then (
            tails a b c;
            tails b a c;
            tails c a b)));
  quads `MysticRectangle Tri Sex;
  List.iter
    (fun (bs, es) -> emit `GrandTrine bs es ("Grand Trine: " ^ joined bs))
    (List.rev !grand);
  let apex k base side =
    if wanted k then
      triangles base side (fun[@u] a b c ab ac bc ->
          let desc =
            if k = `Yod then "Yod with " ^ c.name ^ " as apex (Finger of God)"
            else
              "T-Square with " ^ c.name ^ " as apex, " ^ a.name ^ "-" ^ b.name ^ " opposition"
          in
          emit k [| a.name; b.name; c.name |] [| ab; ac; bc |] desc)
  in
  apex `TSquare Opp Sq;
  apex `Yod Sex Quinc;
  if wanted `Stellium then begin
    let rec flood vs es = function
      | [] -> (vs, es)
      | v :: rest ->
          if v.visited then flood vs es rest
          else (
            v.visited <- true;
            let es = ref es in
            let pending =
              List.fold_left
                (fun xs n ->
                  if v.id < n.dst.id then es := n.evidence :: !es;
                  if n.dst.visited then xs else n.dst :: xs)
                rest (adj v Conj)
            in
            flood (v.name :: vs) !es pending)
    in
    List.iter
      (fun (a, _, _) ->
        if not a.visited then
          let vs, es = flood [] [] [ a ] in
          match vs with
          | _ :: _ :: _ :: _ ->
              let bs = Array.of_list (List.rev vs) in
              emit `Stellium bs
                (Array.of_list (List.rev es))
                ("Stellium: "
                ^ string_of_int (Array.length bs)
                ^ " planets conjunct (" ^ joined bs ^ ")")
          | _ -> ())
      (bucket groups Conj)
  end;
  Array.of_list (List.rev !hits)
