import RevolutionShort

/-! A one-day certificate from the initial acceleration vector.
    Each distance used for the inverse-cube variation is rounded down
    to a rational candidate. The kernel checks the direction of every
    rounding by squaring, independently of the witness generator. -/
noncomputable section
namespace Full.Day
open Principles
set_option maxHeartbeats 6000000
set_option maxRecDepth 8192

def speed (i : Full.Id) := (boxes i).v*(boxes i).hi
def radius (p : Fin 3 → ℚ) : ℚ :=
  let n := scalar p p*10^8
  (sqrtBits (n.num.toNat/n.den) 20 : ℚ)/10^4
def pair (i j : Full.Id) := (seeds i).p-(seeds j).p
def good (p : Fin 3 → ℚ) (v : ℚ) :=
  decide (0 ≤ v ∧ v < radius p ∧ radius p^2 ≤ scalar p p)
def price (m v r : ℚ) := 2*|m|/(r-v)^3*v
def bound (i : Full.Id) := ∑ j ∈ Finset.univ.erase i,
  (price (mass j) (speed i+speed j) (radius (pair i j))+
   price (mass j) (speed j) (radius (seeds j).p))

def unitOK (i : Full.Id) := good (seeds i).p (speed i) &&
  decide (4/10 ≤ radius (seeds i).p-speed i)
def pairOK (i j : Full.Id) := decide (i = j) || good (pair i j) (speed i+speed j)
def stepOK (i : Full.Id) :=
  decide (2*(seeds i).gm/(boxes i).l^3*(43/10^11+(boxes i).f/2)+bound i ≤ 85/10^11)

theorem radii : ∀ i, unitOK i = true := by decide +kernel
theorem gaps : ∀ i j, pairOK i j = true := by decide +kernel
theorem steps : ∀ i, stepOK i = true := by decide +kernel
end Full.Day
