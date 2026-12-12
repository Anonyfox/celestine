import Celestine.HarmonicPolynomial
import Celestine.HarmonicReduction
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Deriv

namespace Celestine.HarmonicSeries
open HarmonicReduction HarmonicPolynomial DeltaT.FloatAudit

private theorem trig_lipschitz {g : ℝ → ℝ} (hg : Differentiable ℝ g)
    (bound : ∀ t, |deriv g t| ≤ 1) (u v : ℝ) : |g u-g v| ≤ |u-v| := by
  have lip : LipschitzWith 1 g := lipschitzWith_of_nnnorm_deriv_le hg (fun t => by
    change ‖deriv g t‖ ≤ (1:ℝ)
    exact bound t)
  simpa [Real.dist_eq] using lip.dist_le_mul u v

theorem cos_shift (u v : ℝ) : |Real.cos u-Real.cos v| ≤ |u-v| :=
  trig_lipschitz Real.differentiable_cos (by simp [Real.deriv_cos,Real.abs_sin_le_one]) u v

theorem sin_shift (u v : ℝ) : |Real.sin u-Real.sin v| ≤ |u-v| :=
  trig_lipschitz Real.differentiable_sin (by simp [Real.deriv_sin,Real.abs_cos_le_one]) u v

noncomputable def indexOf (rnd : ℝ → ℝ) (qf : Bool) (x : ℝ) :=
  rnd (rnd (intermediate rnd qf (x*invPi)+magic)-magic)
noncomputable def reduced (rnd : ℝ → ℝ) (qf lf : Bool) (x : ℝ) :=
  let n := indexOf rnd qf x
  rnd (rnd (x-rnd (n*HarmonicPhase.high))-intermediate rnd lf (n*HarmonicPhase.low))

/-- Runs admits a fused multiply-add by taking the unrounded intermediate
    product as its witness. No independent product rounding is charged. -/
theorem fused {x a b c u v w result}
    (ha : Runs x a u) (hb : Runs x b v) (hc : Runs x c w)
    (last : Rounded (u*v+w) result) : Runs x (.plus (.times a b) c) result := by
  apply Runs.plus (Runs.times ha hb ?_) hc last
  simp only [Rounded,sub_self,abs_zero]
  unfold DeltaT.FloatAudit.u tiny
  push_cast
  positivity

/-- The mask used by the compiled sign calculation is the low bit of a
    signed integer. Euclidean remainder works for negative indices too. -/
theorem parity (i : ℤ) : (1-2*(i%2) : ℤ) = ((-1:ℝ)^i) := by
  rcases Int.even_or_odd i with h|h
  · rw [h.neg_one_zpow]; simp [Int.even_iff.mp h]
  · rw [h.neg_one_zpow]; simp [Int.odd_iff.mp h]

/-- End-to-end absolute error for a finite input on the polynomial path.
    The second argument to Runs is the exact two-chain OCaml graph. -/
theorem fast {rnd} (f : Nearest rnd) (qf lf : Bool) (x s c : ℝ) (domain : |x| ≤ 1048576)
    (sr : Runs (reduced rnd qf lf x) sinGraph s) (cr : Runs (reduced rnd qf lf x) cosGraph c) :
    ∃ i : ℤ, indexOf rnd qf x = i ∧
      |(1-2*(i%2) : ℤ)*s-Real.sin x| ≤ 35/10^16 ∧
      |(1-2*(i%2) : ℤ)*c-Real.cos x| ≤ 35/10^16 := by
  obtain ⟨i,hi,_,hr,he⟩ := reduction f qf lf x domain
  change |reduced rnd qf lf x| ≤ _ at hr
  change |reduced rnd qf lf x-_| ≤ _ at he
  refine ⟨i,hi,?_⟩
  have glue (g : ℝ → ℝ) (v : ℝ)
      (phase : g x = (-1:ℝ)^i*g (x-i*Real.pi))
      (result : |v-g (reduced rnd qf lf x)| ≤ 31/10^16)
      (shift : |g (reduced rnd qf lf x)-g (x-i*Real.pi)| ≤ |reduced rnd qf lf x-(x-i*Real.pi)|) :
      |(1-2*(i%2) : ℤ)*v-g x| ≤ 35/10^16 := by
    have sign : |(-1:ℝ)^i| = 1 := by
      rcases Int.even_or_odd i with h|h <;> simp [h.neg_one_zpow]
    rw [parity, phase, ← mul_sub, abs_mul, sign, one_mul]
    have h := abs_sub_le v (g (reduced rnd qf lf x)) (g (x-i*Real.pi))
    linarith
  exact ⟨glue _ _ (HarmonicPhase.phase x i).1 (sin_error _ _ hr sr) (sin_shift ..),
         glue _ _ (HarmonicPhase.phase x i).2 (cos_error _ _ hr cr) (cos_shift ..)⟩

