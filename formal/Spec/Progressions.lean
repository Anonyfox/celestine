import Mathlib

/-!
# Progressions (module 12)

Engine: `ocaml/lib/progressions.ml`, on `Spec.Ephemeris`, `Spec.Houses` and the kernels of
`Spec.Search` (through `Spec.Events` and `Spec.Transits`).

**Time map.** A progression reads the sky at the progressed time p(t) = b + (t − b)/k for birth b
and a rate k > 0 of real days per progressed day:

* secondary: one day per tropical year, k = Y;
* tertiary: one day per tropical month, k = M;
* minor: one tropical month per year, k = Y/M.

Y and M are not inputs: they are 360° over the rates of the Sun's and the Moon's mean longitudes
of date, L☉ = F + Ω − D and L☾ = F + Ω, from the arguments derived in module 4
(`Spec.Frames`): Y = 365.242192 days, M = 27.321582 days.

The map is affine and increasing (`progressed_strictMono`), so an event of the progressed sky (a
crossing of a level by a longitude, a sign change of a rate) at progressed time q happens in life
at the one real time t = b + k (q − b) (`progressed_inverse`), in the same direction, with rate
divided by k (`progressed_deriv`): every progressed event is a module 11 event searched on the
progressed window and mapped back.

**Arc.** The arc of a body from its natal place is the lifted difference λ(p) − λ(b). With
s = signed(λ(p) − λ(b)) ∈ [−180°, 180°) it is s + 360 w, w the net number of upward crossings of
the natal place's opposite point λ(b) + 180° in (b, p] (`arc_lift`): exact for the progressed Moon's
whole turns, where a mean-motion count is not.

**Solar arc.** Directed positions are x + A(t) with A(t) = λ☉(p(t)) − λ☉(b). A directed body x
meets a natal longitude L at aspect φ when λ☉(p) = λ☉(b) + L + φ − x (`solar_arc_level`): every
directed aspect and directed ingress is a crossing of the progressed Sun with a fixed level.
-/

namespace Spec.Progressions

/-- The progressed time of real time t: b + (t − b)/k. -/
noncomputable def prog (b k t : ℝ) : ℝ := b + (t - b) / k

theorem progressed_strictMono (b k : ℝ) (hk : 0 < k) : StrictMono (prog b k) := by
  intro x y h
  unfold prog
  have : (x - b) / k < (y - b) / k := div_lt_div_of_pos_right (by linarith) hk
  linarith

/-- The real time of progressed time q is b + k (q − b). -/
theorem progressed_inverse (b k q : ℝ) (hk : k ≠ 0) : prog b k (b + k * (q - b)) = q := by
  unfold prog
  field_simp
  ring

/-- Rates on the real axis are progressed rates divided by k. -/
theorem progressed_deriv (f : ℝ → ℝ) (f' b k t : ℝ) (hf : HasDerivAt f f' (prog b k t)) :
    HasDerivAt (fun t => f (prog b k t)) (f' * (1 / k)) t := by
  have hp : HasDerivAt (prog b k) (1 / k) t := by
    unfold prog
    have := ((hasDerivAt_id t).sub_const b).div_const k
    simpa using this.const_add b
  exact hf.comp t hp

/-- The lifted arc: if the net winding past the opposite point is w, the arc is s + 360 w. -/
theorem arc_lift (a s : ℝ) (w : ℤ) (h : a = s + 360 * w) : a - 360 * w = s := by linarith

/-- A directed body meets a natal longitude at an aspect exactly at a level of the Sun. -/
theorem solar_arc_level (x L φ sunB sunP : ℝ) :
    x + (sunP - sunB) = L + φ ↔ sunP = sunB + L + φ - x := by
  constructor <;> intro h <;> linarith

end Spec.Progressions
