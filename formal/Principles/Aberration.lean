import Principles.Relativity
import Principles.Sky

/-! Special relativistic aberration from a Lorentz boost of the incoming
    light ray. β is observer velocity divided by c in fixed inertial axes.
    p points toward the source. Its length is the temporal light coordinate
    in the same units. No gravitational optics in this transformation. -/
noncomputable section
namespace Principles.Boost

def g (b : Vec) := Real.sqrt (1-dot b b)
def factor (p b : Vec) (r : ℝ) := r+dot p b/(1+g b)
def spatial (p b : Vec) (r : ℝ) : Vec := fun i => g b*p i+factor p b r*b i
def temporal (p b : Vec) (r : ℝ) := r+dot p b
def ray (p b : Vec) := spatial p b (length p)

theorem positive {b : Vec} (slow : length b < 1) : 0 < 1-dot b b := by
  rw [← length_sq]
  nlinarith [show 0 ≤ length b from Real.sqrt_nonneg _]

/-- Both components have been scaled by 1/γ. The omitted factor cancels
    from the direction and its derivative, even for an accelerating observer. -/
theorem metric (p b : Vec) (r : ℝ) (slow : length b < 1) :
    (temporal p b r)^2-length (spatial p b r)^2 =
      (g b)^2*(r^2-length p^2) := by
  have pos : 0 < g b := Real.sqrt_pos.mpr (positive slow)
  have eq : dot b b = 1-g b^2 := by
    have gg : g b^2 = 1-dot b b := Real.sq_sqrt (positive slow).le
    linarith
  rw [length_sq (spatial p b r)]
  unfold spatial
  rw [gram,length_sq,eq]
  unfold factor temporal
  field_simp
  ring

theorem distance (p b : Vec) (pos : 0 < length p) (slow : length b < 1) :
    length (ray p b) = length p+dot p b ∧ 0 < length p+dot p b := by
  have h := metric p b (length p) slow
  rw [sub_self,mul_zero,temporal] at h
  have lower : 0 < length p+dot p b := by
    linarith [(abs_le.mp (cauchy p b)).1,mul_lt_mul_of_pos_left slow pos]
  refine ⟨?_,lower⟩
  unfold ray
  nlinarith [show 0 ≤ length (spatial p b (length p)) from Real.sqrt_nonneg _]

def gRate (b a : Vec) := -(dot b a)/g b

def factorRate (p v b a : Vec) :=
  dot p v/length p + ((dot v b+dot p a) - dot p b/(1+g b)*gRate b a)/(1+g b)

def motion (p v b a : Vec) : Vec := fun k =>
  g b*v k+gRate b a*p k+factor p b (length p)*a k+factorRate p v b a*b k

variable {p b : ℝ → Vec} {v a : Vec} {t : ℝ}

theorem g_rate (db : ∀ i, HasDerivAt (fun u => b u i) (a i) t) (slow : length (b t) < 1) :
    HasDerivAt (fun u => g (b u)) (gRate (b t) a) t := by
  convert ((scalar_rate db db).const_sub 1).sqrt (positive slow).ne' using 1
  unfold gRate g
  rw [dot_flip a]
  ring

theorem rate (dp : ∀ i, HasDerivAt (fun u => p u i) (v i) t)
    (db : ∀ i, HasDerivAt (fun u => b u i) (a i) t)
    (pos : 0 < length (p t)) (slow : length (b t) < 1) (k : Fin 3) :
    HasDerivAt (fun u => ray (p u) (b u) k) (motion (p t) v (b t) a k) t := by
  have dg := g_rate db slow
  have gt : 0 < g (b t) := Real.sqrt_pos.mpr (positive slow)
  have h : 0 < 1+g (b t) := by positivity
  have df : HasDerivAt (fun u => factor (p u) (b u) (length (p u)))
      (factorRate (p t) v (b t) a) t := by
    convert (length_rate p v t dp pos).add
      ((scalar_rate dp db).div (dg.const_add 1) h.ne') using 1
    unfold factorRate
    field_simp
  convert (dg.mul (dp k)).add (df.mul (db k)) using 1
  unfold motion
  ring

theorem observed (dp : ∀ i, HasDerivAt (fun u => p u i) (v i) t)
    (db : ∀ i, HasDerivAt (fun u => b u i) (a i) t)
    (pos : 0 < length (p t)) (slow : length (b t) < 1)
    (pole : 0 < plan (ray (p t) (b t)) (ray (p t) (b t))) :
    HasDerivAt (fun u => localAngle (ray (p t) (b t)) (ray (p u) (b u)))
      (longitudeRate (ray (p t) (b t)) (motion (p t) v (b t) a)) t :=
  angular (fun u => ray (p u) (b u)) _ _ pole (rate dp db pos slow)

end Principles.Boost
