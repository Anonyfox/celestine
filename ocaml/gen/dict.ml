(* Matching pursuit over a dictionary of integer combinations of fundamental arguments (stage D).
   The represented function is
     Σ_m (c₀ + c₁T + c₂T²) cos θ_m(t) + (s₀ + s₁T + s₂T²) sin θ_m(t),   θ_m = Σ_j k_mj Λ_j(t),
   with Λ_j the derived mean longitudes (polynomials). Frequencies are exact by construction, so
   near-resonant long-period terms (e.g. 2λ_J − 5λ_S) are represented as single terms. Selection
   by windowed projection; amplitudes by local least squares; Gauss–Seidel re-fit sweeps. *)

type term = { k : int array; c : float array; (* c0 s0 c1 s1 c2 s2 c3 s3 c4 s4 *) order : int }

(* argument values Λ_j at every sample: args.(j).(i) *)
let theta (args : float array array) k i =
  let r = ref 0.0 in
  Array.iteri (fun j kj -> if kj <> 0 then r := !r +. (float_of_int kj *. args.(j).(i))) k;
  !r

let eval_term args (ts : float array) t i =
  let th = theta args t.k i in
  let tc = ts.(i) /. 36525.0 in
  let cs = cos th and sn = sin th in
  let c = t.c in
  let pc = ref 0.0 and ps = ref 0.0 in
  for o = 4 downto 0 do
    pc := c.(2 * o) +. (tc *. !pc);
    ps := c.((2 * o) + 1) +. (tc *. !ps)
  done;
  (!pc *. cs) +. (!ps *. sn)

let fit_term args ts (r : float array) k order =
  let m = 2 * (order + 1) in
  let n = Array.length ts in
  let a = Array.make (m * m) 0.0 and b = Array.make m 0.0 and phi = Array.make m 0.0 in
  for i = 0 to n - 1 do
    let th = theta args k i in
    let tc = ts.(i) /. 36525.0 in
    let cs = cos th and sn = sin th in
    let p = ref 1.0 in
    for o = 0 to order do
      phi.(2 * o) <- !p *. cs; phi.((2 * o) + 1) <- !p *. sn; p := !p *. tc
    done;
    for x = 0 to m - 1 do
      b.(x) <- b.(x) +. (phi.(x) *. r.(i));
      for y = 0 to x do a.((x * m) + y) <- a.((x * m) + y) +. (phi.(x) *. phi.(y)) done
    done
  done;
  for x = 0 to m - 1 do for y = x + 1 to m - 1 do a.((x * m) + y) <- a.((y * m) + x) done done;
  let sol = Fit.cholesky_solve m a b in
  let c = Array.make 10 0.0 in
  Array.blit sol 0 c 0 m;
  { k; c; order }

let apply args ts (r : float array) t sign =
  Array.iteri (fun i _ -> r.(i) <- r.(i) -. (sign *. eval_term args ts t i)) r

(* windowed projection magnitudes of r on e^{iθ} for every candidate, via per-sample complex
   powers of e^{iΛ_j} (table pw.(j).(kmax + k) at the current sample) *)
let projections ?(stride = 1) args ts (r : float array) (cands : int array array) kmax =
  let n = Array.length ts in
  let nj = Array.length args in
  let nc = Array.length cands in
  let sr = Array.make nc 0.0 and si = Array.make nc 0.0 in
  (* also the projection on T·e^{iθ} (T scaled to ±1 over the span), which an even window would
     miss for odd secular modulations of a line *)
  let tr = Array.make nc 0.0 and ti = Array.make nc 0.0 in
  let tspan = Float.max (Float.abs ts.(0)) (Float.abs ts.(n - 1)) in
  let pr = Array.make_matrix nj ((2 * kmax) + 1) 0.0 and pi = Array.make_matrix nj ((2 * kmax) + 1) 0.0 in
  let i = ref 0 in
  while !i < n do
    let i' = !i in
    i := !i + stride;
    let i = i' in
    let w = (0.5 -. (0.5 *. cos (2.0 *. Float.pi *. float_of_int i /. float_of_int (n - 1)))) *. r.(i) in
    if w <> 0.0 then begin
      for j = 0 to nj - 1 do
        let c = cos args.(j).(i) and s = sin args.(j).(i) in
        pr.(j).(kmax) <- 1.0; pi.(j).(kmax) <- 0.0;
        for kk = 1 to kmax do
          let a = pr.(j).(kmax + kk - 1) and b = pi.(j).(kmax + kk - 1) in
          pr.(j).(kmax + kk) <- (a *. c) -. (b *. s); pi.(j).(kmax + kk) <- (a *. s) +. (b *. c);
          pr.(j).(kmax - kk) <- pr.(j).(kmax + kk); pi.(j).(kmax - kk) <- -.pi.(j).(kmax + kk)
        done
      done;
      for m = 0 to nc - 1 do
        let k = cands.(m) in
        let zr = ref 1.0 and zi = ref 0.0 in
        for j = 0 to nj - 1 do
          let kj = Array.unsafe_get k j in
          if kj <> 0 then begin
            let a = pr.(j).(kmax + kj) and b = pi.(j).(kmax + kj) in
            let nr = (!zr *. a) -. (!zi *. b) in
            zi := (!zr *. b) +. (!zi *. a); zr := nr
          end
        done;
        sr.(m) <- sr.(m) +. (w *. !zr); si.(m) <- si.(m) -. (w *. !zi);
        let wt = w *. ts.(i) /. tspan in
        tr.(m) <- tr.(m) +. (wt *. !zr); ti.(m) <- ti.(m) -. (wt *. !zi)
      done
    end
  done;
  let wsum = float_of_int (n / stride) /. 2.0 in
  (* the T-weighted sum is normalised by Σ w T² ≈ wsum/3 for a line of amplitude ∝ T *)
  Array.init nc (fun m ->
    Float.max (2.0 *. Float.sqrt ((sr.(m) *. sr.(m)) +. (si.(m) *. si.(m))) /. wsum)
      (2.0 *. 3.0 *. Float.sqrt ((tr.(m) *. tr.(m)) +. (ti.(m) *. ti.(m))) /. wsum))