/-- Constant VSOP terms have an exactly known value and rate for every tau. -/
theorem constant_term (a t : ℝ) :
    a * Real.cos (0+0*t) = a ∧ -a*0*Real.sin (0+0*t) = 0 := by simp

/-- Differentiate a stored VSOP triple before summing orders. Units here
    are per unit tau; the caller divides by days per Julian millennium. -/
theorem term_derivative (a b c t : ℝ) :
    HasDerivAt (fun u => a*Real.cos (b+c*u)) (-a*c*Real.sin (b+c*t)) t := by
  convert (((hasDerivAt_id t).const_mul c).const_add b).cos.const_mul a using 1
  simp only [id_eq]; ring

/-- One step of simultaneous Horner evaluation and differentiation. -/
theorem order_derivative {v s : ℝ → ℝ} {d q t : ℝ}
    (hv : HasDerivAt v d t) (hs : HasDerivAt s q t) :
    HasDerivAt (fun u => v u*u+s u) (d*t+v t+q) t := by
  simpa using (hv.mul (hasDerivAt_id t)).add hs

structure Term where
  amplitude : ℝ
  phase : ℝ
  frequency : ℝ

noncomputable def coefficient : List Term → ℝ → ℝ
  | [], _ => 0
  | h::tail, t => h.amplitude*Real.cos (h.phase+h.frequency*t) + coefficient tail t

noncomputable def frequencyRate : List Term → ℝ → ℝ
  | [], _ => 0
  | h::tail, t => -h.amplitude*h.frequency*Real.sin (h.phase+h.frequency*t) + frequencyRate tail t

theorem coefficient_derivative (terms : List Term) (t : ℝ) :
    HasDerivAt (coefficient terms) (frequencyRate terms t) t := by
  induction terms with
  | nil => exact hasDerivAt_const _ _
  | cons h tail ih => exact (term_derivative _ _ _ _).add ih

/-- Order zero is stored first; the OCaml loop consumes this list in reverse.
    A full derivative starts at zero at the highest order. -/
noncomputable def seriesValue : List (List Term) → ℝ → ℝ
  | [], _ => 0
  | h::tail, t => seriesValue tail t*t+coefficient h t

noncomputable def seriesRate : List (List Term) → ℝ → ℝ
  | [], _ => 0
  | h::tail, t => seriesRate tail t*t+seriesValue tail t+frequencyRate h t

theorem full_rate (orders : List (List Term)) (t : ℝ) :
    HasDerivAt (seriesValue orders) (seriesRate orders t) t := by
  induction orders with
  | nil => exact hasDerivAt_const _ _
  | cons h tail ih => exact order_derivative ih (coefficient_derivative h t)

/-- The uncertainty of a single trigonometric value includes the rounded
    frequency*time and subsequent phase addition. -/
theorem phase_input (b c t product arg : ℝ) (hp : Rounded (c*t) product)
    (ha : Rounded (b+product) arg) :
    |arg-(b+c*t)| ≤ (u:ℝ)*(|c*t|+|b+product|)+2*tiny := by
  have h := abs_add_le (arg-(b+product)) (product-c*t)
  rw [show arg-(b+product)+(product-c*t) = arg-(b+c*t) by ring] at h
  unfold Rounded at hp ha; linarith

theorem term_trig {g : ℝ → ℝ} {a b c t product arg v e : ℝ}
    (lip : ∀ x y, |g x-g y| ≤ |x-y|) (kernel : |v-g arg| ≤ e)
    (hp : Rounded (c*t) product) (ha : Rounded (b+product) arg) :
    |a*v-a*g (b+c*t)| ≤ |a| * (e + (u:ℝ)*(|c*t|+|b+product|)+2*tiny) := by
  rw [← mul_sub, abs_mul]
  apply mul_le_mul_of_nonneg_left _ (abs_nonneg _)
  have := (lip arg (b+c*t)).trans (phase_input _ _ _ _ _ hp ha)
  linarith [abs_sub_le v (g arg) (g (b+c*t))]

