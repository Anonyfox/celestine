(* Native domains may race on first use of a coefficient table. Only its
   construction and publication need this lock. Evaluation uses the immutable
   rows after the lock is released. *)
let gate = Mutex.create ()
let with_lock f = Mutex.protect gate f
let get table = with_lock (fun () -> Lazy.force table)
