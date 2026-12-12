import Principles.Relativity
import Principles.Taylor

/-! Solar acceleration in the same coefficient basis as mutual gravity.
    Reuse q = |p|², w = |p|⁻³ and q' instead of another inverse root. -/
noncomputable section
namespace Principles.Solar
open Taylor
abbrev Path := Fin 3 → Series
def value (p : Path) (t : ℝ) : Vec := fun i => p i 0 t
def velocity (p : Path) : Path := fun i => D (p i)
def square (p : Path) : Series := fun n t => ∑ i, product (p i) (p i) n t

theorem square_zero (p : Path) (t : ℝ) :
    square p 0 t = dot (value p t) (value p t) := by
  simp [square,product,dot,value]

variable {S : Set ℝ} {p : Path} {w : Series}

theorem square_valid (hp : ∀ i, Valid S (p i)) : Valid S (square p) :=
  Valid.summed (p := fun i => product (p i) (p i)) fun i _ => (hp i).prod (hp i)

theorem radial (hp : ∀ i, Valid S (p i)) {t : ℝ} (ht : t ∈ S) :
    D (square p) 0 t = 2*dot (value p t) (value (velocity p) t) := by
  have hh (i : Fin 3) : HasDerivAt (fun s => value p s i) (value (velocity p) t i) t :=
    hp i 0 t ht
  have eq := scalar_rate hh hh
  rw [dot_flip (value (velocity p) t),← two_mul] at eq
  have f : square p 0 = fun t => dot (value p t) (value p t) := funext (square_zero p)
  have d := square_valid hp 0 t ht
  rw [f] at d
  exact d.unique eq

def minus (f g : Series) : Series := fun n t => f n t-g n t

def jet (μ c : ℝ) (p : Path) (w : Series) (i : Fin 3) : Series :=
  let q := square p
  let v := velocity p
  let radialFactor := minus (scale (4*μ) (product q w)) (square v)
  let a := product radialFactor (p i)
  let b := scale (-2) (product (D q) (v i))
  scale (μ/c^2) (product w (minus a b))

theorem regular (μ c : ℝ) (hp : ∀ i, Valid S (p i)) (hw : Valid S w) (i : Fin 3) :
    Valid S (jet μ c p w i) := by
  have hq := square_valid hp
  have hv : ∀ i, Valid S (velocity p i) := fun i => (hp i).diff
  have hr := ((hq.prod hw).scaled (4*μ)).sub (square_valid hv)
  exact (hw.prod ((hr.prod (hp i)).sub ((hq.diff.prod (hv i)).scaled (-2)))).scaled _

theorem at_zero (μ c : ℝ) (hp : ∀ i, Valid S (p i)) (i : Fin 3)
    {t : ℝ} (ht : t ∈ S) (pos : 0 < length (value p t))
    (inverse : w 0 t = (length (value p t)^3)⁻¹) :
    jet μ c p w i 0 t = correction μ c (value p t) (value (velocity p) t) i := by
  have mul (f g : Series) : product f g 0 t = f 0 t*g 0 t := by simp [product]
  simp only [jet,scale,minus,mul,inverse,radial hp ht,square_zero,← length_sq (value p t)]
  rw [show length (value p t)^2 * (length (value p t)^3)⁻¹ =
    (length (value p t))⁻¹ by field_simp]
  unfold correction value
  ring

/-- At every order the recurrence recovers the derivatives of the
    specified acceleration. Inputs through order n+1 suffice at order n. -/
theorem all_orders (μ c : ℝ) (domain : IsOpen S)
    (hp : ∀ i, Valid S (p i)) (hw : Valid S w)
    (pos : ∀ t ∈ S, 0 < length (value p t))
    (inverse : ∀ t ∈ S, w 0 t = (length (value p t)^3)⁻¹)
    (i : Fin 3) (a : Series) (ha : Valid S a)
    (law : ∀ t ∈ S, a 0 t = correction μ c (value p t) (value (velocity p) t) i)
    (n : ℕ) {t : ℝ} (ht : t ∈ S) : a n t = jet μ c p w i n t := by
  refine Taylor.unique domain ha (regular μ c hp hw i) ?_ n ht
  intro u hu
  rw [law u hu,at_zero μ c hp i hu (pos u hu) (inverse u hu)]

end Principles.Solar
