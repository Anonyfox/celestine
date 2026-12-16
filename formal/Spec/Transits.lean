import Spec.Reals

/-!
# Transits (module 12)

Engine: `ocaml/lib/transits.ml` on `Spec.Search` (crossings) and `Spec.Ephemeris`.

A transit is a moving longitude λ(t) against fixed natal longitudes Lⱼ. With d = λ − L:

* **exact hit** of aspect φ: d = φ or d = −φ (mod 360);
* **in orb**: |fold d − φ| ≤ o;
* **house ingress**: λ crosses a cusp;
* **shadow** of a retrograde period (`shadow`).

Each is a crossing of λ with a fixed level, so one crossings sweep over all levels of a body finds
them all (`Spec.Search.safe_step` holds for every level at once). Membership in an orb band only
changes at crossings of its edges, and the crossing's direction says which side follows
(`band_after_crossing`), so passes follow from the ordered event list and the membership at the
window's start, with no further evaluation.

Applying / separating is `Spec.Aspects.applying_iff` with the natal point at rest.
-/

namespace Spec.Transits

open Reals

variable {R : Type} [Reals R]

/-- Just after an upward crossing of the lower edge `c − o` of an orb band, at a rate
`0 < d' ≤ V`, the value lies strictly inside `(c − o, c + o)` for at least `2o/V`. A downward
crossing of the upper edge is this for `−d` and `−c`; the opposite crossings leave the band by
the same monotonicity. -/
theorem band_after_crossing {d d' : R → R} {t c o V δ : R}
    (hd : ∀ x, t ≤ x → x ≤ t + δ → HasDeriv d (d' x) x)
    (hv : ∀ x, t ≤ x → x ≤ t + δ → 0 < d' x ∧ d' x ≤ V) (ht : d t = c - o)
    {s : R} (s1 : t < s) (s2 : s ≤ t + δ) (hs : V * (s - t) < 2 * o) :
    c - o < d s ∧ d s < c + o := by
  have hd' : ∀ x, t ≤ x → x ≤ s → HasDeriv d (d' x) x := fun x x1 x2 => hd x x1 (by grind)
  obtain ⟨m, m1, m2, hm⟩ := mvt s1 hd'
  have := mul_pos' (hv m (by grind) (by grind)).1 (show 0 < s - t by grind)
  have := slope_le (m := V) hd' (fun x x1 x2 => (hv x x1 (by grind)).2) (Std.le_of_lt s1)
  grind

/-- The shadow `[p, q]` of a retrograde period from the retrograde station `tR` to the direct
station `tD`: `p` is the last time before `tR` at the direct station's longitude, `q` the first
time after `tD` at the retrograde station's longitude. -/
def shadow (lam : R → R) (tR tD p q : R) : Prop :=
  lam p = lam tD ∧ p < tR ∧ (∀ s, p < s → s < tR → lam s ≠ lam tD) ∧
    lam q = lam tR ∧ tD < q ∧ (∀ s, tD < s → s < q → lam s ≠ lam tR)

end Spec.Transits
