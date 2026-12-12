import Celestine.OrbitKernel

namespace Celestine.GridError
open DeltaT.FloatAudit

/-- Both grid paths reduce to at most one cell (2π/1024 radians).
    A degree-five expansion of exp(ir) bounds both residual polynomials. -/
theorem residual (r : ℝ) (hr : |r| ≤ 0.00614) :
    |Real.cos r-(1+r*r*(-1/2+r*r*(1/24)))| ≤ 16/10^17 ∧
    |Real.sin r-r*(1+r*r*(-1/6+r*r*(1/120)))| ≤ 16/10^17 := by
  let z : ℂ := r * Complex.I
  have hz : ‖z‖ = |r| := by simp [z]
  have h := Complex.exp_bound' (x := z) (n := 6) (by rw [hz]; norm_num; linarith)
  have size : ‖z‖^6 / (Nat.factorial 6 : ℝ) * 2 ≤ 16/10^17 := by
    rw [hz]
    have := pow_le_pow_left₀ (abs_nonneg r) hr 6
    norm_num [Nat.factorial] at *; linarith
  have poly : ∑ m ∈ Finset.range 6, z^m/m.factorial =
      ((1+r*r*(-1/2+r*r*(1/24)) : ℝ) : ℂ) +
      (r*(1+r*r*(-1/6+r*r*(1/120))) : ℝ)*Complex.I := by
    norm_num [z, mul_pow, Finset.sum_range_succ, Nat.factorial,Complex.I_sq,
      Complex.I_pow_three,Complex.I_pow_four, show Complex.I^5 = Complex.I by
        rw [show 5=4+1 by rfl,pow_succ,Complex.I_pow_four,one_mul]]
    ring
  rw [poly, show Complex.exp z = (Real.cos r : ℂ)+(Real.sin r : ℂ)*Complex.I by
    simp [z,Complex.exp_mul_I]] at h
  have b := h.trans size
  exact ⟨by simpa using (Complex.abs_re_le_norm _).trans b,
    by simpa using (Complex.abs_im_le_norm _).trans b⟩

def graph (odd : Bool) : E :=
  let r := E.diff 0
  let z := E.times r r
  let a := E.lit (if odd then -1/6 else -1/2)
  let b := E.lit (if odd then 1/120 else 1/24)
  let v := E.plus (.lit 1) (.times z (.plus a (.times z b)))
  if odd then .times r v else v

theorem evaluated (r s c : ℝ) (hr : |r| ≤ 0.00614)
    (hs : Runs r (graph true) s) (hc : Runs r (graph false) c) :
    |s-Real.sin r| ≤ 2/10^16 ∧ |c-Real.cos r| ≤ 4/10^16 := by
  have a : (box (-0.00614) 0.00614 (graph true)).err ≤ 1/10^17 := by decide +kernel
  have b : (box (-0.00614) 0.00614 (graph false)).err ≤ 23/10^17 := by decide +kernel
  obtain ⟨l,h⟩ := abs_le.mp hr
  have e := (graph_error (-0.00614) 0.00614 r (by norm_num; linarith) (by norm_num; linarith) hs).2.trans
    ((Rat.cast_le (K := ℝ)).mpr a)
  have f := (graph_error (-0.00614) 0.00614 r (by norm_num; linarith) (by norm_num; linarith) hc).2.trans
    ((Rat.cast_le (K := ℝ)).mpr b)
  obtain ⟨u,v⟩ := residual r hr
  norm_num [ideal,graph,abs_le] at e f u v ⊢
  constructor <;> constructor <;> linarith

/-- One component of the rotation. Inputs from the first quadrant table
    must satisfy the specified absolute accuracy, verified exhaustively
    on each backend. Signed terms cover the cosine subtraction. -/
theorem combine (s c a b S C A B x y out : ℝ)
    (hs : |s-S| ≤ 4/10^16) (hc : |c-C| ≤ 4/10^16)
    (ha : |a-A| ≤ 4/10^16) (hb : |b-B| ≤ 2/10^16)
    (m : |S| ≤ 1) (n : |C| ≤ 1) (p : |A| ≤ 1) (q : |B| ≤ 0.00614)
    (mx : Rounded (s*a) x) (my : Rounded (c*b) y) (sum : Rounded (x+y) out) :
    |out-(S*A+C*B)| ≤ 13/10^16 := by
  let large : Box := ⟨1,4/10^16⟩
  let small : Box := ⟨0.00614,2/10^16⟩
  have fit (u v : ℝ) (h : |u-v| ≤ 4/10^16) (k : |v| ≤ 1) : Fits large v u :=
    ⟨by simpa [large] using k,by simpa [large] using h⟩
  have fb : Fits small B b := ⟨by norm_num [small]; linarith, by simpa [small] using hb⟩
  have bound := (fits_add (fits_mul (fit _ _ hs m) (fit _ _ ha p) mx)
    (fits_mul (fit _ _ hc n) fb my) sum).2
  norm_num [large,small,add,mul,noise,extent,u,tiny] at bound ⊢
  linarith

