import Principles.AstroTime
import Principles.Attitude
import Principles.Reconstruction

/-! Active right-handed rotations. The inertial input is equatorial
    GCRS, not the ecliptic J2000 basis used by the propagation tests.
    F-W bias and precession use IAU 2006 angles. The two compact
    nutation series retain the library's dominant terms only. -/
noncomputable section
namespace Principles.DateFrame
open Real Law

def x (a : ℝ) (p : Vec) : Vec :=
  ![p 0,cos a*p 1-sin a*p 2,sin a*p 1+cos a*p 2]
def z (a : ℝ) (p : Vec) : Vec :=
  ![cos a*p 0-sin a*p 1,sin a*p 0+cos a*p 1,p 2]

theorem x_dot (a : ℝ) (p q : Vec) : dot (x a p) (x a q) = dot p q := by
  simp [dot,x,Fin.sum_univ_succ]
  linear_combination (p 1*q 1+p 2*q 2)*sin_sq_add_cos_sq a
theorem z_dot (a : ℝ) (p q : Vec) : dot (z a p) (z a q) = dot p q := by
  simp [dot,z,Fin.sum_univ_succ]
  linear_combination (p 0*q 0+p 1*q 1)*sin_sq_add_cos_sq a

def spinX (a : ℝ) (p : Vec) : Vec := ![0,-a*p 2,a*p 1]
def spinZ (a : ℝ) (p : Vec) : Vec := ![-a*p 1,a*p 0,0]

structure Rotation where
  turn : ℝ → Vec → Vec
  shift : ℝ → Vec → Vec
  metric : ∀ t p q, dot (turn t p) (turn t q) = dot p q
  rate : ∀ {p : ℝ → Vec} {v : Vec} {t}, Tangent p v t →
    Tangent (fun s => turn s (p s)) (turn t v+shift t (p t)) t

def aroundX (a : Law) : Rotation where
  turn t := x (a.atDay t)
  shift t p := spinX (a.slope t) (x (a.atDay t) p)
  metric t := x_dot _
  rate := by
    intro p v t h k
    have d := a.proof t
    fin_cases k
    · simpa [x,spinX] using h 0
    · convert (d.cos.mul (h 1)).sub (d.sin.mul (h 2)) using 1
      simp [x,spinX]; ring
    · convert (d.sin.mul (h 1)).add (d.cos.mul (h 2)) using 1
      simp [x,spinX]; ring

def aroundZ (a : Law) : Rotation where
  turn t := z (a.atDay t)
  shift t p := spinZ (a.slope t) (z (a.atDay t) p)
  metric t := z_dot _
  rate := by
    intro p v t h k
    have d := a.proof t
    fin_cases k
    · convert (d.cos.mul (h 0)).sub (d.sin.mul (h 1)) using 1
      simp [z,spinZ]; ring
    · convert (d.sin.mul (h 0)).add (d.cos.mul (h 1)) using 1
      simp [z,spinZ]; ring
    · simpa [z,spinZ] using h 2

