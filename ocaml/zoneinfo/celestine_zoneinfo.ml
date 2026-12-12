(* RFC 9636. Parse the host/caller's zone once, outside the calculation. *)
let[@inline never] invalid () = invalid_arg "Invalid or unsupported POSIX-time TZif data"

let future get first n =
  let i = ref first in
  let peek () = if !i < n then get !i [@u] else '\000' in
  let take c =
    if peek () = c then (
      incr i;
      true)
    else false
  in
  let expect c = if not (take c) then invalid () in
  let digit = function '0' .. '9' -> true | _ -> false in
  let number () =
    if not (digit (peek ())) then invalid ();
    let value = ref 0 in
    while digit (peek ()) do
      value := (10 * !value) + Char.code (peek ()) - 48;
      if !value > 365 then invalid ();
      incr i
    done;
    !value
  in
  let name () =
    let quoted = take '<' in
    let letters = !i in
    while
      match peek () with
      | 'A' .. 'Z' | 'a' .. 'z' -> true
      | '0' .. '9' | '+' | '-' -> quoted
      | _ -> false
    do
      incr i
    done;
    if !i - letters < 3 then invalid ();
    if quoted then expect '>'
  in
  let clock limit =
    let sign =
      if take '-' then -1
      else (
        ignore (take '+');
        1)
    in
    let h = number () in
    let m = if take ':' then number () else 0 in
    let s = if take ':' then number () else 0 in
    if m > 59 || s > 59 || h > limit then invalid ();
    sign * ((h * 3600) + (m * 60) + s)
  in
  let month_start year month =
    Celestine.Time.jd_of_ut (Celestine.Time.gregorian_midnight ~year ~month ~day:1) -. 2440587.5
  in
  let date () =
    let month_hint, day =
      if take 'M' then (
        let month = number () in
        expect '.';
        let week = number () in
        expect '.';
        let dow = number () in
        if month < 1 || month > 12 || week < 1 || week > 5 || dow > 6 then invalid ();
        ( month,
          fun year ->
            let d = month_start year month in
            let first = (((int_of_float d + 4) mod 7) + 7) mod 7 in
            (* TimeArithmetic.week_index covers week 5 in short months. *)
            let index = ((dow - first + 7) mod 7) + (7 * (week - 1)) in
            d
            +. float
                 (if index >= Celestine.Time.days_in_month year month then index - 7 else index)
        ))
      else
        let julian = take 'J' in
        let j = number () in
        if if julian then j < 1 || j > 365 else j > 365 then invalid ();
        ( 0,
          fun year ->
            month_start year 1
            +. float
                 (if julian then
                    j - 1 + if j >= 60 && Celestine.Time.is_leap_year year then 1 else 0
                  else j) )
    in
    let t = if take '/' then float (clock 167) else 7200. in
    (month_hint, fun year offset -> (day year *. 86400.) +. t -. offset)
  in
  name ();
  let winter = float (-clock 24) in
  if !i = n then fun _ -> winter
  else (
    name ();
    let summer = if peek () = ',' then winter +. 3600. else float (-clock 24) in
    expect ',';
    let start_month, start = date () in
    expect ',';
    let end_month, finish = date () in
    if !i <> n then invalid ();
    (* A complete intervening month exceeds the combined clock and offset
       displacements. Interior months cannot spill across the year boundary.
       Zoneinfo.contained_season then needs only this year's transitions. *)
    let interior m = 2 <= m && m <= 11 in
    let simple =
      interior start_month && interior end_month && abs (start_month - end_month) >= 2
    in
    fun t ->
      (* TimeArithmetic.zone_year proves this inverse across Gregorian eras. *)
      (* Gregorian weekdays and all three day rules repeat every 400 years.
         Keep the query in a complete era, including near the civil year limits. *)
      let t = mod_float (floor t) 12622780800. in
      let days = floor ((t +. winter) /. 86400.) +. 719468. in
      let era = floor (days /. 146097.) in
      let d = int_of_float (days -. (era *. 146097.)) in
      let y = (d - (d / 1460) + (d / 36524) - (d / 146096)) / 365 in
      let doy = d - ((365 * y) + (y / 4) - (y / 100)) in
      let year = (int_of_float era * 400) + y + if doy >= 306 then 1 else 0 in
      (* Zoneinfo.latest_rule and rule_bracket. Each rule has one
         transition per civil year. Extended hours can spill over New Year. *)
      if simple then
        let active =
          if start_month < end_month then start year winter <= t && t < finish year summer
          else start year winter <= t || t < finish year summer
        in
        if active then summer else winter
      else
        let latest rule offset =
          let current = rule year offset in
          if current <= t then
            let next = rule (year + 1) offset in
            if next <= t then next else current
          else
            let previous = rule (year - 1) offset in
            if previous <= t then previous else rule (year - 2) offset
        in
        if latest start winter >= latest finish summer then summer else winter)

let of_byte_reader ~length:len ~get =
  let byte i = Char.code (get i [@u]) in
  let i32 pos =
    let a = byte pos in
    (((((if a >= 128 then a - 256 else a) * 256) + byte (pos + 1)) * 256) + byte (pos + 2))
    * 256
    + byte (pos + 3)
  in
  let header p width =
    if p < 0 || p > len - 44 || i32 p <> 0x545a6966 (* TZif *) then invalid ();
    let count off =
      let x = i32 (p + off) in
      if x < 0 || x > len then invalid ();
      x
    in
    let utc = count 20
    and std = count 24
    and leap = count 28
    and times = count 32
    and types = count 36
    and names = count 40 in
    if
      leap <> 0 || types < 1 || types > 256 || names = 0
      || (std <> 0 && std <> types)
      || (utc <> 0 && utc <> types)
    then invalid ();
    let first = p + 44 in
    let fixed = (6 * types) + std + utc in
    let available = len - first - fixed in
    if names > available || times > (available - names) / (width + 1) then invalid ();
    let stop = first + ((width + 1) * times) + names + fixed in
    (first, times, types, names, std, utc, stop)
  in
  let legacy = header 0 4 in
  let modern = match get 4 [@u] with '\000' -> false | '2' .. '4' -> true | _ -> invalid () in
  let width = if modern then 8 else 4 in
  let _, _, _, _, _, _, next = legacy in
  let p, n, k, name_bytes, std, utc, stop = if modern then header next width else legacy in
  if modern && (get (next + 4) [@u]) <> (get 4 [@u]) then invalid ();
  let indices = p + (n * width) in
  (* Compare the original words before projecting to binary64. Distinct
     transitions can share the same first representable query instant. *)
  let previous_high = ref neg_infinity and previous_low = ref 0. in
  let transitions =
    Array.init n (fun i ->
        let pos = p + (width * i) in
        let high, low =
          if modern then
            let low = i32 (pos + 4) in
            (float (i32 pos) *. 4294967296., float low +. if low < 0 then 4294967296. else 0.)
          else (0., float (i32 pos))
        in
        if high < !previous_high || (high = !previous_high && low <= !previous_low) then
          invalid ();
        previous_high := high;
        previous_low := low;
        let key = high +. low in
        if key -. high >= low then key
        else
          (* Zoneinfo.successor_eq and threshold. Only a
             nonrepresentable integer can enter here, so one second is
             already at most half the distance to the next float. *)
          let rec successor step =
            let next = key +. step in
            if next = key then successor (step *. 2.) else next
          in
          successor 1.)
  in
  let info = indices + n and names = indices + n + (6 * k) in
  if byte (names + name_bytes - 1) <> 0 then invalid ();
  let standards = names + name_bytes in
  for i = 0 to max std utc - 1 do
    let standard = if i < std then byte (standards + i) else 0 in
    let universal = if i < utc then byte (standards + std + i) else 0 in
    if standard > 1 || universal > standard then invalid ()
  done;
  let offsets =
    Array.init k (fun i ->
        let index = byte (info + (6 * i) + 5) in
        let pos = names + index in
        let offset = float (i32 (info + (6 * i))) in
        if index >= name_bytes || byte (info + (6 * i) + 4) > 1 || offset = -2147483648. then
          invalid ();
        if index + 4 <= name_bytes && i32 pos = 0x2d303000 (* -00\000 *) then nan else offset)
  in
  (* Resolve type indices during decoding. The offset function owns its data
     and never reads from a possibly mutable caller buffer after this point. *)
  (* The header guarantees k >= 1. Each type index is checked below, and upper
     returns a value in [0,n] for the n+1 active intervals. *)
  let active = Array.make (n + 1) (Array.unsafe_get offsets 0) in
  for i = 0 to n - 1 do
    let index = byte (indices + i) in
    if index >= k then invalid ();
    Array.unsafe_set active (i + 1) (Array.unsafe_get offsets index)
  done;
  let after =
    if modern then (
      if stop > len - 2 || (get stop [@u]) <> '\n' || (get (len - 1) [@u]) <> '\n' then
        invalid ();
      if len = stop + 2 then None else Some (future get (stop + 1) (len - 1)))
    else None
  in
  fun t ->
    if not (Float.is_finite t) then invalid ();
    (* TimeArithmetic.upper_eq proves ownership at exact transition seconds. *)
    let rec upper lo hi =
      if lo = hi then lo
      else
        let m = (lo + hi) / 2 in
        if Array.unsafe_get transitions m <= t then upper (m + 1) hi else upper lo m
    in
    (* RFC 9636 §3.2 assigns the last transition itself to the footer. *)
    let beyond = n = 0 || t >= Array.unsafe_get transitions (n - 1) in
    match after with
    | Some f when beyond -> f t
    | None when modern && n > 0 && beyond -> invalid ()
    | _ ->
        let i = upper 0 n in
        let v = Array.unsafe_get active i in
        if Float.is_nan v then invalid () else v

let of_tzif data =
  of_byte_reader ~length:(String.length data) ~get:(fun[@u] i -> String.unsafe_get data i)
