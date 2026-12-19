(** Numeric kernels shared by the engine ([Spec.Numerics]): angle normalisation, polynomial
    evaluation and the fast sine/cosine. Internal. *)

(**/**)

include module type of struct
  include Celestine_core.Numerics
end
