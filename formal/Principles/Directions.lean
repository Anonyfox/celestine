import Principles.Optics
import Mathlib.Analysis.SpecialFunctions.Complex.Arg

/-! Spherical readout, radians internally. Position angle at the pole
    is undefined. The local lift remains valid across the display cut. -/
noncomputable section
namespace Principles.Direction
open Real Optics

def circle (x y : ℝ) : ℂ := ⟨x,y⟩
def angle (y x : ℝ) := Complex.arg (circle x y)
def wrap (x : ℝ) := toIcoMod (mul_pos two_pos pi_pos) 0 x
def degrees (x : ℝ) := x*180/π
def longitude (p : Vec) := wrap (angle (p 1) (p 0))
def horizontal (p : Vec) := ‖circle (p 0) (p 1)‖
def latitude (p : Vec) := angle (p 2) (horizontal p)
def sphere (r l b : ℝ) : Vec := ![r*cos b*cos l,r*cos b*sin l,r*sin b]

theorem cut (x : ℝ) : 0 ≤ wrap x ∧ wrap x < 2*π :=
  toIcoMod_mem_Ico' (mul_pos two_pos pi_pos) x

theorem display (x : ℝ) : 0 ≤ degrees (wrap x) ∧ degrees (wrap x) < 360 := by
  obtain ⟨l,h⟩ := cut x
  exact ⟨by unfold degrees; positivity,by rw [degrees,div_lt_iff₀ pi_pos]; linarith⟩

theorem period (x : ℝ) : cos (wrap x) = cos x ∧ sin (wrap x) = sin x := by
  unfold wrap
  rw [← self_sub_toIcoDiv_zsmul,zsmul_eq_mul]
  exact ⟨cos_sub_int_mul_two_pi ..,sin_sub_int_mul_two_pi ..⟩

theorem hyp (x y : ℝ) : ‖circle x y‖^2 = x^2+y^2 := by
  rw [Complex.sq_norm,Complex.normSq_apply]; simp [circle,sq]

theorem nonnegative (p : Vec) : 0 ≤ length p := sqrt_nonneg _

theorem radial (p : Vec) : ‖circle (horizontal p) (p 2)‖ = length p := by
  rw [← sq_eq_sq₀ (norm_nonneg _) (nonnegative _),hyp,horizontal,hyp,length_sq]
  simp [dot,Fin.sum_univ_three,sq]

theorem recover (p : Vec) :
    sphere (length p) (longitude p) (latitude p) = p := by
  have x := Complex.norm_mul_cos_arg (circle (p 0) (p 1))
  have y := Complex.norm_mul_sin_arg (circle (p 0) (p 1))
  have a := Complex.norm_mul_cos_arg (circle (horizontal p) (p 2))
  have b := Complex.norm_mul_sin_arg (circle (horizontal p) (p 2))
  rw [radial] at a b
  unfold longitude
  simp only [sphere,(period _).1,(period _).2,latitude,angle,a,b]
  funext k; fin_cases k
  · exact x
  · exact y
  · rfl

theorem length_sphere (r l b : ℝ) (nn : 0 ≤ r) : length (sphere r l b) = r := by
  rw [← sq_eq_sq₀ (nonnegative _) nn,length_sq]
  simp [dot,sphere,Fin.sum_univ_succ]
  linear_combination (r*cos b)^2*sin_sq_add_cos_sq l + r^2*sin_sq_add_cos_sq b

/-- A common positive scale changes neither angle. -/
theorem ray (a : ℝ) (p : Vec) (pos : 0 < a) :
    longitude (scaled a p) = longitude p ∧ latitude (scaled a p) = latitude p := by
  have eq (x y : ℝ) : circle (a*x) (a*y) = (a:ℂ)*circle x y := by
    apply Complex.ext <;> simp [circle]
  have h : horizontal (scaled a p) = a*horizontal p := by
    simp only [horizontal,scaled,eq,norm_mul,Complex.norm_of_nonneg pos.le]
  simp only [longitude,latitude,h,angle,scaled,eq,Complex.arg_real_mul _ pos]
  simp

/-- A fixed local angle chart for taking the derivative, even at 0°. -/
def lift (p q : Vec) := longitude p + localAngle p q

theorem anchor (p : Vec) : lift p p = longitude p := by
  simp [lift,localAngle,area,mul_comm]