/-- Add one weighted term to a running sum. The two noise terms account
    for the actual rounded product and accumulation. Use weight -a*c for
    a rate term, including uncertainty in the rounded coefficient product. -/
theorem accumulate {s v a w g h p next e ea eg : ℝ}
    (prior : |s-v| ≤ e) (amplitude : |w-a| ≤ ea) (trig : |h-g| ≤ eg)
    (unit : |g| ≤ 1) (prod : Rounded (w*h) p) (add : Rounded (s+p) next) :
    |next-(v+a*g)| ≤ e + |w| * eg + ea +
      ((u:ℝ)*|w*h|+tiny) + ((u:ℝ)*|s+p|+tiny) := by
  have term := abs_add_le (w*(h-g)) ((w-a)*g)
  rw [show w*(h-g)+(w-a)*g = w*h-a*g by ring, abs_mul,abs_mul] at term
  have a₁ := mul_le_mul_of_nonneg_left trig (abs_nonneg w)
  have a₂ := mul_le_mul amplitude unit (abs_nonneg _) ((abs_nonneg _).trans amplitude)
  have h₁ := abs_sub_le next (s+p) (v+a*g)
  have h₂ := abs_add_le (s-v) (p-a*g)
  have h₃ := abs_sub_le p (w*h) (a*g)
  rw [show s-v+(p-a*g) = s+p-(v+a*g) by ring] at h₂
  unfold Rounded at prod add
  linarith

/-- Relaxing a full rate to a selected set costs at most the sum of the
    omitted absolute weighted frequencies, irrespective of phase. -/
theorem omitted (terms : List (ℝ × ℝ)) :
    |(terms.map (fun (w,φ) => w*Real.sin φ)).sum| ≤ (terms.map (fun p => |p.1|)).sum := by
  induction terms with
  | nil => simp
  | cons p tail ih =>
    rcases p with ⟨w,φ⟩
    simp only [List.map_cons,List.sum_cons]
    apply (abs_add_le ..).trans (add_le_add _ ih)
    rw [abs_mul]
    simpa using mul_le_mul_of_nonneg_left (Real.abs_sin_le_one φ) (abs_nonneg w)

/-- A trace of the forward-order amplitude loop, including each rounded
    product and addition. Each term supplies bounds on its stored weight
    and trigonometric value. The same induction applies to rates. -/
inductive SumTrace : ℝ → ℝ → ℝ → Prop where
  | zero : SumTrace 0 0 0
  | term {s v e w a h g ea eg p next : ℝ} :
    SumTrace s v e → |w-a| ≤ ea → |h-g| ≤ eg → |g| ≤ 1 →
    Rounded (w*h) p → Rounded (s+p) next →
    SumTrace next (v+a*g) (e + |w| * eg + ea +
      ((u:ℝ)*|w*h|+tiny) + ((u:ℝ)*|s+p|+tiny))

theorem sum_error {s v e} (trace : SumTrace s v e) : |s-v| ≤ e := by
  induction trace with
  | zero => norm_num
  | term _ a g unit p next ih => exact accumulate ih a g unit p next

/-- Error propagation for multiplying a partial sum by tau and adding
    the current order. Value and derivative use the same primitive. -/
theorem horner_step {s v e t p a b f next : ℝ} (prior : |s-v| ≤ e)
    (order : |a-b| ≤ f) (prod : Rounded (s*t) p) (add : Rounded (p+a) next) :
    |next-(v*t+b)| ≤ |t| * e + f + ((u:ℝ)*|s*t|+tiny) + ((u:ℝ)*|p+a|+tiny) := by
  have m := mul_le_mul_of_nonneg_right prior (abs_nonneg t)
  rw [← abs_mul, sub_mul, mul_comm e] at m
  have h := abs_sub_le next (p+a) (v*t+b)
  have h' := abs_add_le (p-v*t) (a-b)
  rw [show p-v*t+(a-b) = p+a-(v*t+b) by ring] at h'
  have h'' := abs_sub_le p (s*t) (v*t)
  unfold Rounded at prod add
  linarith

/-- The derivative update in source order rounds (d*t+value) before adding
    the current order's frequency rate. Its error includes uncertainty in
    the old value as well as that in the old derivative. -/