open HarmonicReduction
noncomputable def step : ℝ := Real.pi/512
noncomputable def reciprocal : ℝ := 512*invPi
noncomputable def headWord : ℝ := 1647099/268435456
noncomputable def tailWord : ℝ := 2964857314398995/2417851639229258349412352

private theorem split_step : |step-(headWord+tailWord)| ≤ 1/10^25 := by
  have b := HarmonicPhase.split_pi_precise
  unfold HarmonicPhase.high HarmonicPhase.low at b
  unfold step headWord tailWord
  rw [abs_lt] at b
  rw [abs_le]; constructor <;> linarith

private theorem step_pos : 0 < step := by unfold step; positivity
private theorem step_max : step ≤ 0.006136 := by unfold step; linarith [Real.pi_lt_d6]

/-- Radian path. Multiplication by the shorter head remains exact even
    with a 28-bit grid index. The larger tail needs a separate bound. -/
theorem reduction {rnd} (f : Nearest rnd) (quotientFused tailFused : Bool) (x : ℝ) (hx : |x| ≤ 1048576) :
    let q := intermediate rnd quotientFused (x*reciprocal)
    let n := rnd (rnd (q+magic)-magic)
    let r := rnd (rnd (x-rnd (n*headWord))-intermediate rnd tailFused (n*tailWord))
    ∃ i : ℤ, n = i ∧ |i| < 171000000 ∧ |r| ≤ 0.00307 ∧ |r-(x-i*step)| ≤ 1/10^16 := by
  dsimp only
  let q := intermediate rnd quotientFused (x*reciprocal)
  have ip : 0 ≤ reciprocal := by norm_num [reciprocal,HarmonicReduction.invPi]
  have qi : |x*reciprocal| ≤ 170900000 := by
    rw [abs_mul,abs_of_nonneg ip]; unfold reciprocal HarmonicReduction.invPi
    linarith
  have qe := product_budget f quotientFused qi (by norm_num)
  change |q-x*reciprocal| ≤ _ at qe
  obtain ⟨a,b⟩ := abs_le.mp qe
  obtain ⟨c,d⟩ := abs_le.mp qi
  have qsize : |q| ≤ 171000000 := by rw [abs_le]; constructor <;> linarith
  obtain ⟨i,ind,near⟩ := index f q (qsize.trans (by norm_num))
  change rnd (rnd (q+magic)-magic) = _ at ind
  change ∃ i : ℤ, rnd (rnd (q+magic)-magic) = i ∧ _
  refine ⟨i,ind,?_⟩
  rw [ind]
  obtain ⟨j,k⟩ := abs_le.mp near
  have im : |(i:ℝ)| < 171000000 := by rw [abs_lt]; constructor <;> linarith
  have ii : |i| < 171000000 := by exact_mod_cast im
  refine ⟨ii,?_⟩
  have hd : Word ((i:ℝ)*headWord) := by
    refine ⟨i*1647099,-28,?_,by decide,by decide,?_⟩
    · rw [abs_mul]; norm_num; omega
    · norm_num [headWord]; ring
  have exactHead := fixed f (x := (i:ℝ)*headWord) (by
    rw [abs_mul, abs_of_nonneg (by norm_num [headWord] : 0 ≤ headWord)]; unfold headWord; linarith) hd
  rw [exactHead]
  have mismatch : |1-reciprocal*step| ≤ 1/10^16 := by
    rw [abs_le]; unfold reciprocal step HarmonicReduction.invPi
    constructor <;> linarith [Real.pi_gt_d20,Real.pi_lt_d20]
  have e₁ := mul_le_mul hx mismatch (abs_nonneg _) (by norm_num : (0:ℝ) ≤ 1048576)
  rw [← abs_mul] at e₁
  have e₂ : |x*reciprocal-i| ≤ 0.5000001 := by rw [abs_le]; constructor <;> linarith
  have e₃ := mul_le_mul e₂ step_max step_pos.le (by norm_num)
  have epi : |x-(i:ℝ)*step| ≤ 0.003069 := by
    rw [show x-(i:ℝ)*step = x*(1-reciprocal*step)+(x*reciprocal-i)*step by ring]
    apply (abs_add_le ..).trans
    rw [abs_mul (x*reciprocal-i),abs_of_pos step_pos]
    linarith
  have tailSize : |(i:ℝ)*tailWord| ≤ 0.21 := by
    rw [abs_mul, abs_of_nonneg (by norm_num [tailWord] : 0 ≤ tailWord)]
    unfold tailWord; linarith
  have split := mul_le_mul im.le split_step (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at split
  have first : |x-(i:ℝ)*headWord| ≤ 0.214 := by
    rw [show x-(i:ℝ)*headWord = (x-i*step)+i*(step-(headWord+tailWord))+i*tailWord by ring]
    exact (abs_add_le ..).trans (by linarith [abs_add_le (x-i*step) (i*(step-(headWord+tailWord)))])
  have er₁ := round_budget f first (by norm_num)
  have er₂ := product_budget f tailFused tailSize (by norm_num)
  have rd {a b d e : ℝ} (h : |a-b| ≤ e) (h' : |b| ≤ d) : |a| ≤ e+d := by
    simpa using (abs_add_le (a-b) b).trans (add_le_add h h')
  have sub : |rnd (x-(i:ℝ)*headWord)-intermediate rnd tailFused (i*tailWord)| ≤ 0.00307 := by
    rw [abs_le] at er₁ er₂ epi split ⊢
    constructor <;> linarith
  have er₃ := round_budget f sub (by norm_num)
  have err : |rnd (rnd (x-i*headWord)-intermediate rnd tailFused (i*tailWord))-(x-i*step)| ≤ 1/10^16 := by
    rw [abs_le] at er₁ er₂ er₃ split ⊢
    constructor <;> linarith
  exact ⟨(rd err epi).trans (by norm_num),err⟩


/-- Grid-step path. The floor is representable for finite binary64
    inputs. Allow rounding on the subtraction even for tiny negatives. -/
theorem step_residual (x f r : ℝ) (hf : Rounded (x-⌊x⌋) f)
    (hr : Rounded (f*(884279719003555/144115188075855872)) r) :
    |r| ≤ 0.00614 ∧ |r-(x-⌊x⌋)*step| ≤ 3/10^18 := by
  have h := Int.floor_le x
  have g := Int.lt_floor_add_one x
  norm_num only [Rounded,u,tiny,Rat.cast_div,Rat.cast_one,Rat.cast_pow,Rat.cast_ofNat,abs_le] at hf hr
  have h₁ : |x-(⌊x⌋:ℝ)| ≤ 1 := by rw [abs_le]; constructor <;> linarith
  have h₂ : |step-884279719003555/144115188075855872| ≤ 3/10^19 := by
    unfold step; rw [abs_le]; constructor <;> linarith [Real.pi_gt_d20,Real.pi_lt_d20]
  have e := mul_le_mul h₁ h₂ (abs_nonneg _) (by norm_num)
  rw [← abs_mul,abs_le] at e
  have m : |f*(884279719003555/144115188075855872)| ≤ 0.00614 := by
    rw [abs_le]
    constructor <;> linarith
  constructor <;> rw [abs_le] <;> constructor <;> linarith

theorem total {g : ℝ → ℝ} (lip : ∀ a b, |g a-g b| ≤ |a-b|)
    (x base r result : ℝ) (red : |r-(x-base)| ≤ 1/10^16)
    (rotation : |result-g (base+r)| ≤ 13/10^16) :
    |result-g x| ≤ 14/10^16 := by
  have h := lip (base+r) x
  rw [show base+r-x = r-(x-base) by ring] at h
  exact (abs_sub_le _ (g (base+r)) _).trans (by linarith)


/-- Both output components of Phase_grid.rotate, including reduction.
    The two table premises use the exact (unreduced) cell angle. The
    quarter-turn and modular-index identities are in PhaseGrid. -/
theorem rotation (x base r s c sr cr u v y z sn cs : ℝ)
    (red : |r-(x-base)| ≤ 1/10^16) (small : |r| ≤ 0.00614)
    (hs : |s-Real.sin base| ≤ 4/10^16) (hc : |c-Real.cos base| ≤ 4/10^16)
    (rs : Runs r (graph true) sr) (rc : Runs r (graph false) cr)
    (hu : Rounded (s*cr) u) (hv : Rounded (c*sr) v) (add : Rounded (u+v) sn)
    (hy : Rounded (c*cr) y) (hz : Rounded (s*sr) z) (sub : Rounded (y-z) cs) :
    |sn-Real.sin x| ≤ 14/10^16 ∧ |cs-Real.cos x| ≤ 14/10^16 := by
  obtain ⟨es,ec⟩ := evaluated r sr cr small rs rc
  have sm : |Real.sin r| ≤ 0.00614 := by
    simpa using (HarmonicSeries.sin_shift r 0).trans (by simpa using small : |r-0| ≤ 0.00614)
  constructor
  · apply total HarmonicSeries.sin_shift x base r sn red
    rw [Real.sin_add]
    exact combine _ _ _ _ _ _ _ _ _ _ _ hs hc ec es (Real.abs_sin_le_one _)
      (Real.abs_cos_le_one _) (Real.abs_cos_le_one _) sm hu hv add
  · apply total HarmonicSeries.cos_shift x base r cs red
    have neg : |-s - -Real.sin base| ≤ 4/10^16 := by
      rw [neg_sub_neg,abs_sub_comm]; exact hs
    have prod : Rounded (-s*sr) (-z) := by
      rw [neg_mul]; unfold Rounded at hz ⊢
      rw [neg_sub_neg, abs_sub_comm, abs_neg]; exact hz
    rw [Real.cos_add,sub_eq_add_neg (Real.cos base * Real.cos r),← neg_mul]
    exact combine _ _ _ _ _ _ _ _ _ _ _ hc neg ec es (Real.abs_cos_le_one _)
      (by rw [abs_neg]; exact Real.abs_sin_le_one _) (Real.abs_cos_le_one _) sm hy prod sub

end Celestine.GridError
