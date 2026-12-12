import Celestine.Projection

/-! Integer constraints on fitted patches. Keep all high modes fixed after
    rounding. Solve the four independent endpoint equations in modes 0..3. -/
namespace Celestine.Analytic

/-- Normalized value at ±1 and slope at ±1, after subtracting higher modes.
    Exact divisibility is also necessary. -/
theorem low_modes (l r u v a b c d : ℤ) :
    (a-b+c-d = l ∧ a+b+c+d = r ∧ b-4*c+9*d = u ∧ b+4*c+9*d = v) ↔
    (2*(a+c) = l+r ∧ 2*(b+d) = r-l ∧ 8*c = v-u ∧ 16*d = u+v-r+l) := by
  omega

/-- Subtracting any integer Chebyshev mode from residual targets
    preserves the two nontrivial divisibility constraints. -/
theorem mode_divisibility (n : ℤ) :
    (∃ i : ℤ, 2*(2*n)^2 = 8*i) ∧ (∃ i : ℤ, 2*(2*n+1)^2-2 = 16*i) := by
  constructor
  · exact ⟨n^2,by ring⟩
  · have h : ∃ k : ℤ, n = 2*k ∨ n = 2*k+1 := by exact ⟨n/2, by omega⟩
    obtain ⟨k,hk|hk⟩ := h
    · exact ⟨k*(2*k+1),by rw [hk]; ring⟩
    · exact ⟨(2*k+1)*(k+1),by rw [hk]; ring⟩

theorem solve_modes (l r u v : ℤ) (even : 2 ∣ r-l)
    (square : 8 ∣ v-u) (odd : 16 ∣ u+v-r+l) :
    let c := (v-u)/8
    let d := (u+v-r+l)/16
    let a := (l+r)/2-c
    let b := (r-l)/2-d
    a-b+c-d = l ∧ a+b+c+d = r ∧ b-4*c+9*d = u ∧ b+4*c+9*d = v := by
  dsimp
  rw [low_modes]
  omega

/-- Adjacent dyadic segments share a physical derivative even if their
    normalized slopes differ. The quantum q may differ by axis. -/
theorem scaled_slope (q s w a b : ℝ) (hw : 0 < w) (ha : 0 < a) (hb : 0 < b) :
    2*q*(a*s)/(a*w) = 2*q*(b*s)/(b*w) := by
  field_simp

/-- A cubic interpolant on a time interval of width w carries the endpoint
    derivatives in days. This also supplies the reference interpolation. -/
noncomputable def interpolateState (a w p u r v x : ℝ) :=
  hermite p (w*u) r (w*v) ((x-a)/w)

theorem state_endpoints (a w p u r v : ℝ) (hw : 0 < w) :
    let f := interpolateState a w p u r v
    f a = p ∧ f (a+w) = r ∧ HasDerivAt f u a ∧ HasDerivAt f v (a+w) := by
  obtain ⟨l,h,du,dv⟩ := hermite_endpoints p (w*u) r (w*v)
  have ht (x : ℝ) := ((hasDerivAt_id' x).sub_const a).div_const w
  have hr : (a+w-a)/w = 1 := by rw [add_sub_cancel_left,div_self hw.ne']
  refine ⟨by simpa [interpolateState] using l,by simpa [interpolateState,div_self hw.ne'] using h,?_,?_⟩
  · rw [show (0:ℝ) = (a-a)/w by simp] at du
    convert du.comp a (ht a) using 1
    field_simp
  · rw [← hr] at dv
    convert dv.comp (a+w) (ht (a+w)) using 1
    field_simp

end Celestine.Analytic