let maxabs a = Array.fold_left (fun m x -> Float.max m (Float.abs x)) 0.0 a

(** Pursue [r] (modified to the residual) with terms from [cands] until max |r| < [tol]. *)
let pursue ?(stride = 1) ~args ~ts ~cands ~kmax ~tol ~max_terms ?(per_round = 40) (r : float array) =
  let terms = ref [] in
  let chosen = Hashtbl.create 256 in
  let stop = ref false in
  while not !stop do
    let p = projections ~stride args ts r cands kmax in
    let order = Array.init (Array.length cands) (fun i -> i) in
    Array.sort (fun a b -> compare p.(b) p.(a)) order;
    let taken = ref 0 in
    Array.iter
      (fun m ->
        if !taken < per_round && p.(m) > tol *. 0.2 && not (Hashtbl.mem chosen m)
           && List.length !terms < max_terms then begin
          let amp = p.(m) in
          let ord =
            if amp > tol *. 3000.0 then 4 else if amp > tol *. 1000.0 then 3
            else if amp > tol *. 200.0 then 2 else if amp > tol *. 10.0 then 1 else 0 in
          let t = fit_term args ts r cands.(m) ord in
          apply args ts r t 1.0;
          Hashtbl.replace chosen m ();
          terms := t :: !terms;
          incr taken
        end)
      order;
    if !taken = 0 || maxabs r < tol || List.length !terms >= max_terms then stop := true
  done;
  for _ = 1 to 2 do
    terms := List.map (fun t -> apply args ts r t (-1.0); let t' = fit_term args ts r t.k t.order in apply args ts r t' 1.0; t') !terms
  done;
  List.rev !terms

(* Orthogonal matching pursuit with a joint least-squares solve. Columns: the polynomial
   (Legendre on T/10, degree [pdeg]) and, for each selected term, cos θ·Tᵒ and sin θ·Tᵒ for
   o = 0..order. Selection by windowed projection of the current residual (full samples, every
   [stride]th); the joint solve uses every [fstride]th sample with an incrementally updated normal
   matrix; the residual is then re-evaluated on all samples. Stops when max |residual| < [tol] or
   [max_terms] terms are selected. Returns (polynomial coefficients in Legendre form, terms). *)
let omp ?(stride = 1) ?(fstride = 4) ?(batch = 40) ~pdeg ~args ~ts ~cands ~kmax ~tol ~max_terms (y : float array) =
  let n = Array.length ts in
  let rows = Array.init ((n + fstride - 1) / fstride) (fun i -> i * fstride) in
  let nr = Array.length rows in
  (* column storage on the solve rows *)
  let cols = ref [||] in
  let add_col f = cols := Array.append !cols [| Array.map f rows |] in
  for d = 0 to pdeg do
    add_col (fun i -> let o = Array.make (pdeg + 1) 0.0 in Fit.legendre pdeg (ts.(i) /. 36525.0 /. 10.0) o 0; o.(d))
  done;
  let gram = ref [||] and rhs = ref [||] in
  let extend_gram () =
    let c = !cols in
    let m = Array.length c and m0 = Array.length !rhs in
    let g = Array.make_matrix m m 0.0 in
    Array.iteri (fun i row -> Array.blit row 0 g.(i) 0 (Array.length row)) !gram;
    for j = m0 to m - 1 do
      for i = 0 to j do
        let s = ref 0.0 in
        let ci = c.(i) and cj = c.(j) in
        for r = 0 to nr - 1 do s := !s +. (Array.unsafe_get ci r *. Array.unsafe_get cj r) done;
        g.(i).(j) <- !s; g.(j).(i) <- !s
      done
    done;
    let b = Array.make m 0.0 in
    Array.blit !rhs 0 b 0 m0;
    for j = m0 to m - 1 do
      let s = ref 0.0 in
      for r = 0 to nr - 1 do s := !s +. (c.(j).(r) *. y.(rows.(r))) done;
      b.(j) <- !s
    done;
    gram := g; rhs := b
  in
  extend_gram ();
  let solve () =
    let m = Array.length !rhs in
    let a = Array.make (m * m) 0.0 in
    let tr = ref 0.0 in
    for i = 0 to m - 1 do tr := !tr +. !gram.(i).(i) done;
    let ridge = 1e-10 *. !tr /. float_of_int m in
    for i = 0 to m - 1 do for j = 0 to m - 1 do a.((i * m) + j) <- !gram.(i).(j) +. (if i = j then ridge else 0.0) done done;
    Fit.cholesky_solve m a !rhs
  in
  (* selected terms: candidate index → (k, column indices of each order); a term that resurfaces is
     upgraded by one modulation order (up to T⁴) instead of being blocked *)
  let terms = ref [] in
  let chosen = Hashtbl.create 512 in
  let residual coef =
    let r = Array.copy y in
    let o = Array.make (pdeg + 1) 0.0 in
    Array.iteri (fun i t ->
      Fit.legendre pdeg (t /. 36525.0 /. 10.0) o 0;
      let s = ref 0.0 in
      for d = 0 to pdeg do s := !s +. (coef.(d) *. o.(d)) done;
      List.iter (fun m ->
        let k, colsq = Hashtbl.find chosen m in
        let th = theta args k i in
        let u = t /. 365250.0 in
        let cs = cos th and sn = sin th in
        List.iter (fun (q, c0) ->
          let p = u ** float_of_int q in
          s := !s +. (p *. ((coef.(c0) *. cs) +. (coef.(c0 + 1) *. sn)))) colsq) !terms;
      r.(i) <- r.(i) -. !s) ts;
    r
  in
  let add_order m k q =
    let c0 = Array.length !cols in
    add_col (fun i -> let u = ts.(i) /. 365250.0 in cos (theta args k i) *. (u ** float_of_int q));
    add_col (fun i -> let u = ts.(i) /. 365250.0 in sin (theta args k i) *. (u ** float_of_int q));
    match Hashtbl.find_opt chosen m with
    | None -> Hashtbl.replace chosen m (k, [ (q, c0) ]); terms := !terms @ [ m ]
    | Some (k, l) -> Hashtbl.replace chosen m (k, l @ [ (q, c0) ])
  in
  let coef = ref (solve ()) in
  let r = ref (residual !coef) in
  let stop = ref false in
  while not !stop do
    let p = projections ~stride args ts !r cands kmax in
    let order = Array.init (Array.length cands) (fun i -> i) in
    Array.sort (fun a b -> compare p.(b) p.(a)) order;
    let taken = ref 0 in
    Array.iter
      (fun m ->
        if !taken < batch && p.(m) > tol *. 0.1 then begin
          let k = cands.(m) in
          match Hashtbl.find_opt chosen m with
          | None when List.length !terms < max_terms ->
              let amp = p.(m) in
              let ord = if amp > tol *. 3000.0 then 4 else if amp > tol *. 1000.0 then 3
                else if amp > tol *. 200.0 then 2 else if amp > tol *. 10.0 then 1 else 0 in
              for q = 0 to ord do add_order m k q done;
              incr taken
          | Some (_, l) when List.length l < 5 ->
              add_order m k (List.length l);
              incr taken
          | _ -> ()
        end)
      order;
    if !taken = 0 then stop := true
    else begin
      extend_gram ();
      coef := solve ();
      r := residual !coef;
      if maxabs !r < tol then stop := true
    end
  done;
  let poly = Array.sub !coef 0 (pdeg + 1) in
  (* back from u = T/10 to powers of T *)
  let terms = List.map (fun m ->
    let k, colsq = Hashtbl.find chosen m in
    let c = Array.make 10 0.0 in
    let order = List.fold_left (fun a (q, _) -> max a q) 0 colsq in
    List.iter (fun (q, c0) ->
      let f = 10.0 ** float_of_int q in
      c.(2 * q) <- !coef.(c0) /. f;
      c.((2 * q) + 1) <- !coef.(c0 + 1) /. f) colsq;
    { k; c; order }) !terms in
  (poly, terms, !r)
