(* A five-body snapshot has one observer and five independent light times. *)
let observer nutation =
  let cached = ref None in
  fun jd ->
    match !cached with
    | Some (t, epoch) when jd = t -> epoch
    | _ ->
        let epoch = Observation.at_tt ~include_nutation:nutation (Celestine.Time.tt_of_jd jd) in
        cached := Some (jd, epoch);
        epoch

(* Each half of the integration grid has one predecessor per tick. Sorting
   changes visit order only; dense output never modifies a grid state. *)
let ordered read queries =
  let order = Array.init (Array.length queries) Fun.id in
  let distance i = abs_float (snd queries.(i) -. 2451545.) in
  Array.sort (fun i j -> Float.compare (distance i) (distance j)) order;
  let result = Array.make (Array.length queries) None in
  Array.iter
    (fun i ->
      let b, t = queries.(i) in
      result.(i) <- Some (read b t))
    order;
  Array.map Option.get result
