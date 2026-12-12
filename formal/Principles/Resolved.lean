import Principles.TidalResponse
import Principles.Binary
import Mathlib.Tactic.DeriveFintype

/-! Finite resolved systems. The index set contains physical centres
    (including satellites), never a centre and its own barycentre as
    independent gravitating masses. AU, TDB day, GM in AU³/day². -/
noncomputable section
namespace Principles.Resolved
open Finset Attitude
variable {ι : Type} [Fintype ι]

/-- Recover any primary from the system barycentre and satellite
    offsets from the primary. Apply to both position and velocity. -/
def primary (M : ℝ) (m : ι → ℝ) (b : Vec) (d : ι → Vec) : Vec :=
  fun k => b k - (∑ j, m j*d j k)/(M+∑ j, m j)

theorem barycentre (M : ℝ) (m : ι → ℝ) (b : Vec) (d : ι → Vec)
    (pos : 0 < M+∑ j, m j) (k : Fin 3) :
    let p := primary M m b d
    M*p k + (∑ j, m j*(p k+d j k)) = (M+∑ j, m j)*b k := by
  intro p
  simp only [mul_add,sum_add_distrib,← sum_mul]
  unfold p primary; field_simp; ring

theorem primary_rate {b : ℝ → Vec} {d : ℝ → ι → Vec} {v : Vec} {u : ι → Vec}
    {t : ℝ} (M : ℝ) (m : ι → ℝ) (hb : Tangent b v t) (hd : ∀ j, Tangent (fun s => d s j) (u j) t) :
    Tangent (fun s => primary M m (b s) (d s)) (primary M m v u) t := by
  intro k
  exact (hb k).sub ((HasDerivAt.fun_sum (u := univ) (fun j _ =>
    (hd j k).const_mul (m j))).div_const _)

/-- Love response normalized to the dimensionless Legendre P₂. -/
theorem response (love R ratio distance : ℝ) (u p : Vec)
    (d : 0 < distance) (r : 0 < length p) :
    Figure.potential (-love*ratio*R^5/distance^3) (length p) (dot u p) =
    love*ratio*R^5/(distance^3*length p^3)*((3*(dot u p/length p)^2-1)/2) := by
  unfold Figure.potential
  field_simp
  ring

structure Shape where
  R : ℝ
  validRadius : 0 < R
  moments : List Figure.Field.Moment
  love : ℝ
  passive : 0 ≤ love
  lag : ℝ
  causal : 0 ≤ lag

structure Model (ι : Type) where
  mass : ι → ℝ
  positive : ∀ i, 0 ≤ mass i
  c : ℝ
  light : 0 < c
  sun : ι
  pole : Vec
  spin : ℝ
  shape : ι → Shape
  inertia : ι → Inertia

structure World (ι : Type) where
  orbit : ℝ → ι → State
  attitude : ℝ → ι → Rotor

/-- Use Cartesian components, including all three principal axes.
    Extending the formula off the rotation group gives an open domain
    for the differential equation. The physical solution stays on it. -/
inductive Channel
  | position | velocity | axis (j : Fin 3) | mantle | core
  deriving Fintype, DecidableEq

abbrev Config (ι : Type) := ι → Channel → Vec

def pack (w : World ι) (t : ℝ) : Config ι := fun i =>
  fun
  | .position => (w.orbit t i).p
  | .velocity => (w.orbit t i).v
  | .axis j => (w.attitude t i).axes.e j
  | .mantle => (w.attitude t i).H
  | .core => (w.attitude t i).core

namespace Flow
def axes (q : Config ι) (i : ι) : Figure.Field.Axes :=
  ⟨q i (.axis 0),q i (.axis 1),q i (.axis 2)⟩

def rotation (m : Model ι) (q : Config ι) (i : ι) : Vec :=
  ∑ j : Fin 3, scaled (dot (q i .mantle) (q i (.axis j))/(m.inertia i).principal j) (q i (.axis j))

def exchange (m : Model ι) (q : Config ι) (i : ι) :=
  coupling (m.inertia i).drag (rotation m q i) (scaled (1/(m.inertia i).fluid) (q i .core))

variable [DecidableEq ι] (m : Model ι) (q : Config ι)

def delta (i j : ι) := q i .position-q j .position
def energy (i : ι) := ∑ j ∈ univ.erase i, m.mass j/length (delta q i j)
def newton := force m.mass (fun i => q i .position)

def relativistic (i : ι) : Vec := ∑ j ∈ univ.erase i, scaled (m.mass j/m.c^2)
  (PN.term (energy m q i) (energy m q j) (delta q i j)
    (q i .velocity) (q j .velocity) (newton m q j))

