import Spec.Reals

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

open Reals

variable {R : Type} [Reals R]

/-- The progressed time of real time t: b + (t − b)/k. -/
def prog (b k t : R) : R := b + (t - b) / k

theorem progressed_strictMono (b k : R) (hk : 0 < k) {x y : R} (h : x < y) :
    prog b k x < prog b k y := by
  have := div_lt_div (show x - b < y - b by grind) hk
  unfold prog; grind

/-- The real time of progressed time q is b + k (q − b). -/
theorem progressed_inverse (b k q : R) (hk : k ≠ 0) : prog b k (b + k * (q - b)) = q := by
  unfold prog; grind

/-- Rates on the real axis are progressed rates divided by k. -/
theorem progressed_deriv (f : R → R) (f' b k t : R) (hf : HasDeriv f f' (prog b k t)) :
    HasDeriv (fun t => f (prog b k t)) (f' * (1 / k)) t := by
  have hp := deriv_add (deriv_const b t)
    (deriv_mul (deriv_add (deriv_id t) (deriv_const (-b) t)) (deriv_const k⁻¹ t))
  rw [show (0 : R) + ((1 + 0) * k⁻¹ + (t + -b) * 0) = 1 / k by grind] at hp
  exact deriv_comp hf (deriv_congr (fun t => by unfold prog; grind) hp)

/-- The lifted arc: if the net winding past the opposite point is w, the arc is s + 360 w. -/
theorem arc_lift (a s : R) (w : Int) (h : a = s + 360 * w) : a - 360 * w = s := by grind

/-- A directed body meets a natal longitude at an aspect exactly at a level of the Sun. -/
theorem solar_arc_level (x L φ sunB sunP : R) :
    x + (sunP - sunB) = L + φ ↔ sunP = sunB + L + φ - x := by
  constructor <;> intro h <;> grind

end Spec.Progressions
