type body =
  [ `Sun
  | `Moon
  | `Mercury
  | `Venus
  | `Mars
  | `Jupiter
  | `Saturn
  | `Uranus
  | `Neptune
  | `Pluto
  | `Chiron
  | `Ceres
  | `Pallas
  | `Juno
  | `Vesta
  | `NorthNode
  | `SouthNode
  | `TrueNorthNode
  | `TrueSouthNode
  | `Lilith
  | `TrueLilith ]

let body_name : body -> string = function
  | `Sun -> "Sun"
  | `Moon -> "Moon"
  | `Mercury -> "Mercury"
  | `Venus -> "Venus"
  | `Mars -> "Mars"
  | `Jupiter -> "Jupiter"
  | `Saturn -> "Saturn"
  | `Uranus -> "Uranus"
  | `Neptune -> "Neptune"
  | `Pluto -> "Pluto"
  | `Chiron -> "Chiron"
  | `Ceres -> "Ceres"
  | `Pallas -> "Pallas"
  | `Juno -> "Juno"
  | `Vesta -> "Vesta"
  | `NorthNode -> "NorthNode"
  | `SouthNode -> "SouthNode"
  | `TrueNorthNode -> "TrueNorthNode"
  | `TrueSouthNode -> "TrueSouthNode"
  | `Lilith -> "Lilith"
  | `TrueLilith -> "TrueLilith"

(* The first ten bodies are the luminaries and major planets, followed by
   five minor planets and six lunar points. Each public array is independent. *)
let all () =
  [| `Sun; `Moon; `Mercury; `Venus; `Mars; `Jupiter; `Saturn; `Uranus; `Neptune; `Pluto;
     `Chiron; `Ceres; `Pallas; `Juno; `Vesta;
     `NorthNode; `SouthNode; `TrueNorthNode; `TrueSouthNode; `Lilith; `TrueLilith |]

let major () = Array.sub (all ()) 0 10

(* The default display order inserts the three mean lunar points between
   the major and minor bodies. Build that selection in one allocation. *)
let defaults () =
  let bodies = all () in
  Array.init 18 (function
    | 10 -> `NorthNode
    | 11 -> `SouthNode
    | 12 -> `Lilith
    | i -> Array.unsafe_get bodies (if i < 10 then i else i - 3))
