import Celestine.HarmonicReduction

namespace Celestine.PhaseGrid
open HarmonicReduction

/-- Beyond the native int conversion limit every finite input step is a
    whole number of 1024-step turns. This includes negative inputs. -/
theorem whole_turn (x : ℝ) (w : Word x) (large : 2^62 ≤ |x|) :
    ∃ k : ℤ, x = 1024*k := by
  obtain ⟨m,e,hm,_,_,rfl⟩ := w
  have enough : 10 ≤ e := by
    by_contra! h
    have mag : |(m:ℝ)| < 2^53 := by exact_mod_cast hm
    have exp : (2:ℝ)^e ≤ (2:ℝ)^(9:ℤ) := zpow_le_zpow_right₀ (by norm_num) (by omega)
    rw [abs_mul,abs_of_pos (by positivity : 0 < (2:ℝ)^e)] at large
    have le := mul_le_mul_of_nonneg_left exp (abs_nonneg (m:ℝ))
    norm_num at le large mag; linarith
  let k := (e-10).toNat
  have eq : e = (10:ℤ)+k := by dsimp [k]; omega
  refine ⟨m*2^k,?_⟩
  rw [eq,zpow_add₀ (by norm_num)]
  push_cast; norm_num; ring

/-- A 10-bit index may be reduced before converting to radians. -/
theorem phase_period (i : ℤ) :
    (i:ℝ)*(Real.pi/512) =
      (i%1024:ℤ)*(Real.pi/512) + (i/1024:ℤ)*(2*Real.pi) := by
  have h := Int.emod_add_mul_ediv i 1024
  have hc : ((i%1024:ℤ):ℝ)+1024*((i/1024:ℤ):ℝ) = i := by exact_mod_cast h
  linear_combination (Real.pi/512)*(-hc)

/-- The rotate primitive is angle addition in a shared orthogonal basis.
    Quarter-turn indexing supplies cosine from the same sine table. -/
theorem rotate (angle residual : ℝ) :
    Real.sin (angle+Real.pi/2) = Real.cos angle ∧
    Real.sin angle*Real.cos residual+Real.cos angle*Real.sin residual =
      Real.sin (angle+residual) ∧
    Real.cos angle*Real.cos residual-Real.sin angle*Real.sin residual =
      Real.cos (angle+residual) := by
  simp [Real.sin_add,Real.cos_add]

end Celestine.PhaseGrid
