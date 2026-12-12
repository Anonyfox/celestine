import Celestine.Machine

/-! Concrete witnesses against totality and differentiability of the
    *deployed* formulas. Neither counterexample uses an astronomical oracle. -/
namespace Celestine.Limits
open Machine Binary64 HarmonicReduction Analytic Packed

theorem finite_max {x : ℝ} (h : Word x) : |x| ≤ last := by
  obtain ⟨m,e,hm,_,he,rfl⟩ := h
  rw [abs_mul,abs_of_pos (by positivity : 0 < (2:ℝ)^e)]
  have ma : |(m:ℝ)| ≤ 2^53-1 := by exact_mod_cast (show |m| ≤ (2:ℤ)^53-1 by omega)
  have ex : (2:ℝ)^e ≤ 2^(971:ℤ) := zpow_le_zpow_right₀ (by norm_num) he
  norm_num only [zpow_ofNat] at ex
  exact mul_le_mul ma ex (by positivity) (by norm_num)

/-- A finite TT Julian day, rounded centuries since J2000, and the
    quadratic eccentricity term of Moon_model.evaluate, in source order. -/
def overflow (jd : ℚ) : Option Bool := do
  let input ← round64 jd
  let t ← execute .div (← execute .sub input 2451545) 36525
  let k ← round64 (74/10000000)
  let u ← execute .mul k t
  return decide (jd = input ∧ 2^1024 < u*t ∧ execute .mul u t = none)

theorem large_day : overflow (2^600) = some true := by decide +kernel

theorem no_finite_product {jd : ℚ} (h : overflow jd = some true) :
    Word (jd:ℝ) ∧ ∃ a t k u : ℚ,
      execute .sub jd 2451545 = some a ∧ execute .div a 36525 = some t ∧ round64 (74/10000000) = some k ∧
      execute .mul k t = some u ∧ ¬ Word ((u:ℝ)*t) ∧ execute .mul u t = none := by
  simp only [overflow,Option.bind_eq_bind,Option.pure_def,Option.bind_eq_some_iff,
    Option.some.injEq,decide_eq_true_eq] at h
  obtain ⟨input,hinput,a,ha,t,ht,k,hk,u,hu,rfl,hl,hr⟩ := h
  have huge : (2:ℝ)^1024 < (u:ℝ)*t := by exact_mod_cast hl
  refine ⟨(sound hinput).1,a,t,k,u,ha,ht,hk,hu,?_,hr⟩
  intro hw
  have bound := (le_abs_self _).trans (finite_max hw)
  have maxLt : last < (2:ℝ)^1024 := by
    rw [show 1024 = 53+971 by decide, pow_add]
    exact mul_lt_mul_of_pos_right (sub_lt_self _ (by norm_num)) (by positivity)
  exact huge.not_ge (bound.trans maxLt.le)

/-- Day offset from the directory epoch, neighboring widths in grains
    and both radial rows of the first Chiron directory block. -/
def boundary (m : Model) : Option (Nat × Nat × Nat × List Int × List Int) := do
  let rows ← decode m
  let p ← rows[6]?
  let q ← rows[7]?
  let offset := ((rows.extract 0 7).map Patch.width).sum
  return (offset,p.width,q.width,← p.axes[2]?,← q.axes[2]?)

open Law in
theorem decoded_jump (m : Model)
    (bytes : boundary m = some (731,97,135,16303::before,30870::after))
    (base : ℝ → ℝ) (hc : ContinuousAt base 2451596.5) :
    ∃ (d w z : ℕ) (u v : List ℤ), boundary m = some (d,w,z,u,v) ∧
    let a : ℝ := 2378496.5+100*d
    let p := cheb (k 1 + k (2/(100*w))*(day-k a)) (u.map Int.cast)
    let q := cheb (k (-1) + k (2/(100*z))*(day-k a)) (v.map Int.cast)
    p.eval a - q.eval a = 30 ∧
    ¬ DifferentiableAt ℝ (stitch a (fun s => base s+8e-6*p.eval s)
      (fun s => base s+8e-6*q.eval s)) a := by
  refine ⟨731,97,135,_,_,bytes,?_⟩
  have h := chiron_jump base hc
  dsimp only
  norm_num at h ⊢
  exact ⟨by linarith [h.1,h.2.1],h.2.2⟩

end Celestine.Limits
