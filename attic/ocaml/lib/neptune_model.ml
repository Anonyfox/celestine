(* Geometric Neptune-centre positions in the observer model's barycentric
   J2000 frame. The generator stores each polynomial in evaluation order. *)
let model =
  lazy
    (let read = Packed_integers.reader ~radix:32 Neptune_state_data.patches (ref 0) in
     let patches =
       Array.init Neptune_state_data.count (fun _ ->
           let xyz = Array.create_float (3 * (Neptune_state_data.degree + 1)) in
           for i = 0 to Array.length xyz - 1 do
             Array.unsafe_set xyz i ((read () [@u]) *. 1e-8)
           done;
           [| xyz |])
     in
     ([| ([||], Neptune_state_data.waves) |], [| { Barycentric_series.carrier = 0.; patches } |]))

let position = Barycentric.fitted_position model