theorem lift_ray (p q : Vec) (front : 0 < plan p q) :
    horizontal p * horizontal q * cos (longitude q-longitude p) = plan p q ∧
    horizontal p * horizontal q * sin (longitude q-longitude p) = area p q ∧
    localAngle p q = arctan (sin (longitude q-longitude p)/cos (longitude q-longitude p)) := by
  have x (r : Vec) : horizontal r*cos (longitude r) = r 0 := by
    rw [longitude,(period _).1]; exact Complex.norm_mul_cos_arg _
  have y (r : Vec) : horizontal r*sin (longitude r) = r 1 := by
    rw [longitude,(period _).2]; exact Complex.norm_mul_sin_arg _
  have a : horizontal p * horizontal q * cos (longitude q-longitude p) = plan p q := by
    rw [cos_sub,plan]
    conv_rhs => rw [← x p,← x q,← y p,← y q]
    ring
  have b : horizontal p * horizontal q * sin (longitude q-longitude p) = area p q := by
    rw [sin_sub,area]
    conv_rhs => rw [← x p,← x q,← y p,← y q]
    ring
  have ne : horizontal p * horizontal q ≠ 0 := by
    intro z; rw [z,zero_mul] at a; exact front.ne a
  exact ⟨a,b,by rw [localAngle,← b,← a,mul_div_mul_left _ _ ne]⟩

structure Place where
  lon : ℝ
  lat : ℝ
  distance : ℝ
  speed : ℝ
  retrograde : Bool

def read (r : State) (distance : ℝ) (speed : Bool) : Place :=
  let v := if speed then degrees (longitudeRate r.p r.v) else 0
  ⟨degrees (longitude r.p),degrees (latitude r.p),distance,v,decide (v < 0)⟩

theorem stationary (p : State) (d : ℝ) (enabled : Bool) :
    (read p d enabled).retrograde = true ↔ enabled = true ∧ area p.p p.v < 0 ∧ 0 < plan p.p p.p := by
  have nn : 0 ≤ plan p.p p.p := by unfold plan; nlinarith [sq_nonneg (p.p 0),sq_nonneg (p.p 1)]
  cases enabled
  · simp [read]
  simp only [read,if_true,decide_eq_true_eq,true_and]
  rcases nn.eq_or_lt with h|h
  · simp [longitudeRate,← h,degrees]
  rw [← Principles.retrograde _ _ h, and_iff_left h,degrees,div_lt_iff₀ pi_pos]
  constructor <;> intro <;> linarith

theorem speed {p : ℝ → State} {t : ℝ} (h : tracks p t) (valid : 0 < plan (p t).p (p t).p)
    (d : ℝ) :
    HasDerivAt (fun u => degrees (lift (p t).p (p u).p)) (read (p t) d true).speed t := by
  exact (((angular _ _ _ valid h).const_add _).mul_const _).div_const _

def separation (p q : Vec) := angle (length (cross p q)) (dot p q)
theorem pair (p q : Vec) :
    0 ≤ separation p q ∧ separation p q ≤ π ∧
    length p*length q*cos (separation p q) = dot p q ∧
    length p*length q*sin (separation p q) = length (cross p q) := by
  let c := circle (dot p q) (length (cross p q))
  have eq : ‖c‖ = length p*length q := by
    rw [← sq_eq_sq₀ (norm_nonneg _) (mul_nonneg (nonnegative _) (nonnegative _)),mul_pow]
    unfold c; rw [hyp,add_comm,lagrange]
  rw [← eq]
  exact ⟨Complex.arg_nonneg_iff.mpr (nonnegative _),Complex.arg_le_pi c,
    Complex.norm_mul_cos_arg c,Complex.norm_mul_sin_arg c⟩

theorem invariant (p q : Vec) (r : DateFrame.Rotation) (t : ℝ) :
    separation (r.turn t p) (r.turn t q) = separation p q := by
  have e := lagrange (r.turn t p) (r.turn t q)
  rw [r.metric,r.range,r.range] at e
  have c := (sq_eq_sq₀ (nonnegative _) (nonnegative _)).mp
    (show length (cross (r.turn t p) (r.turn t q))^2 = length (cross p q)^2 by
      linarith [lagrange p q])
  rw [separation,separation,c,r.metric]

end Principles.Direction
