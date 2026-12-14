(* Event search kernels. Spec: formal/Spec/Search.lean (Spec.Search).

   Ephemeris-independent: every kernel takes the function of time as a closure that writes its
   value and rate into a caller-visible [sample] (no allocation per evaluation), and is told its
   assumptions explicitly. Times are whatever unit the closure uses (days for the ephemeris);
   values in degrees when [periodic] (lifted through 360° by Spec.Search.lift), else plain.

   - [crossings]: every time the value meets one of [targets] (+ 360k when periodic), assuming
     |f''| <= [curvature] and |rate - f'| <= [rate_error] on [t0, t1]. Steps are the safe steps
     of Spec.Search.safe_step (one evaluation each, no assumption on extrema); a crossing is
     reported without refinement once its certified window (Spec.Search.certify) is narrower
     than 2 tol. Complete: no crossing is skipped (Spec.Search.safe_up, safe_down), except two
     crossings of one target within a forced minimum step [tol] (a tangency).
   - [roots], [extrema]: sign changes of the value or of the rate, sampled every [step], assuming
     zeros of that component are more than [step] apart (Spec.Search.one_zero, same_sign,
     sign_change). [extrema] are stations: rate − → + is a minimum (+1, direct), + → − a maximum
     (−1, retrograde) (Spec.Search.station_kind).
   - Brackets are refined by groups of five evaluations, four free trials and a bisection unless
     they halved the bracket (Spec.Search.group_halving with H = 4), to width 2 tol: at most
     5 ceil(log2(w0 / 2tol)) evaluations (Spec.Search.halvings_enough). Free trials: Newton
     from the last point (value roots, crossings), or the root of the derivative of the cubic
     Hermite interpolant of the value through the two evaluations nearest the station (rates as
     slopes), falling back to the secant of the rates once the value difference is rounding
     noise; a trial within tol of a bracket end moves tol inside it, which closes the bracket
     when the prediction holds.

   Every reported time is within [tol] of the event of the closure taken as exact
   (Spec.Search.window_mid); its binary64 rounding and model error are the caller's (a value
   error ε moves a crossing by ε/|rate|, Spec.Search.time_from_residual). *)

type sample = { mutable value : float; mutable rate : float }

type events = {
  times : float array;
  directions : int array;  (** +1 upward / rate − → +; −1 downward / rate + → −. *)
  targets : int array;  (** index into [targets] for [crossings], −1 otherwise. *)
  values : float array;  (** the target, 0, or the value at the extremum. *)
  evaluations : int;  (** closure calls. *)
}

(* ---- output buffer (amortised doubling, sorted by time at the end) ---- *)

type buf = {
  mutable n : int;
  mutable bt : float array;
  mutable bd : int array;
  mutable bk : int array;
  mutable bv : float array;
}

let buf () = { n = 0; bt = Array.create_float 16; bd = Array.make 16 0; bk = Array.make 16 0; bv = Array.create_float 16 }

let push b t d k v =
  let cap = Array.length b.bt in
  if b.n = cap then begin
    let nt = Array.create_float (2 * cap) and nd = Array.make (2 * cap) 0 in
    let nk = Array.make (2 * cap) 0 and nv = Array.create_float (2 * cap) in
    for i = 0 to cap - 1 do
      Array.unsafe_set nt i (Array.unsafe_get b.bt i);
      Array.unsafe_set nd i (Array.unsafe_get b.bd i);
      Array.unsafe_set nk i (Array.unsafe_get b.bk i);
      Array.unsafe_set nv i (Array.unsafe_get b.bv i)
    done;
    b.bt <- nt;
    b.bd <- nd;
    b.bk <- nk;
    b.bv <- nv
  end;
  Array.unsafe_set b.bt b.n t;
  Array.unsafe_set b.bd b.n d;
  Array.unsafe_set b.bk b.n k;
  Array.unsafe_set b.bv b.n v;
  b.n <- b.n + 1