def tide (i j : ι) (p : Vec) : Vec :=
  let spin := rotation m q i
  let K := -(m.shape i).love*(m.mass j/m.mass i)*(m.shape i).R^5
  Figure.Response.bulge K (m.shape i).lag spin (delta q j i)
    (q j .velocity-q i .velocity) p

/-- Field of i, evaluated at displacement p. The same gradient drives
    the target, the source recoil and the source rotation. -/
def gravity (i : ι) (p : Vec) :=
  if m.mass i = 0 then 0 else
    (Figure.Field.figure (m.shape i).R (axes q i) (m.shape i).moments).grad p +
      ∑ j ∈ univ.erase i, tide m q i j p

def pair (i j : ι) :=
  scaled (m.mass j) (gravity m q j (delta q i j)-gravity m q i (delta q j i))

def turning (i : ι) := ∑ j ∈ univ.erase i,
  torque (m.mass j) (delta q j i) (gravity m q i (delta q j i))

def dragging (i : ι) : Vec := if i = m.sun then 0 else
  Spin.acceleration m.spin m.pole (delta q i m.sun) (q i .velocity-q m.sun .velocity)

def acceleration (i : ι) :=
  newton m q i + relativistic m q i + (∑ j ∈ univ.erase i, pair m q i j) + dragging m q i

def rhs : Config ι := fun i =>
  fun
  | .position => q i .velocity
  | .velocity => acceleration m q i
  | .axis j => cross (rotation m q i) (q i (.axis j))
  | .mantle => turning m q i + exchange m q i
  | .core => -exchange m q i
end Flow

variable [DecidableEq ι] (m : Model ι) (w : World ι)

def delta (t : ℝ) := Flow.delta (pack w t)
def tide (t : ℝ) := Flow.tide m (pack w t)
def gravity (t : ℝ) := Flow.gravity m (pack w t)
def pair (t : ℝ) := Flow.pair m (pack w t)
def turning (t : ℝ) := Flow.turning m (pack w t)
def acceleration (t : ℝ) := Flow.acceleration m (pack w t)

omit [Fintype ι] [DecidableEq ι] in
theorem passive_tide (t : ℝ) (i j : ι) (sep : 0 < length (delta w t j i)) :
    let r := delta w t j i
    let spin := (m.inertia i).spin (w.attitude t i)
    let d := Figure.Response.lagVelocity spin r ((w.orbit t j).v-(w.orbit t i).v)
    let K := -(m.shape i).love*(m.mass j/m.mass i)*(m.shape i).R^5
    dot (tide m w t i j r - Figure.Response.static K r r) (-d) ≤ 0 := by
  intro r spin d K
  have sign : K ≤ 0 := mul_nonpos_of_nonpos_of_nonneg
    (mul_nonpos_of_nonpos_of_nonneg (neg_nonpos.mpr (m.shape i).passive)
      (div_nonneg (m.positive _) (m.positive _))) (pow_pos (m.shape i).validRadius 5).le
  have law := Figure.Response.dissipates K r d sep sign
  change dot (Figure.Response.static K r r +
    scaled (m.shape i).lag (Figure.Response.change K r d r) - Figure.Response.static K r r) _ ≤ _
  rw [add_sub_cancel_left]
  simpa only [dot,scaled,Finset.mul_sum,mul_assoc] using
    mul_nonpos_of_nonneg_of_nonpos (m.shape i).causal law

theorem recoil (t : ℝ) (i j : ι) :
    scaled (m.mass i) (pair m w t i j)+scaled (m.mass j) (pair m w t j i) = 0 := by
  funext k; simp only [scaled,pair,Flow.pair,Pi.add_apply,Pi.sub_apply,Pi.zero_apply]; ring

/-- Local ODE, including the first-order tidal response. -/
structure Solves (t : ℝ) : Prop where
  separate : ∀ i j, i ≠ j → 0 < length (delta w t i j)
  exterior : ∀ i j, i ≠ j → (m.shape i).R < length (delta w t j i)
  position : ∀ i, Tangent (fun s => (w.orbit s i).p) (w.orbit t i).v t
  velocity : ∀ i, Tangent (fun s => (w.orbit s i).v) (acceleration m w t i) t
  rotation : ∀ i, Evolves (m.inertia i) (fun s => w.attitude s i) (turning m w t i) t

theorem relative {t : ℝ} (h : Solves m w t) (i j : ι) :
    Tangent (fun s => delta w s i j) ((w.orbit t i).v-(w.orbit t j).v) t ∧
    Tangent (fun s => (w.orbit s i).v-(w.orbit s j).v)
      (acceleration m w t i-acceleration m w t j) t :=
  ⟨(h.position i).diff (h.position j),(h.velocity i).diff (h.velocity j)⟩

end Principles.Resolved
