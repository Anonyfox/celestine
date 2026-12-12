import Principles.BodyField

/-! Rotational equations in inertial axes. Positions in AU, time in
    TDB days. Angular momenta and principal moments per unit mass.
    Triaxial rigid mantle and optional spherical dissipative core. -/
noncomputable section
namespace Principles

def scaled (a : ℝ) (x : Vec) : Vec := fun i => a*x i

theorem turn_dot (r p q : Vec) : dot (cross r p) q = dot r (cross p q) := by
  simp [dot,cross,area,Fin.sum_univ_succ]; ring

theorem normal_left (p q : Vec) : dot p (cross p q) = 0 := by
  simp [dot,cross,area,Fin.sum_univ_succ]; ring

theorem normal_right (p q : Vec) : dot q (cross p q) = 0 := by
  simp [dot,cross,area,Fin.sum_univ_succ]; ring

theorem triple (p q r : Vec) :
    cross p (cross q r) = scaled (dot p r) q-scaled (dot p q) r := by
  funext k
  fin_cases k <;> simp [cross,area,scaled,dot,Fin.sum_univ_succ] <;> ring

def Tangent (p : ℝ → Vec) (v : Vec) (t : ℝ) :=
  ∀ i, HasDerivAt (fun s => p s i) (v i) t

namespace Tangent
variable {p q : ℝ → Vec} {v u : Vec} {t : ℝ}
theorem sum (a : Tangent p v t) (b : Tangent q u t) :
    Tangent (fun s => p s+q s) (v+u) t := fun i => (a i).add (b i)
theorem diff (a : Tangent p v t) (b : Tangent q u t) :
    Tangent (fun s => p s-q s) (v-u) t := fun i => (a i).sub (b i)
theorem mul {f : ℝ → ℝ} {d : ℝ} (h : HasDerivAt f d t) (a : Tangent p v t) :
    Tangent (fun s => scaled (f s) (p s)) (scaled d (p t)+scaled (f t) v) t :=
  fun i => h.mul (a i)
theorem exterior (a : Tangent p v t) (b : Tangent q u t) :
    Tangent (fun s => cross (p s) (q s)) (cross v (q t)+cross (p t) u) t := by
  have pair (i j : Fin 3) : HasDerivAt (fun s => p s i*q s j-p s j*q s i)
      (v i*q t j-v j*q t i+(p t i*u j-p t j*u i)) t := by
    convert ((a i).mul (b j)).sub ((a j).mul (b i)) using 1; ring
  intro i
  fin_cases i
  · exact pair 1 2
  · exact pair 2 0
  · exact pair 0 1
end Tangent

namespace Attitude

/-- Body axes eⱼ and inertial angular momentum H. Invert the principal
    inertia tensor by projections. A fixed axis is not assumed. -/
structure Frame where
  e : Fin 3 → Vec
  orthogonal : ∀ i j, dot (e i) (e j) = if i = j then 1 else 0
  hand : cross (e 0) (e 1) = e 2

def Frame.axes (a : Frame) : Figure.Field.Axes := ⟨a.e 0,a.e 1,a.e 2⟩
def omega (a : Frame) (I H : Vec) : Vec :=
  ∑ j, scaled (dot H (a.e j)/I j) (a.e j)

theorem invert (a : Frame) (I H : Vec) (pos : ∀ j, 0 < I j) (j : Fin 3) :
    dot (omega a I H) (a.e j)*I j = dot H (a.e j) := by
  have h : dot (omega a I H) (a.e j) =
      ∑ i, dot H (a.e i)/I i*dot (a.e i) (a.e j) := by
    simp only [omega,dot,Finset.sum_apply,scaled,Finset.sum_mul,Finset.mul_sum,mul_assoc]
    rw [Finset.sum_comm]
  rw [h]; simp [a.orthogonal,(pos j).ne']

/-- The same interaction supplies the reaction torque. g is the
    gradient per GM of the exterior potential at displacement r. -/
def torque (m : ℝ) (r g : Vec) := scaled (-m) (cross r g)

theorem balance (M m : ℝ) (x y g : Vec) :
    scaled M (cross x (scaled (-m) g)) + scaled m (cross y (scaled M g)) +
      scaled M (torque m (y-x) g) = 0 := by
  funext k
  fin_cases k <;> simp [torque,cross,scaled,area] <;> ring

def coupling (drag : ℝ) (mantle core : Vec) := scaled drag (core-mantle)

theorem friction (k : ℝ) (w u : Vec) (nn : 0 ≤ k) :
    dot w (coupling k w u)+dot u (-coupling k w u) = -k*length (u-w)^2 ∧
    dot w (coupling k w u)+dot u (-coupling k w u) ≤ 0 := by
  have eq : dot w (coupling k w u)+dot u (-coupling k w u) = -k*length (u-w)^2 := by
    simp [length_sq,coupling,dot,scaled,Fin.sum_univ_three]; ring
  rw [eq]
  exact ⟨rfl,mul_nonpos_of_nonpos_of_nonneg (by linarith) (sq_nonneg _)⟩

structure Rotor where
  axes : Frame
  H : Vec
  core : Vec

structure Inertia where
  principal : Vec
  positive : ∀ j, 0 < principal j
  fluid : ℝ
  active : 0 < fluid
  drag : ℝ
  passive : 0 ≤ drag

def Inertia.spin (I : Inertia) (x : Rotor) := omega x.axes I.principal x.H
def Inertia.exchange (I : Inertia) (x : Rotor) :=
  coupling I.drag (I.spin x) (scaled (1/I.fluid) x.core)

structure Evolves (I : Inertia) (x : ℝ → Rotor) (τ : Vec) (t : ℝ) : Prop where
  axes : ∀ j, Tangent (fun s => (x s).axes.e j) (cross (I.spin (x t)) ((x t).axes.e j)) t
  mantle : Tangent (fun s => (x s).H) (τ+I.exchange (x t)) t
  fluid : Tangent (fun s => (x s).core) (-I.exchange (x t)) t

theorem total {I : Inertia} {x : ℝ → Rotor} {τ : Vec} {t : ℝ} (h : Evolves I x τ t) :
    Tangent (fun s => (x s).H+(x s).core) τ t := by
  simpa only [add_neg_cancel_right] using h.mantle.sum h.fluid

theorem rigid {p q : ℝ → Vec} {t : ℝ} {w : Vec}
    (a : Tangent p (cross w (p t)) t) (b : Tangent q (cross w (q t)) t) :
    HasDerivAt (fun s => dot (p s) (q s)) 0 t := by
  convert scalar_rate a b using 1
  simp [dot,cross,area,Fin.sum_univ_succ]; ring

/-- Euler's equation in each moving principal direction, recovered
    from the inertial torque law with no Euler angle singularities. -/
theorem euler {I : Inertia} {x : ℝ → Rotor} {τ : Vec} {t : ℝ} (h : Evolves I x τ t) (j : Fin 3) :
    HasDerivAt (fun s => dot (x s).H ((x s).axes.e j))
      (dot (τ+I.exchange (x t)-cross (I.spin (x t)) (x t).H) ((x t).axes.e j)) t := by
  convert scalar_rate h.mantle (h.axes j) using 1
  simp [dot,cross,area,Fin.sum_univ_succ]; ring

end Attitude
end Principles
