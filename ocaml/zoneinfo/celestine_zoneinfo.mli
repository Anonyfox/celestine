val of_tzif : string -> float -> float
(** Decode the bytes of a POSIX-time IANA TZif file, e.g. Europe/Berlin. The returned offset
    function supplies seconds east of UTC to [Celestine.Time.local_day_to_ut]. No filesystem or
    process timezone access. Leap-second files (the right/ tree) are rejected. *)

val of_byte_reader : length:int -> get:((int -> char)[@u]) -> float -> float
(** Read the same TZif data from an indexed byte source. [get] is used only while decoding. *)
