(* The constant geometric longitude alignment is derived independently of
   apparent-place and timing fixtures by gen/outer-planets/alignment.py. *)
let position epoch =
  let open Mercury_series in
  Vsop_planet.position (-0.08066031 /. 3600.) longitude latitude radius epoch
