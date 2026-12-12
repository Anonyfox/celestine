open Celestine.Time

(* The driver serializes the same rows used by both JS engines. Parsing and
   the full diagnostic comparison are outside the timed batch. *)
let read_row line =
  match String.split_on_char '\t' line with
  | year :: month :: day :: hour :: minute :: second :: zone :: expected ->
      let date =
        {
          year = int_of_string year;
          month = int_of_string month;
          day = int_of_string day;
          hour = float_of_string hour;
          minute = float_of_string minute;
          second = float_of_string second;
        }
      in
      let timezone = if zone = "" then None else Some (float_of_string zone) in
      let result = validate_calendar_date_time ?timezone date in
      if result.valid <> (expected = []) || Array.to_list result.errors <> expected then
        failwith ("Unexpected diagnostics: " ^ line);
      let issues =
        Validation_classifier.classify date.year date.month date.day date.hour date.minute
          date.second
          (Option.value ~default:0. timezone)
      in
      if Validation_classifier.Issue_set.count issues <> List.length expected then
        failwith ("Unexpected classification: " ^ line);
      List.iter
        (fun message ->
          let open Validation_classifier in
          let fields =
            [
              ("Month", Month);
              ("Day", Day_below_one);
              ("Invalid day", Day_exceeds_month);
              ("Hour", Hour);
              ("Minute", Minute);
              ("Second", Second);
              ("Unusual timezone", Timezone);
            ]
          in
          match
            List.find_opt (fun (prefix, _) -> String.starts_with ~prefix message) fields
          with
          | Some (_, issue) when Issue_set.has issues issue -> ()
          | _ -> failwith ("Unexpected classified field: " ^ message))
        expected;
      (date, timezone)
  | _ -> failwith "Invalid benchmark row"

let consume =
  if Array.mem "--classify" Sys.argv then fun ((date : calendar), timezone) ->
    let open Validation_classifier in
    let issues =
      classify date.year date.month date.day date.hour date.minute date.second
        (Option.value ~default:0. timezone)
    in
    1 + Issue_set.to_bits issues
  else if Array.mem "--characters" Sys.argv then (fun (date, timezone) ->
    let result = validate_calendar_date_time ?timezone date in
    let score = ref (Bool.to_int result.valid) in
    for i = 0 to Array.length result.errors - 1 do
      let s = result.errors.(i) in
      for j = 0 to String.length s - 1 do
        score := !score + Char.code s.[j]
      done
    done;
    !score)
  else fun (date, timezone) ->
    let result = validate_calendar_date_time ?timezone date in
    Array.fold_left
      (fun sum s -> sum + String.length s)
      (Bool.to_int result.valid) result.errors

let measure rows count =
  let checksum = ref 0 in
  let wall_start = Unix.gettimeofday () in
  let cpu_start = Sys.time () and bytes_start = Gc.allocated_bytes () in
  for i = 0 to count - 1 do
    checksum := !checksum + consume rows.(i land 1023)
  done;
  let bytes = Gc.allocated_bytes () -. bytes_start in
  let cpu = Sys.time () -. cpu_start in
  let wall = Unix.gettimeofday () -. wall_start in
  if wall <= 0. then failwith "System clock moved during timed batch";
  if Sys.opaque_identity !checksum <= 0 then failwith "Empty result";
  (wall, cpu, bytes)

let serve () =
  let groups =
    Array.init (read_int ()) (fun _ -> Array.init 1024 (fun _ -> read_row (read_line ())))
  in
  print_endline "ready";
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ group; size ] ->
          let wall, cpu, bytes = measure groups.(int_of_string group) (int_of_string size) in
          Printf.printf "%.10g %.10g %.10g\n%!" (wall *. 1000.) (cpu *. 1000.) bytes
      | _ -> failwith "Expected workload and batch size"
    done
  with End_of_file -> ()

let single () =
  let rows = In_channel.input_lines stdin |> List.map read_row |> Array.of_list in
  if Array.length rows <> 1024 then failwith "Expected 1024 rows";
  let measure = measure rows in
  let rec calibrate n =
    let _, cpu, _ = measure n in
    if cpu < 0.020 then calibrate (n * 2) else n
  in
  let count = calibrate 16384 in
  if Array.mem "--profile" Sys.argv then begin
    let allocated = Gc.allocated_bytes () in
    let calls = ref 0 and cpu = ref 0. in
    while !cpu < 5. do
      let _, elapsed_cpu, _ = measure count in
      calls := !calls + count;
      cpu := !cpu +. elapsed_cpu
    done;
    let bytes = Gc.allocated_bytes () -. allocated in
    Printf.printf "%.2f CPU ns/call, %.1f allocated bytes/call\n"
      (!cpu *. 1e9 /. float !calls)
      (bytes /. float !calls)
  end
  else begin
    let samples = Array.init 16 (fun _ -> measure count) in
    let median_per_call scale select =
      let ns = Array.map (fun sample -> select sample *. scale /. float count) samples in
      Array.sort Float.compare ns;
      (ns.(7) +. ns.(8)) /. 2.
    in
    Printf.printf "%.2f %.2f %.2f\n"
      (median_per_call 1e9 (fun (t, _, _) -> t))
      (median_per_call 1e9 (fun (_, t, _) -> t))
      (median_per_call 1. (fun (_, _, b) -> b))
  end

let () = if Array.mem "--server" Sys.argv then serve () else single ()