namespace Rotation
theorem add (r : Rotation) (t : ℝ) (p q : Vec) :
    r.turn t (p+q) = r.turn t p+r.turn t q := by
  let f := r.turn t
  have bil (a b c : Vec) : dot (a+b) c = dot a c+dot b c := by
    simp [dot,add_mul,Finset.sum_add_distrib]
  have sub (a b : Vec) : length (a-b)^2 = dot a a+dot b b-2*dot a b := by
    simp [length_sq,dot,Fin.sum_univ_three]; ring
  have zero : length (f (p+q)-(f p+f q))^2 = 0 := by
    have bil' (a b c : Vec) : dot a (b+c) = dot a b+dot a c := by
      simp [dot,mul_add,Finset.sum_add_distrib]
    rw [sub,bil (f p),bil' _ (f p),bil' _ (f p),bil' _ (f p)]
    simp only [f,r.metric]
    simp [dot,Fin.sum_univ_three]; ring
  funext i
  have le := Orbit.component i (f (p+q)-(f p+f q))
  rw [← length_sq,zero,Pi.sub_apply] at le
  exact sub_eq_zero.mp (sq_eq_zero_iff.mp (le_antisymm le (sq_nonneg _)))

def followedBy (r s : Rotation) : Rotation where
  turn t p := s.turn t (r.turn t p)
  shift t p := s.turn t (r.shift t p)+s.shift t (r.turn t p)
  metric t p q := by rw [s.metric,r.metric]
  rate := by
    intro p v t h
    simpa only [s.add,add_assoc] using s.rate (r.rate h)

def apply (r : Rotation) (t : ℝ) (s : State) : State :=
  ⟨r.turn t s.p,r.turn t s.v+r.shift t s.p⟩

theorem remove (r : Rotation) (t : ℝ) (s : State) :
    (r.apply t s).v-r.shift t s.p = r.turn t s.v := add_sub_cancel_right ..

theorem range (r : Rotation) (t : ℝ) (p : Vec) : length (r.turn t p) = length p := by
  rw [length,r.metric]; rfl
end Rotation

def gammaBar := seconds (secular (-0.052928) 10.556378 0.4932044 (-0.00031238) (-0.000002788) 0.0000000260)
def phiBar := seconds (secular 84381.412819 (-46.811016) 0.0511268 0.00053289 (-0.000000440) (-0.0000000176))
def psiBar := seconds (secular (-0.041775) 5038.481484 1.5584175 (-0.00018522) (-0.000026452) (-0.0000000148))
def obliquity := seconds (secular 84381.406 (-46.836769) (-0.0001831) 0.00200340 (-0.000000576) (-0.0000000434))
def meanNode := degrees (secular 125.0445479 (-1934.1362891) 0.0020754 (1/467441) (-1/60616000) 0)
def meanApogee := degrees (secular 263.3532465 4069.0137287 (-0.01032) (-1/80053) (1/18999000) 0)

def node := degrees (linear 125.044555 (-1934.136261))
def f := degrees (linear 93.272091 483202.017523)
def d := degrees (linear 297.850195 445267.111446)
def l := degrees (linear 134.963402 477198.867561)
def sun := degrees (linear 357.529109 35999.050290)
def twice := scale 2 (node+f)
def solar := twice-scale 2 d

def nutation := seconds (
    linear (-17.206) (-0.0175)*sine node - scale 1.317 (sine solar) -
    scale 0.228 (sine twice) + scale 0.207 (sine (scale 2 node)) +
    scale 0.148 (sine sun) + scale 0.071 (sine l) - scale 0.052 (sine (solar+sun)) -
    scale 0.039 (sine (twice-node)) - scale 0.030 (sine (twice+l)) +
    scale 0.022 (sine (solar-sun)) + scale 0.016 (sine (scale 2 d-l)) +
    scale 0.013 (sine (solar-node)) + scale 0.012 (sine (twice-l)))

def tilt := seconds (
    linear 9.2052331 0.0009086*cosine node + scale 0.5730336 (cosine solar) +
    scale 0.0978459 (cosine twice) - scale 0.0897492 (cosine (scale 2 node)) +
    scale 0.0073871 (cosine sun) + scale 0.0224386 (cosine (solar+sun)) +
    scale 0.0200728 (cosine (twice-node)) - scale 0.0095929 (cosine (solar-sun)) -
    scale 0.0068982 (cosine (solar-node)))

def longitudeShift (truth : Bool) := if truth then nutation else fixed 0
def epsilon (truth : Bool) := if truth then obliquity+tilt else obliquity
def mean := ((aroundZ (scale (-1) gammaBar)).followedBy
  (aroundX (scale (-1) phiBar))).followedBy (aroundZ psiBar)
def ecliptic (truth : Bool) := mean.followedBy (aroundZ (longitudeShift truth))
def equator (truth : Bool) := (ecliptic truth).followedBy (aroundX (epsilon truth))

/-- The extra nutation about z adds exactly its derivative, even
    when the unwrapped longitude crosses the display cut. -/
theorem z_speed (a b : ℝ) (p v : Vec) (reg : 0 < plan p p) :
    longitudeRate (z a p) (z a v + spinZ b (z a p)) = longitudeRate p v+b := by
  have den : plan (z a p) (z a p) = plan p p := by
    simp [plan,z]; linear_combination (p 0^2+p 1^2)*sin_sq_add_cos_sq a
  have num : area (z a p) (z a v+spinZ b (z a p)) = area p v+b*plan p p := by
    simp [area,plan,z,spinZ]
    linear_combination (p 0*v 1-p 1*v 0+b*(p 0^2+p 1^2))*sin_sq_add_cos_sq a
  rw [longitudeRate,longitudeRate,den,num,add_div,mul_div_cancel_right₀ _ reg.ne']

end Principles.DateFrame
