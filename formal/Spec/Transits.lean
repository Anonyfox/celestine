import Mathlib

/-!
# Transits (module 12)

Engine: `ocaml/lib/transits.ml` on `Spec.Search` (crossings) and `Spec.Ephemeris`.

A transit is a moving longitude λ(t) against fixed natal longitudes Lⱼ. With d = λ − L:

* **exact hit** of aspect φ: d = φ or d = −φ (mod 360);
* **in orb**: d ∈ [φ − o, φ + o] or d ∈ [−φ − o, −φ + o] (mod 360), i.e. |fold d − φ| ≤ o;
* **house ingress**: λ crosses a cusp;
* **shadow** of a retrograde period R → D (stations at λ_R > λ_D in the lifted longitude): it
  starts at the last time before R with λ = λ_D and ends at the first time after D with λ = λ_R.
  Between them the body covers the arc [λ_D, λ_R] three times (direct, retrograde, direct).

Every one of these is a crossing of λ with a fixed level, so one crossings search over the union
of all levels finds them all (`levels_union`: a time is a crossing of the union exactly when it
is a crossing of one of the levels). Membership in an orb band only changes at crossings of its
edges: just after crossing the lower edge upward (or the upper edge downward) the value lies
strictly inside the band (`band_after_crossing_up`, `band_after_crossing_down`), and just after
the opposite crossings strictly outside, so the passes follow from the ordered event list and the
membership at the window's start, with no further evaluation.

Applying / separating is `Spec.Aspects.applying_iff` with the natal point at rest.
-/

namespace Spec.Transits

/-- A crossing of some level of a union of level sets is a crossing of one of them. -/
theorem levels_union {ι : Type*} (L : ι → Set ℝ) (f : ℝ → ℝ) (t : ℝ) :
    f t ∈ (⋃ i, L i) ↔ ∃ i, f t ∈ L i := Set.mem_iUnion

/-- Just after an upward crossing of the lower edge c − o (o > 0) by a value that is continuous
    there and strictly increasing on [t, t + δ], the value lies strictly inside (c − o, c + o). -/
theorem band_after_crossing_up (d : ℝ → ℝ) (t c o δ : ℝ) (ho : 0 < o) (hδ : 0 < δ)
    (hc : ContinuousAt d t) (ht : d t = c - o)
    (hmono : StrictMonoOn d (Set.Icc t (t + δ))) :
    ∃ ε > 0, ∀ s, t < s → s < t + ε → c - o < d s ∧ d s < c + o := by
  obtain ⟨ε₁, hε₁, h⟩ := Metric.continuousAt_iff.1 hc (2 * o) (by linarith)
  refine ⟨min δ ε₁, lt_min hδ hε₁, fun s hs1 hs2 => ⟨?_, ?_⟩⟩
  · have hsδ : s < t + δ := lt_of_lt_of_le hs2 (by linarith [min_le_left δ ε₁])
    have := hmono ⟨le_refl t, by linarith⟩ ⟨le_of_lt hs1, le_of_lt hsδ⟩ hs1
    linarith
  · have hd : dist s t < ε₁ := by
      rw [Real.dist_eq, abs_lt]; constructor <;> linarith [min_le_right δ ε₁]
    have := h hd
    rw [Real.dist_eq, abs_lt] at this
    linarith [this.2]

/-- The mirror case: just after a downward crossing of the upper edge c + o, strictly inside. -/
theorem band_after_crossing_down (d : ℝ → ℝ) (t c o δ : ℝ) (ho : 0 < o) (hδ : 0 < δ)
    (hc : ContinuousAt d t) (ht : d t = c + o)
    (hmono : StrictAntiOn d (Set.Icc t (t + δ))) :
    ∃ ε > 0, ∀ s, t < s → s < t + ε → c - o < d s ∧ d s < c + o := by
  obtain ⟨ε₁, hε₁, h⟩ := Metric.continuousAt_iff.1 hc (2 * o) (by linarith)
  refine ⟨min δ ε₁, lt_min hδ hε₁, fun s hs1 hs2 => ⟨?_, ?_⟩⟩
  · have hd : dist s t < ε₁ := by
      rw [Real.dist_eq, abs_lt]; constructor <;> linarith [min_le_right δ ε₁]
    have := h hd
    rw [Real.dist_eq, abs_lt] at this
    linarith [this.1]
  · have hsδ : s < t + δ := lt_of_lt_of_le hs2 (by linarith [min_le_left δ ε₁])
    have := hmono ⟨le_refl t, by linarith⟩ ⟨le_of_lt hs1, le_of_lt hsδ⟩ hs1
    linarith

/-- The shadow of a retrograde period: the pre-shadow start p is the last time before the
    retrograde station R at the direct station's longitude, the post-shadow end q the first time
    after the direct station D at the retrograde station's longitude. -/
structure Shadow (lam : ℝ → ℝ) (R D p q : ℝ) : Prop where
  pre_at : lam p = lam D
  pre_before : p < R
  pre_last : ∀ s, p < s → s < R → lam s ≠ lam D
  post_at : lam q = lam R
  post_after : D < q
  post_first : ∀ s, D < s → s < q → lam s ≠ lam R

end Spec.Transits
