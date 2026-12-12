import Celestine.Selectors
import Celestine.AuditCases
import Celestine.OverlapRate
import Celestine.Limits
import Celestine.SpeedBounds
import Celestine.Certificate
import Celestine.GridError
import Celestine.OrbitKernel
import Celestine.PhaseGrid
import Celestine.EphemerisFrames
import Celestine.HarmonicPhase
import Celestine.TimeDiagnostics
import Celestine.Zoneinfo
import Celestine.TimeEncoding
import Celestine.TimeArithmetic
import Celestine.AngleConstant
import Celestine.DeltaTInverse
import Celestine.DeltaT
import Celestine.Calendar
import Mathlib.Analysis.Calculus.Deriv.Pow
import Mathlib.Analysis.Convex.Deriv
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Basic
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Ring

namespace Celestine

/-- A nonzero projected vector lies on the positive target ray precisely at
    a whole turn of longitude difference. An antipodal vector fails the dot test. -/
theorem longitude_ray (r θ α : ℝ) (hr : 0 < r) :
    (r * Real.sin θ * Real.cos α - r * Real.cos θ * Real.sin α = 0 ∧
     0 < r * Real.cos θ * Real.cos α + r * Real.sin θ * Real.sin α) ↔
      ∃ k : ℤ, (k : ℝ) * (2 * Real.pi) = θ - α := by
  rw [← Real.cos_eq_one_iff]
  have hc : r * Real.cos θ * Real.cos α + r * Real.sin θ * Real.sin α =
      r * Real.cos (θ - α) := by rw [Real.cos_sub]; ring
  have hs : r * Real.sin θ * Real.cos α - r * Real.cos θ * Real.sin α =
      r * Real.sin (θ - α) := by rw [Real.sin_sub]; ring
  rw [hs, hc, mul_eq_zero, or_iff_right hr.ne', mul_pos_iff_of_pos_left hr]
  constructor
  · rintro ⟨hz, hp⟩
    rcases Real.sin_eq_zero_iff_cos_eq.mp hz with h | h
    · exact h
    · linarith
  · intro h
    exact ⟨Real.sin_eq_zero_iff_cos_eq.mpr (.inl h), by rw [h]; norm_num⟩

/-- If f'' ≤ M then f stays above its endpoint chord minus the curvature
    allowance. Here u and v are the barycentric weights of the query time. -/
theorem chord_lower (f d dd : ℝ → ℝ) (a b M u v : ℝ)
    (hab : a ≤ b) (hu : 0 ≤ u) (hv : 0 ≤ v) (hs : u + v = 1) (hM : 0 ≤ M)
    (hd : ∀ x ∈ Set.Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Set.Icc a b, HasDerivAt d (dd x) x)
    (hbound : ∀ x ∈ Set.Icc a b, dd x ≤ M) :
    u * f a + v * f b - M * (b-a)^2 / 8 ≤ f (u*a+v*b) := by
  let g := fun x => f x - M * x^2 / 2
  let dg := fun x => d x - M * x
  have hg (x) (hx : x ∈ Set.Icc a b) : HasDerivAt g (dg x) x := by
    dsimp [g, dg]
    convert (hd x hx).sub ((((hasDerivAt_id x).pow 2).const_mul M).div_const 2) using 1
    simp
    ring
  have hdg (x) (hx : x ∈ Set.Icc a b) : HasDerivAt dg (dd x - M) x := by
    dsimp [dg]
    simpa using (hdd x hx).sub ((hasDerivAt_id x).const_mul M)
  have hc : ConcaveOn ℝ (Set.Icc a b) g :=
    concaveOn_of_hasDerivWithinAt2_nonpos (convex_Icc a b)
      (fun x hx => (hg x hx).continuousAt.continuousWithinAt)
      (fun x hx => (hg x (interior_subset hx)).hasDerivWithinAt)
      (fun x hx => (hdg x (interior_subset hx)).hasDerivWithinAt)
      (fun x hx => sub_nonpos.mpr (hbound x (interior_subset hx)))
  have hc' := hc.2 (Set.left_mem_Icc.mpr hab) (Set.right_mem_Icc.mpr hab) hu hv hs
  simp only [smul_eq_mul, g] at hc'
  have he : u*a^2 + v*b^2 - (u*a+v*b)^2 = u*v*(b-a)^2 := by
    rw [show u = 1-v by linarith]; ring
  have hp : u*v ≤ 1/4 := by nlinarith [sq_nonneg (u-v), congrArg (fun x : ℝ => x^2) hs]
  have hh := mul_le_mul_of_nonneg_right hp (mul_nonneg hM (sq_nonneg (b-a)))
  nlinarith [congrArg (fun x : ℝ => M*x) he]

/-- The production screen uses a surrogate with bounded curvature and a
    uniform longitude error. Every lifted hit (including a tangency) lies
    in the closed interval. Only its strict complement can be discarded. -/
theorem crossing_enclosure (f d dd : ℝ → ℝ) (a b M E u v target : ℝ)
    (hab : a ≤ b) (hu : 0 ≤ u) (hv : 0 ≤ v) (hs : u + v = 1) (hM : 0 ≤ M)
    (hd : ∀ x ∈ Set.Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Set.Icc a b, HasDerivAt d (dd x) x)
    (hb : ∀ x ∈ Set.Icc a b, |dd x| ≤ M)
    (hit : |target - f (u*a+v*b)| ≤ E) :
    min (f a) (f b) - (E + M*(b-a)^2/8) ≤ target ∧
    target ≤ max (f a) (f b) + (E + M*(b-a)^2/8) := by
  have lower := chord_lower f d dd a b M u v hab hu hv hs hM hd hdd
    (fun x hx => (abs_le.mp (hb x hx)).2)
  have upper := chord_lower (fun x => -f x) (fun x => -d x) (fun x => -dd x)
    a b M u v hab hu hv hs hM (fun x hx => (hd x hx).neg) (fun x hx => (hdd x hx).neg)
    (fun x hx => by have h := (abs_le.mp (hb x hx)).1; linarith)
  have hh := abs_le.mp hit
  constructor
  · have h₁ := mul_le_mul_of_nonneg_left (min_le_left (f a) (f b)) hu
    have h₂ := mul_le_mul_of_nonneg_left (min_le_right (f a) (f b)) hv
    nlinarith [show (u+v)*min (f a) (f b) = min (f a) (f b) by rw [hs, one_mul]]
  · have h₁ := mul_le_mul_of_nonneg_left (le_max_left (f a) (f b)) hu
    have h₂ := mul_le_mul_of_nonneg_left (le_max_right (f a) (f b)) hv
    nlinarith [show (u+v)*max (f a) (f b) = max (f a) (f b) by rw [hs, one_mul]]

/-- Whole-interval version, including a zero-length query. -/
theorem crossing_at (f d dd : ℝ → ℝ) (a b t M E target : ℝ)
    (ht : t ∈ Set.Icc a b) (hM : 0 ≤ M)
    (hd : ∀ x ∈ Set.Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Set.Icc a b, HasDerivAt d (dd x) x)
    (hb : ∀ x ∈ Set.Icc a b, |dd x| ≤ M) (hit : |target - f t| ≤ E) :
    min (f a) (f b) - (E + M*(b-a)^2/8) ≤ target ∧
    target ≤ max (f a) (f b) + (E + M*(b-a)^2/8) := by
  have hab := ht.1.trans ht.2
  obtain ⟨u, v, hu, hv, hs, h⟩ : t ∈ segment ℝ a b := by
    rwa [segment_eq_Icc hab]
  simp only [smul_eq_mul] at h
  exact crossing_enclosure f d dd a b M E u v target hab hu hv hs hM hd hdd hb (h ▸ hit)

/-- It suffices to test the first lift of each target in or above the
    enclosure. The implementation finds the nearest of these in sorted
    angular order from the lower endpoint. Equality at either end survives. -/
theorem first_lift (lo hi α : ℝ) :
    (∃ k : ℤ, lo ≤ α + 360*k ∧ α + 360*k ≤ hi) ↔
      α + 360*(⌈(lo-α)/360⌉ : ℤ) ≤ hi := by
  constructor
  · rintro ⟨k, hl, hr⟩
    have hc : ⌈(lo-α)/360⌉ ≤ k := Int.ceil_le.mpr (by linarith)
    have h : (⌈(lo-α)/360⌉ : ℝ) ≤ k := by exact_mod_cast hc
    linarith
  · intro h
    refine ⟨_, ?_, h⟩
    have hl := Int.le_ceil ((lo-α)/360)
    linarith

/-- The actual skip decision for one target in degrees. The same test for
    every target excludes the entire block. L is the lifted model longitude,
    f is the cheap surrogate. L need not be monotone or differentiable. -/
theorem skip_interval (L f d dd : ℝ → ℝ) (a b M E α : ℝ)
    (hM : 0 ≤ M) (hd : ∀ x ∈ Set.Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Set.Icc a b, HasDerivAt d (dd x) x)
    (hb : ∀ x ∈ Set.Icc a b, |dd x| ≤ M)
    (error : ∀ x ∈ Set.Icc a b, |L x - f x| ≤ E)
    (lo hi : ℝ) (hl : lo = min (f a) (f b) - (E + M*(b-a)^2/8))
    (hr : hi = max (f a) (f b) + (E + M*(b-a)^2/8))
    (skip : hi < α + 360*(⌈(lo-α)/360⌉ : ℤ)) :
    ∀ t ∈ Set.Icc a b, ∀ k : ℤ, L t ≠ α + 360*k := by
  intro t ht k hit
  have bounds := crossing_at f d dd a b t M E (L t) ht hM hd hdd hb (error t ht)
  rw [← hl, ← hr, hit] at bounds
  exact skip.not_ge ((first_lift lo hi α).mp ⟨k, bounds⟩)

/-- For an increasing crossing with lower speed m, a residual difference
    across the computed and exact times bounds their time separation.
    Reverse the sign of f for a decreasing crossing. -/
theorem timing_error (f : ℝ → ℝ) {a b m ε : ℝ} (hab : a ≤ b) (hm : 0 < m)
    (hc : ContinuousOn f (Set.Icc a b))
    (hd : DifferentiableOn ℝ f (interior (Set.Icc a b)))
    (hs : ∀ x ∈ interior (Set.Icc a b), m ≤ deriv f x)
    (residual : f b - f a ≤ ε) : b-a ≤ ε/m := by
  have h := (convex_Icc a b).mul_sub_le_image_sub_of_le_deriv hc hd hs
    a (Set.left_mem_Icc.mpr hab) b (Set.right_mem_Icc.mpr hab) hab
  exact (le_div_iff₀ hm).mpr (by linarith)

end Celestine
