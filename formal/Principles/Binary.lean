import Principles.Interactions
import Principles.Stability

/-! Resolve a planetary system into a pair using its relative state
    and a mass fraction. All six components have the same transform. -/
noncomputable section
namespace Principles.Binary

def primary (f : ℝ) (c d : Vec) : Vec := fun i => c i-f*d i
def secondary (f : ℝ) (c d : Vec) : Vec := fun i => c i+(1-f)*d i
def centre (f : ℝ) (p q : Vec) : Vec := fun i => p i+f*(q i-p i)

theorem split (f : ℝ) (c d : Vec) :
    centre f (primary f c d) (secondary f c d) = c ∧
    secondary f c d - primary f c d = d := by
  constructor <;> funext i <;> simp only [centre,primary,secondary,Pi.sub_apply] <;> ring

theorem recover (f : ℝ) (p q : Vec) :
    primary f (centre f p q) (q-p) = p ∧ secondary f (centre f p q) (q-p) = q := by
  constructor <;> funext i <;> simp only [centre,primary,secondary,Pi.sub_apply] <;> ring

theorem weighted (μ ν : ℝ) (p q : Vec) (pos : 0 < μ+ν) (i : Fin 3) :
    (μ+ν)*centre (ν/(μ+ν)) p q i = μ*p i+ν*q i := by
  unfold centre
  field_simp
  ring

theorem rate (f : ℝ) (p q : ℝ → Vec) (v u : Vec) (t : ℝ)
    (dp : ∀ i, HasDerivAt (fun s => p s i) (v i) t)
    (dq : ∀ i, HasDerivAt (fun s => q s i) (u i) t) (k : Fin 3) :
    HasDerivAt (fun s => centre f (p s) (q s) k) (centre f v u k) t :=
  (dp k).add (((dq k).sub (dp k)).const_mul f)

/-- Internal attraction cancels in the barycentre. The remaining forces
    are evaluated at the two *different* locations of the bodies. -/
theorem external (μ ν : ℝ) (p q a b : Vec) (pos : 0 < μ+ν) :
    centre (ν/(μ+ν)) (field ν (p-q)+a) (field μ (q-p)+b) = centre (ν/(μ+ν)) a b := by
  funext k
  apply mul_left_cancel₀ pos.ne'
  rw [weighted _ _ _ _ pos,weighted _ _ _ _ pos,Pi.add_apply,Pi.add_apply]
  linarith [(shared_pair p q μ ν k).2.2]

/-- Every common first-order spatial variation cancels. Curvature
    determines the missing acceleration of a single point at c. -/
theorem curvature (f F slope left right : ℝ) :
    let a := F-f*slope+left
    let b := F+(1-f)*slope+right
    a+f*(b-a)-F = (1-f)*left+f*right := by
  dsimp
  ring

end Principles.Binary