(* Insertion sort by time (the scans emit in order except within one forced step). *)
let finish b evaluations =
  let n = b.n in
  let times = Array.create_float n and directions = Array.make n 0 in
  let targets = Array.make n 0 and values = Array.create_float n in
  for i = 0 to n - 1 do
    let t = Array.unsafe_get b.bt i and d = Array.unsafe_get b.bd i in
    let k = Array.unsafe_get b.bk i and v = Array.unsafe_get b.bv i in
    let j = ref (i - 1) in
    while !j >= 0 && Array.unsafe_get times !j > t do
      Array.unsafe_set times (!j + 1) (Array.unsafe_get times !j);
      Array.unsafe_set directions (!j + 1) (Array.unsafe_get directions !j);
      Array.unsafe_set targets (!j + 1) (Array.unsafe_get targets !j);
      Array.unsafe_set values (!j + 1) (Array.unsafe_get values !j);
      decr j
    done;
    Array.unsafe_set times (!j + 1) t;
    Array.unsafe_set directions (!j + 1) d;
    Array.unsafe_set targets (!j + 1) k;
    Array.unsafe_set values (!j + 1) v
  done;
  { times; directions; targets; values; evaluations }

(* Plain comparisons: Stdlib's Float.min/max (NaN and signed-zero handling) would link Melange's
   Float runtime, and every operand here is a number. *)
let[@inline] fmin (a : float) b = if a < b then a else b
let[@inline] fmax (a : float) b = if a > b then a else b
let[@inline] is_nan (x : float) = x <> x

