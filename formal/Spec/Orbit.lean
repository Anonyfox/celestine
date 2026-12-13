import Mathlib

/-!
# Two-body orbits in equinoctial elements (module 5)

Elements: a, h = e sin ϖ, k = e cos ϖ, p = tan(i/2) sin Ω, q = tan(i/2) cos Ω, λ (mean longitude).
The eccentric longitude F solves Kepler's equation in the form

  `clock F = F + h cos F − k sin F = λ`.

Its derivative `1 − h sin F − k cos F` is at least `1 − e > 0` (`lower`), so the solution is unique
(`exists_unique`), and any approximation F has the a-posteriori certificate
`|F − F*| ≤ |clock F − λ|/(1 − e)` (`residual`). The runtime (`Celestine_core.Orbit`) starts from
F₀ = λ + k sin λ − h cos λ and takes Newton steps; the tests check the certificate.
Adapted from attic/formal/Principles/Kepler.lean (tag rewrite-snapshot-2026-12-12).
-/

namespace Spec.Orbit

open Real Set

structure Ecc where
  h : ℝ
  k : ℝ
  e : ℝ
  nonneg : 0 ≤ e
  bound : e < 1
  norm : h ^ 2 + k ^ 2 = e ^ 2

namespace Ecc

variable (o : Ecc)

noncomputable def clock (f : ℝ) : ℝ := f + o.h * cos f - o.k * sin f
noncomputable def radius (f : ℝ) : ℝ := 1 - o.h * sin f - o.k * cos f

theorem clock_rate (f : ℝ) : HasDerivAt o.clock (o.radius f) f := by
  have d := hasDerivAt_id' f
  unfold clock radius
  convert (d.add (d.cos.const_mul o.h)).sub (d.sin.const_mul o.k) using 1
  ring

theorem swing (f : ℝ) : |o.h * sin f + o.k * cos f| ≤ o.e := by
  have hsq : (o.h * sin f + o.k * cos f) ^ 2 ≤ o.e ^ 2 := by
    rw [← o.norm]
    nlinarith [sin_sq_add_cos_sq f, sq_nonneg (o.h * cos f - o.k * sin f)]
  exact abs_le_of_sq_le_sq' hsq o.nonneg |>.elim (fun a b => abs_le.mpr ⟨a, b⟩) |> fun x => x

theorem lower (f : ℝ) : 1 - o.e ≤ o.radius f := by
  have := (abs_le.mp (o.swing f)).2
  unfold radius
  linarith

theorem positive (f : ℝ) : 0 < o.radius f := lt_of_lt_of_le (sub_pos.mpr o.bound) (o.lower f)

theorem monotone : StrictMono o.clock := strictMono_of_deriv_pos fun f => by
  rw [(o.clock_rate f).deriv]
  exact o.positive _

theorem tilt (f : ℝ) : |o.h * cos f - o.k * sin f| ≤ o.e := by
  have hsq : (o.h * cos f - o.k * sin f) ^ 2 ≤ o.e ^ 2 := by
    rw [← o.norm]
    nlinarith [sin_sq_add_cos_sq f, sq_nonneg (o.h * sin f + o.k * cos f)]
  exact abs_le.mpr (abs_le_of_sq_le_sq' hsq o.nonneg)

theorem exists_unique (l : ℝ) : ∃! f, o.clock f = l := by
  have ha : o.clock (l - o.e) ≤ l := by
    have := (abs_le.mp (o.tilt (l - o.e))).2
    unfold clock; linarith
  have hb : l ≤ o.clock (l + o.e) := by
    have := (abs_le.mp (o.tilt (l + o.e))).1
    unfold clock; linarith
  have hc : Continuous o.clock := continuous_iff_continuousAt.mpr fun x => (o.clock_rate x).continuousAt
  obtain ⟨x, _, hx⟩ := intermediate_value_Icc (show l - o.e ≤ l + o.e by linarith [o.nonneg])
    hc.continuousOn ⟨ha, hb⟩
  exact ⟨x, hx, fun _ k => o.monotone.injective (k.trans hx.symm)⟩

noncomputable def anomaly (l : ℝ) : ℝ := (o.exists_unique l).choose

theorem solution (l : ℝ) : o.clock (o.anomaly l) = l := (o.exists_unique l).choose_spec.1

/-- A-posteriori certificate for any solver or starter. -/
theorem residual (f l : ℝ) : |f - o.anomaly l| ≤ |o.clock f - l| / (1 - o.e) := by
  have slope (a b : ℝ) (ab : a ≤ b) : (1 - o.e) * (b - a) ≤ o.clock b - o.clock a :=
    (convex_Icc a b).mul_sub_le_image_sub_of_le_deriv
      (fun x _ => (o.clock_rate x).continuousAt.continuousWithinAt)
      (fun x _ => (o.clock_rate x).differentiableAt.differentiableWithinAt)
      (fun x _ => by rw [(o.clock_rate x).deriv]; exact o.lower x)
      a (left_mem_Icc.mpr ab) b (right_mem_Icc.mpr ab) ab
  rw [le_div_iff₀ (sub_pos.mpr o.bound)]
  rcases le_total f (o.anomaly l) with h | h
  · rw [abs_of_nonpos (sub_nonpos.mpr h)]
    linarith [slope _ _ h, o.solution l, neg_le_abs (o.clock f - l)]
  · rw [abs_of_nonneg (sub_nonneg.mpr h)]
    linarith [slope _ _ h, o.solution l, le_abs_self (o.clock f - l)]

end Ecc

end Spec.Orbit
