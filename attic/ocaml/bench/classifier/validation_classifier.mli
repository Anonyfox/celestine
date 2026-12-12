type issue = Month | Day_below_one | Day_exceeds_month | Hour | Minute | Second | Timezone

module Issue_set : sig
  type t

  val to_bits : t -> int
  val has : t -> issue -> bool
  val count : t -> int
end

val classify : int -> int -> int -> float -> float -> float -> float -> Issue_set.t
