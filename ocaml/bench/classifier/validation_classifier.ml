(* Experimental classification-only baseline. Public validation uses the one-pass visitor. *)
type issue = Month | Day_below_one | Day_exceeds_month | Hour | Minute | Second | Timezone

module Issue_set = struct
  type t = int

  let bit = function
    | Month -> 1
    | Day_below_one -> 2
    | Day_exceeds_month -> 4
    | Hour -> 8
    | Minute -> 16
    | Second -> 32
    | Timezone -> 64

  let empty = 0
  let to_bits bits = bits
  let has bits issue = bits land bit issue <> 0
  let rec count bits = if bits = 0 then 0 else 1 + count (bits land (bits - 1))
end

let classify year month day hour minute second timezone =
  let open Issue_set in
  let calendar =
    if not (month >= 1 && month <= 12) then bit Month
    else if day < 1 then bit Day_below_one
    else if day > 28 && day > Celestine.Calendar_validation.days_in_month year month then
      bit Day_exceeds_month
    else empty
  in
  calendar
  lor (if hour >= 0. && hour < 24. then 0 else bit Hour)
  lor (if minute >= 0. && minute < 60. then 0 else bit Minute)
  lor (if second >= 0. && second < 60. then 0 else bit Second)
  lor if timezone >= -12. && timezone <= 14. then 0 else bit Timezone