theorem derivative_step {d D v V s S t p h out ed ev es : ℝ}
    (slope : |d-D| ≤ ed) (value : |v-V| ≤ ev) (order : |s-S| ≤ es)
    (product : Rounded (d*t) p) (first : Rounded (p+v) h)
    (last : Rounded (h+s) out) :
    |out-(D*t+V+S)| ≤ |t| * ed + ev + ((u:ℝ)*|d*t|+tiny) +
      ((u:ℝ)*|p+v|+tiny) + es + ((u:ℝ)*|h+s|+tiny) := by
  have step := horner_step slope value product first
  have combined := abs_add_le (h-(D*t+V)) (s-S)
  rw [show h-(D*t+V)+(s-S) = h+s-(D*t+V+S) by ring] at combined
  unfold Rounded at last
  linarith [abs_sub_le out (h+s) (D*t+V+S)]

theorem scaled {s v e d out : ℝ} (prior : |s-v| ≤ e) (pos : 0 < d)
    (rounding : Rounded (s/d) out) :
    |out-v/d| ≤ e/d + ((u:ℝ)*|s/d|+tiny) := by
  have h := abs_sub_le out (s/d) (v/d)
  rw [← sub_div,abs_div,abs_of_pos pos] at h
  unfold Rounded at rounding
  linarith [div_le_div_of_nonneg_right prior pos.le]

/-- Difference of two sampled angles over a nonzero step; applies after
    both samples have been expressed on the same unwrapped branch. -/
theorem centered_speed {a b x y ea eb dt : ℝ} (pos : 0 < dt)
    (first : |a-x| ≤ ea) (last : |b-y| ≤ eb) :
    |(b-a)/dt-(y-x)/dt| ≤ (ea+eb)/dt := by
  rw [← sub_div, abs_div, abs_of_pos pos]
  apply div_le_div_of_nonneg_right _ pos.le
  rw [show b-a-(y-x) = (b-y)-(a-x) by ring]
  exact (abs_sub ..).trans (by linarith)

noncomputable def amplitudeBound (terms : List Term) : ℝ :=
  (terms.map (fun h => |h.amplitude|)).sum

noncomputable def frequencyBound (terms : List Term) : ℝ :=
  (terms.map (fun h => |h.amplitude*h.frequency|)).sum

theorem order_bounds (terms : List Term) (t : ℝ) :
    |coefficient terms t| ≤ amplitudeBound terms ∧
    |frequencyRate terms t| ≤ frequencyBound terms := by
  induction terms with
  | nil => simp [coefficient, frequencyRate, amplitudeBound, frequencyBound]
  | cons h tail ih =>
    simp only [coefficient, frequencyRate, amplitudeBound, frequencyBound,
      List.map_cons,List.sum_cons]
    constructor
    · apply (abs_add_le ..).trans (add_le_add _ ih.1)
      rw [abs_mul]
      simpa using mul_le_mul_of_nonneg_left (Real.abs_cos_le_one _) (abs_nonneg h.amplitude)
    · apply (abs_add_le ..).trans (add_le_add _ ih.2)
      rw [abs_mul,neg_mul,abs_neg]
      simpa using mul_le_mul_of_nonneg_left (Real.abs_sin_le_one _)
        (abs_nonneg (h.amplitude*h.frequency))

/-- The selected rate keeps the mean and a prefix of order zero. The
    remaining error has three independent sources: omitted frequencies,
    the higher-order value minus the mean, and the higher-order rate. -/
theorem selected_rate (kept rest : List Term) (higher : List (List Term)) (mean t : ℝ) :
    |seriesRate ((kept++rest)::higher) t-(mean+frequencyRate kept t)| ≤
      |seriesRate higher t| * |t| + |seriesValue higher t-mean| + frequencyBound rest := by
  have join : frequencyRate (kept++rest) t = frequencyRate kept t+frequencyRate rest t := by
    induction kept with
    | nil => simp [frequencyRate]
    | cons h tail ih => simp [frequencyRate,ih,add_assoc]
  simp only [seriesRate,join]
  rw [show seriesRate higher t*t+seriesValue higher t+(frequencyRate kept t+frequencyRate rest t)-
    (mean+frequencyRate kept t) = seriesRate higher t*t+(seriesValue higher t-mean)+frequencyRate rest t by ring]
  apply (abs_add_le ..).trans (add_le_add _ (order_bounds rest t).2)
  simpa [abs_mul] using abs_add_le (seriesRate higher t*t) (seriesValue higher t-mean)

end Celestine.HarmonicSeries