(* Literals and a local exception: Stdlib's infinity, nan and Invalid_argument would link
   Melange's Stdlib module. *)
let inf = 1.0 /. 0.0
let neg_inf = -1.0 /. 0.0
let nan = 0.0 /. 0.0

exception Bad_input of string

let fail msg = raise (Bad_input msg)

let check_interval t0 t1 tol =
  if not (t0 <= t1 && t1 -. t0 < inf && t0 > neg_inf) then
    fail "search: expected finite t0 <= t1";
  if not (tol > 0.0 && tol < inf) then fail "search: expected finite tol > 0"

(* ---- parabola steps ---- *)

(** [Spec.Search.reach] in the cancellation-free form [Spec.Search.reach_stable] for [s >= 0]:
    the first h > 0 with s h + m/2 h² = g (g >= 0, m > 0). *)
let[@inline] reach g s m =
  if g >= inf then inf
  else
    let q = Float.sqrt ((s *. s) +. (2.0 *. m *. g)) in
    if s >= 0.0 then 2.0 *. g /. (s +. q) else (q -. s) /. m

(** [Spec.Search.enter] ([Spec.Search.enter_stable]) and [Spec.Search.leave]: the lower parabola
    r h − m/2 h² is >= g exactly on [enter, leave] (r > 0, 2 m g <= r²). *)
let[@inline] enter g r q = 2.0 *. g /. (r +. q)

let[@inline] leave r q m = (r +. q) /. m

(* The group rule (Spec.Search.group_halving with H = 4): evaluation 5 of each group bisects
   unless the first four halved the bracket. Measured on the native tests: H = 3, 4, 5 give
   4.98, 4.31, 4.20 refinement evaluations per station. *)
let group = 5

(* A free trial p for the bracket [a, b]: outside (or nan) → the midpoint; within tol of an end →
   tol inside that end, which closes the bracket to width tol when the prediction holds. *)
let tol_step_of tol p a b mid =
  if not (p >= a && p <= b) then mid
  else if p -. a < tol then if a +. tol < b then a +. tol else mid
  else if b -. p < tol then if b -. tol > a then b -. tol else mid
  else p

(* The zero of the chord through (a, ca), (b, cb) with ca, cb of opposite signs: inside [a, b]. *)
let false_position a ca b cb = a -. (ca *. (b -. a) /. (cb -. ca))

(** Evaluation cap from [Spec.Search.halvings_enough]: 5 ceil(log2(w0 / 2tol)) plus one group of
    rounding slack. *)
let max_evals w0 tol =
  let k = ref 0 and w = ref w0 in
  while !w > 2.0 *. tol && !k < 1100 do
    w := !w *. 0.5;
    incr k
  done;
  (group * !k) + group

(* ---- targets: the nearest levels above and below a lifted value ---- *)

(* First index i with targets.(i) > x (binary search; targets sorted ascending). *)
let upper_index (targets : float array) x =
  let lo = ref 0 and hi = ref (Array.length targets) in
  while !lo < !hi do
    let mid = (!lo + !hi) lsr 1 in
    if Array.unsafe_get targets mid > x then hi := mid else lo := mid + 1
  done;
  !lo

(* ---- crossings ---- *)

let crossings ~(f : (float -> sample -> unit)) ~(targets : float array) ~periodic ~t0 ~t1
    ~curvature:m ~rate_error:er ~tol =
  check_interval t0 t1 tol;
  if not (m > 0.0 && m < inf) then fail "search: expected finite curvature > 0";
  if not (er >= 0.0 && er < inf) then fail "search: expected finite rate_error >= 0";
  let n = Array.length targets in
  for i = 0 to n - 1 do
    let x = Array.unsafe_get targets i in
    if not (x = x && (i = 0 || Array.unsafe_get targets (i - 1) < x)) then
      fail "search: targets must be sorted, distinct numbers";
    if periodic && not (x >= 0.0 && x < 360.0) then
      fail "search: periodic targets must lie in [0, 360)"
  done;
  let s = { value = 0.0; rate = 0.0 } in
  let out = buf () in
  let evals = ref 0 in
  if n = 0 then finish out 0
  else begin
    (* The cap keeps er h + m/2 h² < 90°, so every lift is exact (Spec.Search.lift,
       Spec.Search.prediction). *)
    let cap = if periodic then reach 90.0 er m else inf in
    (* the levels just above (strictly) and at-or-below a lifted value v, with their gaps; the
       periodic gaps come from the reduced value, so they are exact and never negative *)
    let above_i = ref 0 and above = ref 0.0 and below_i = ref 0 and below = ref 0.0 in
    let gap_up = ref 0.0 and gap_dn = ref 0.0 in
    let locate v =
      if periodic then begin
        let x = Numerics.norm_deg v in
        let i = upper_index targets x in
        if i < n then (above_i := i; gap_up := Array.unsafe_get targets i -. x)
        else (above_i := 0; gap_up := Array.unsafe_get targets 0 +. 360.0 -. x);
        if i > 0 then (below_i := i - 1; gap_dn := x -. Array.unsafe_get targets (i - 1))
        else (below_i := n - 1; gap_dn := x +. 360.0 -. Array.unsafe_get targets (n - 1));
        above := v +. !gap_up;
        below := v -. !gap_dn
      end
      else begin
        let i = upper_index targets v in
        if i < n then (above_i := i; above := Array.unsafe_get targets i)
        else (above_i := -1; above := inf);
        if i > 0 then (below_i := i - 1; below := Array.unsafe_get targets (i - 1))
        else (below_i := -1; below := neg_inf);
        gap_up := !above -. v;
        gap_dn := v -. !below
      end
    in
    (* the next level strictly above / below a given level *)
    let next_up i lv =
      if periodic then if i + 1 < n then lv -. Array.unsafe_get targets i +. Array.unsafe_get targets (i + 1)
        else lv -. Array.unsafe_get targets i +. 360.0 +. Array.unsafe_get targets 0
      else if i + 1 < n then Array.unsafe_get targets (i + 1)
      else inf
    in
    let next_down i lv =
      if periodic then if i > 0 then lv -. Array.unsafe_get targets i +. Array.unsafe_get targets (i - 1)
        else lv -. Array.unsafe_get targets i -. 360.0 +. Array.unsafe_get targets (n - 1)
      else if i > 0 then Array.unsafe_get targets (i - 1)
      else neg_inf
    in
    let idx_up i = if i + 1 < n then i + 1 else if periodic then 0 else -1 in
    let idx_down i = if i > 0 then i - 1 else if periodic then n - 1 else -1 in
    (* One crossing can be reached twice: certified from one sample and then seen again as a sign
       change or an on-level sample after the step. Both reports lie within tol of the crossing,
       so a repeat of the last event (same target, turn, direction) within 4 tol is dropped; a
       genuine second crossing of a level in one direction needs an opposite crossing between. *)
    let last_level = ref nan and last_dir = ref 0 and last_i = ref (-1) and last_t = ref nan in
    let record t dir i lv =
      if
        not
          (dir = !last_dir && i = !last_i
          && Float.abs (t -. !last_t) <= 4.0 *. tol
          && ((not periodic) || Float.abs (lv -. !last_level) < 180.0))
      then begin
        push out t dir i (Array.unsafe_get targets i);
        last_level := lv;
        last_dir := dir;
        last_i := i;
        last_t := t
      end
    in
    let eval t =
      f t s;
      incr evals
    in
    let lift c x = if periodic then c +. Numerics.signed_deg (x -. c) else x in
    (* Refine one bracketed crossing of level lv: phi = lifted value − lv changes sign on [a, b]
       (dir +1: a below, b above). Newton from the last point (free trials), the certified window
       from the end before the crossing, the group rule (Spec.Search.group_halving). *)
    let refine a va ra b vb rb lv dir =
      let a = ref a and va = ref va and ra = ref ra in
      let b = ref b and vb = ref vb and rb = ref rb in
      (* x: last evaluated end (the one closer to the level to start) *)
      let x_left =
        ref (Float.abs (!va -. lv) <= Float.abs (!vb -. lv))
      in
      let result = ref nan in
      let k = ref 0 and wg = ref (!b -. !a) in
      let budget = max_evals (!b -. !a) tol in
      let used = ref 0 in
      while is_nan !result do
        (* certified window from the end before the crossing (Spec.Search.certify, applied to
           dir · f) *)
        let g = Float.of_int dir *. (lv -. !va) and r = Float.of_int dir *. !ra in
        let rm = r -. er in
        let certified =
          if g > 0.0 && rm > 0.0 && 2.0 *. m *. g <= rm *. rm then begin
            let q = Float.sqrt ((rm *. rm) -. (2.0 *. m *. g)) in
            let hu = reach g (r +. er) m and hc = enter g rm q in
            if hc -. hu <= 2.0 *. tol && !a +. hc <= !b then (
              result := !a +. (0.5 *. (hu +. hc));
              true)
            else false
          end
          else if g = 0.0 then (
            result := !a;
            true)
          else false
        in
        if not certified then begin
          if !b -. !a <= 2.0 *. tol || !used >= budget then result := !a +. (0.5 *. (!b -. !a))
          else begin
            let mid = !a +. (0.5 *. (!b -. !a)) in
            let trial =
              if !k = group - 1 && !b -. !a > 0.5 *. !wg then mid
              else begin
                let xv, xr, xt = if !x_left then (!va, !ra, !a) else (!vb, !rb, !b) in
                let p = xt -. ((xv -. lv) /. xr) in
                (* no usable Newton step (flat or noisy rate): false position on the bracket *)
                let p = if p > !a && p < !b then p else false_position !a (!va -. lv) !b (!vb -. lv) in
                tol_step_of tol p !a !b mid
              end
            in
            if trial <= !a || trial >= !b then result := mid
            else begin
              eval trial;
              incr used;
              let c = !va +. (!ra *. (trial -. !a)) in
              let v = lift c s.value in
              let phi = Float.of_int dir *. (v -. lv) in
              if phi < 0.0 then (
                a := trial;
                va := v;
                ra := s.rate;
                x_left := true)
              else if phi > 0.0 then (
                b := trial;
                vb := v;
                rb := s.rate;
                x_left := false)
              else result := trial;
              incr k;
              if !k = group then (
                k := 0;
                wg := !b -. !a)
            end
          end
        end
      done;
      !result
    in
    (* The scan. Convention: a value on a level counts as at-or-above it, so an upward crossing
       is the passage from below to at-or-above and a downward one the passage from at-or-above
       to below; a step from v0 to v' crosses exactly the levels in (min, max]. *)
    let t = ref t0 in
    eval t0;
    let v = ref s.value and r = ref s.rate in
    let continue = ref true in
    while !continue do
      locate !v;
      let rp = !r +. er and rm = !r -. er in
      let u = !above and iu = !above_i and gu = !gap_up in
      let d = ref !below and id = ref !below_i and gd = ref !gap_dn in
      (* gap to the level the step must not reach going up (u) and down (d) *)
      let gu = ref gu and u = ref u and iu = ref iu in
      let forced = ref false in
      if !gd = 0.0 then begin
        (* on a level (at-or-above it): leaving downward is found as a sign change after the
           step, refined to the last at-level time; upward is no event, except at t0 where the
           window starts on the level *)
        let at = !d and ai = !id in
        if rp < 0.0 then begin
          u := at;
          iu := ai;
          gu := 0.0;
          d := next_down ai at;
          id := idx_down ai;
          gd := !v -. !d
        end
        else if rm > 0.0 then (if !t = t0 then record t0 1 ai at)
        else forced := true
      end;
      if !t >= t1 then continue := false
      else begin
        let room = t1 -. !t in
        let h =
          if !forced then fmin tol room
          else begin
            (* certified crossing upward (Spec.Search.certify) or downward (certify for −f) *)
            let step =
              if !gu > 0.0 && rm > 0.0 && 2.0 *. m *. !gu <= rm *. rm && !iu >= 0 then begin
                let q = Float.sqrt ((rm *. rm) -. (2.0 *. m *. !gu)) in
                let hu = reach !gu rp m and hc = enter !gu rm q in
                if hc -. hu <= 2.0 *. tol && hc <= room then begin
                  record (!t +. (0.5 *. (hu +. hc))) 1 !iu !u;
                  (* past the level until leave; the next level above bounds the step *)
                  let u2 = next_up !iu !u in
                  fmax (fmin (fmin (reach (u2 -. !v) rp m) (leave rm q m)) (fmin room cap)) hc
                end
                else nan
              end
              else if !gd > 0.0 && rp < 0.0 && 2.0 *. m *. !gd <= rp *. rp && !id >= 0 then begin
                let nr = -.rp in
                let q = Float.sqrt ((nr *. nr) -. (2.0 *. m *. !gd)) in
                let hu = reach !gd (-.rm) m and hc = enter !gd nr q in
                if hc -. hu <= 2.0 *. tol && hc <= room then begin
                  record (!t +. (0.5 *. (hu +. hc))) (-1) !id !d;
                  let d2 = next_down !id !d in
                  fmax (fmin (fmin (reach (!v -. d2) (-.rm) m) (leave nr q m)) (fmin room cap)) hc
                end
                else nan
              end
              else nan
            in
            if step = step then step
            else begin
              (* the safe step (Spec.Search.safe_step) *)
              let h = fmin (fmin (reach !gu rp m) (reach !gd (-.rm) m)) (fmin room cap) in
              if h < tol then fmin tol room else h
            end
          end
        in
        (* every step is at least the forced minimum tol (or the rest of the window): a certified
           step bounded by a second level a few ulps above the first can be shorter than the
           spacing of binary64 times and would not advance t. The levels a forced step passes are
           still found by the sign-change pass below (Spec.Search.sign_change); only two crossings
           of one level within tol go unseen, the documented exception. *)
        let h = if h < tol then fmin tol room else h in
        let t' = if h >= room then t1 else !t +. h in
        let h = t' -. !t in
        let v0 = !v and r0 = !r and ta = !t in
        eval t';
        let v' = lift (v0 +. (r0 *. h)) s.value and r' = s.rate in
        (* sign changes across the step (after forced steps, certified steps and rounding): the
           levels in (min, max], each refined in its bracket (Spec.Search.sign_change) *)
        if v' <> v0 then begin
          let up = v' > v0 in
          let lo = if up then v0 else v' and hi = if up then v' else v0 in
          locate lo;
          let lv = ref !above and li = ref !above_i in
          while !li >= 0 && !lv <= hi do
            let dir = if up then 1 else -1 in
            let tc = refine ta v0 r0 t' v' r' !lv dir in
            record tc dir !li !lv;
            let nl = next_up !li !lv in
            li := idx_up !li;
            lv := nl
          done
        end;
        v := v';
        r := r';
        t := t'
      end
    done;
    finish out !evals
  end

(* ---- sign-change scans: roots of the value, extrema (roots of the rate) ---- *)

(* Root of the derivative of the cubic Hermite interpolant through two points (τ = 0, 1) with rates
   ra, rb and mean slope dm: q(τ) = A τ² + B τ + C, q(0) = ra, q(1) = rb. With a sign change the
   root in [0, 1]; otherwise (extrapolation from two points on one side) the root nearest τ = 1. *)
let hermite_root ra rb dm =
  let qa = (3.0 *. (ra +. rb)) -. (6.0 *. dm) in
  let qb = (6.0 *. dm) -. (4.0 *. ra) -. (2.0 *. rb) in
  let qc = ra in
  let disc = (qb *. qb) -. (4.0 *. qa *. qc) in
  if Float.abs qa <= 1e-12 *. (Float.abs qb +. Float.abs qc) then -.qc /. qb
  else if disc < 0.0 then nan
  else begin
    let sq = Float.sqrt disc in
    let qq = if qb >= 0.0 then -0.5 *. (qb +. sq) else -0.5 *. (qb -. sq) in
    let x1 = qq /. qa and x2 = if qq <> 0.0 then qc /. qq else nan in
    if ra *. rb < 0.0 then (if x1 >= 0.0 && x1 <= 1.0 then x1 else x2)
    else if Float.abs (x1 -. 1.0) <= Float.abs (x2 -. 1.0) then x1
    else x2
  end

(* Value of the cubic Hermite interpolant at τ ∈ [0, 1]. *)
let hermite_value va vb ra rb w tau =
  let t2 = tau *. tau in
  let t3 = t2 *. tau in
  (((2.0 *. t3) -. (3.0 *. t2) +. 1.0) *. va)
  +. ((t3 -. (2.0 *. t2) +. tau) *. w *. ra)
  +. (((-2.0 *. t3) +. (3.0 *. t2)) *. vb)
  +. ((t3 -. t2) *. w *. rb)

let sign_scan ~use_rate ~(f : (float -> sample -> unit)) ~periodic ~t0 ~t1 ~step ~tol =
  check_interval t0 t1 tol;
  if not (step > 0.0 && step < inf) then fail "search: expected finite step > 0";
  let s = { value = 0.0; rate = 0.0 } in
  let out = buf () in
  let evals = ref 0 in
  let eval t =
    f t s;
    incr evals
  in
  let lift prev x = if periodic then prev +. Numerics.signed_deg (x -. prev) else x in
  let norm v = if periodic then Numerics.norm_deg v else v in
  let comp v r = if use_rate then r else v in
  (* Refine a sign change of the component on [a, b]; returns the time, writes the value. *)
  let value_at = ref 0.0 in
  let refine a va ra b vb rb =
    let a = ref a and va = ref va and ra = ref ra in
    let b = ref b and vb = ref vb and rb = ref rb in
    let sa = comp !va !ra < 0.0 in
    (* the last evaluated end *)
    let x_left = ref (Float.abs (comp !va !ra) <= Float.abs (comp !vb !rb)) in
    (* the predictor's two points, p2 the one with the smaller |component| (the ends to start) *)
    let p1t = ref (if !x_left then !b else !a) and p2t = ref (if !x_left then !a else !b) in
    let p1v = ref (if !x_left then !vb else !va) and p2v = ref (if !x_left then !va else !vb) in
    let p1r = ref (if !x_left then !rb else !ra) and p2r = ref (if !x_left then !ra else !rb) in
    let result = ref nan in
    let k = ref 0 and wg = ref (!b -. !a) in
    let budget = max_evals (!b -. !a) tol in
    let used = ref 0 in
    while is_nan !result do
      let w = !b -. !a in
      let mid = !a +. (0.5 *. w) in
      if w <= 2.0 *. tol || !used >= budget then result := mid
      else begin
        let trial =
          if !k = group - 1 && w > 0.5 *. !wg then mid
          else begin
            let p =
              if use_rate then begin
                (* Hermite through the predictor's two points; once they are so close that the
                   value difference is rounding noise, the secant of the rates *)
                let w2 = !p2t -. !p1t in
                let noise = 4e-16 *. (1.0 +. Float.abs !p2v) /. Float.abs w2 in
                if noise < 1e-6 *. (Float.abs !p1r +. Float.abs !p2r) then
                  !p1t +. (w2 *. hermite_root !p1r !p2r ((!p2v -. !p1v) /. w2))
                else !p2t -. (!p2r *. w2 /. (!p2r -. !p1r))
              end
              else if !x_left then !a -. (!va /. !ra)
              else !b -. (!vb /. !rb)
            in
            (* no usable prediction (equal noisy rates, flat value): false position on the bracket *)
            let p = if p > !a && p < !b then p else false_position !a (comp !va !ra) !b (comp !vb !rb) in
            tol_step_of tol p !a !b mid
          end
        in
        if trial <= !a || trial >= !b then result := mid
        else begin
          eval trial;
          incr used;
          let v = lift !va s.value and r = s.rate in
          (* the predictor's two points: the two evaluations with the smallest |component| (the
             nearest to a simple root), p2 the better *)
          let ac = Float.abs (comp v r) in
          if ac <= Float.abs (comp !p2v !p2r) then begin
            p1t := !p2t;
            p1v := !p2v;
            p1r := !p2r;
            p2t := trial;
            p2v := v;
            p2r := r
          end
          else if ac < Float.abs (comp !p1v !p1r) then begin
            p1t := trial;
            p1v := v;
            p1r := r
          end;
          let c = comp v r in
          if c = 0.0 then result := trial
          else if c < 0.0 = sa then (
            a := trial;
            va := v;
            ra := r;
            x_left := true)
          else (
            b := trial;
            vb := v;
            rb := r;
            x_left := false);
          incr k;
          if !k = group then (
            k := 0;
            wg := !b -. !a)
        end
      end
    done;
    let w = !b -. !a in
    value_at :=
      if use_rate then
        norm (hermite_value !va !vb !ra !rb w (if w > 0.0 then (!result -. !a) /. w else 0.0))
      else 0.0;
    !result
  in
  let t = ref t0 in
  eval t0;
  let v = ref s.value and r = ref s.rate in
  (* sign of the last nonzero component, and a pending exact zero since then *)
  let last_sign = ref 0 and zero_t = ref nan and zero_v = ref 0.0 in
  let c0 = comp !v !r in
  if c0 = 0.0 then (
    zero_t := t0;
    zero_v := norm !v)
  else last_sign := if c0 > 0.0 then 1 else -1;
  while !t < t1 do
    let room = t1 -. !t in
    let t' = if step >= room then t1 else !t +. step in
    eval t';
    let v' = lift !v s.value and r' = s.rate in
    let c = comp v' r' in
    if c = 0.0 then begin
      if is_nan !zero_t then (
        zero_t := t';
        zero_v := norm v')
    end
    else begin
      let sg = if c > 0.0 then 1 else -1 in
      if not (is_nan !zero_t) then begin
        (* an exact zero at a sample: an event when the sign changes across it, or at t0 *)
        if !last_sign <> sg then push out !zero_t sg (-1) (if use_rate then !zero_v else 0.0);
        zero_t := nan
      end
      else if !last_sign = -sg then begin
        let tc = refine !t !v !r t' v' r' in
        push out tc sg (-1) !value_at
      end;
      last_sign := sg
    end;
    v := v';
    r := r';
    t := t'
  done;
  (* an exact zero at t1 closes a sign run *)
  if (not (is_nan !zero_t)) && !last_sign <> 0 && !zero_t > t0 then
    push out !zero_t (- !last_sign) (-1) (if use_rate then !zero_v else 0.0);
  finish out !evals

(** Sign changes of the value (zeros), assuming zeros more than [step] apart. Direction: the sign
    after the zero. *)
let roots ~f ~t0 ~t1 ~step ~tol = sign_scan ~use_rate:false ~f ~periodic:false ~t0 ~t1 ~step ~tol

(** Sign changes of the rate (stations), assuming they are more than [step] apart. Direction +1:
    a minimum of the value (rate − → +); −1: a maximum. [values] holds the (reduced, when
    [periodic]) value at each extremum. *)
let extrema ~f ~periodic ~t0 ~t1 ~step ~tol =
  sign_scan ~use_rate:true ~f ~periodic ~t0 ~t1 ~step ~tol
