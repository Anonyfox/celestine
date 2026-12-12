import Principles.LightTime

/-! Geometry of measured directions in any fixed or already rotated frame.
    Radians, days. Work on a local lift to avoid a spurious derivative of
    the longitude cut. No distance or angular normalization for a station. -/
noncomputable section
namespace Principles

def area (p q : Vec) := p 0*q 1-p 1*q 0
def plan (p q : Vec) := p 0*q 0+p 1*q 1
def longitudeRate (p v : Vec) := area p v / plan p p
def localAngle (p q : Vec) := Real.arctan (area p q / plan p q)

theorem angular (p : ℝ → Vec) (v : Vec) (t : ℝ) (valid : 0 < plan (p t) (p t))
    (h : ∀ i, HasDerivAt (fun u => p u i) (v i) t) :
    HasDerivAt (fun u => localAngle (p t) (p u)) (longitudeRate (p t) v) t := by
  let a := p t
  have hn : HasDerivAt (fun u => area a (p u)) (area a v) t :=
    ((h 1).const_mul (a 0)).sub ((h 0).const_mul (a 1))
  have hd : HasDerivAt (fun u => plan a (p u)) (plan a v) t :=
    ((h 0).const_mul (a 0)).add ((h 1).const_mul (a 1))
  have eq : area a (p t) = 0 := by unfold a area; ring
  have aux := (hn.div hd valid.ne').arctan
  change 0 < plan a (p t) at valid
  have num : 1/(1+(area a (p t)/plan a (p t))^2)*
      ((area a v*plan a (p t)-area a (p t)*plan a v)/plan a (p t)^2) =
      longitudeRate a v := by
    change _ = area a v / plan a (p t)
    rw [eq]
    field_simp
    ring
  simp only [Pi.div_apply] at aux
  rw [num] at aux
  exact aux

/-- Even time-dependent radial rescaling can be removed from a rate
    calculation. dr is the derivative of the omitted scale factor. -/
theorem normalization (p v : Vec) (r dr : ℝ) (positive : 0 < r) :
    longitudeRate (fun i => r*p i) (fun i => r*v i+dr*p i) = longitudeRate p v := by
  have num : area (fun i => r*p i) (fun i => r*v i+dr*p i) = r^2*area p v := by
    unfold area; ring
  have den : plan (fun i => r*p i) (fun i => r*p i) = r^2*plan p p := by
    unfold plan; ring
  rw [longitudeRate,num,den,mul_div_mul_left _ _ (pow_pos positive _).ne']
  rfl

theorem retrograde (p v : Vec) (valid : 0 < plan p p) :
    longitudeRate p v < 0 ↔ area p v < 0 := by rw [longitudeRate,div_lt_iff₀ valid,zero_mul]

/-- With retarded geometry the positive light-time denominator can also
    disappear. This sign needs no inverse trig, normalization, or division.
    An exact station gives zero. -/
theorem Light.sign (l : Light) (t : ℝ)
    (valid : 0 < plan (l.line t) (l.line t))
    (rangePos : 0 < length (l.line t)) (slow : length (l.emission t).v < l.c) :
    let r := l.line t
    let a := (l.emission t).v
    let b := (l.observer t).v
    let z := l.c*length r
    longitudeRate r (l.velocity t) < 0 ↔
      (z+dot r b)*area r a < (z+dot r a)*area r b := by
  intro r a b z
  have den : 0 < z+dot r a := by
    have d : length r*length a < length r*l.c := mul_lt_mul_of_pos_left slow rangePos
    unfold z
    linarith [(abs_le.mp (cauchy r a)).1]
  have dotSub : dot r (a-b) = dot r a-dot r b := by
    simp [dot,mul_sub,Finset.sum_sub_distrib]
  have rate : l.lagRate t = (dot r a-dot r b)/(z+dot r a) := by
    rw [← dotSub]; rfl
  have eq : area r (l.velocity t) = (1-l.lagRate t)*area r a-area r b := by
    change area r (fun i => a i*(1-l.lagRate t)-b i) = _
    unfold area; ring
  rw [retrograde _ _ valid,eq,rate,sub_neg]
  field_simp
  constructor <;> intro h <;> linarith

end Principles
