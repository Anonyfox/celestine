(* Internal entry: exposes Spec.Numerics kernels to the JS tests and micro-bench. Not a public
   subpath; removed from entries.mjs at packaging (rung 15). *)
let normDeg = Celestine.Numerics.norm_deg
let signedDeg = Celestine.Numerics.signed_deg
let horner = Celestine.Numerics.horner
let sinCosMultiples = Celestine.Numerics.sin_cos_multiples
let turn = Celestine.Numerics.turn
