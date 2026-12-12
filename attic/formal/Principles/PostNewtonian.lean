import Principles.Solar

/-! First-order post-Newtonian interaction of point masses. Park et al.
    (2021), equation 27, β = γ = 1. The source acceleration inside 1/c²
    terms is the Newtonian one (order reduction). r = pᵢ − pⱼ. U and T
    are the positive Newtonian potentials at i and j, excluding self.
    Multiply the correction by μⱼ/c² and add to Newtonian acceleration. -/
noncomputable section
namespace Principles.PN

def term (U T : ℝ) (r u v a : Vec) (k : Fin 3) :=
  let d := length r
  let α := -4*U-T+dot u u+2*dot v v-4*dot u v-3/2*(dot r v/d)^2-dot r a/2;
  -r k/d^3*α+(4*dot r u-3*dot r v)/d^3*(u k-v k)+7/2*a k/d

def compact (U T q w speed relative proj diff ra r y a : ℝ) :=
  let radial := 4*U+T+speed-2*relative+3/2*(proj*(q*w))^2+ra/2
  w*(radial*r+(4*diff+proj)*y+7/2*q*a)

/-- One pair requires only the inverse cube w from the Newtonian field.
    The two orientations share q,w, |u−v|², r·(u−v). The scalar
    potential and squared speed are evaluated once per body. -/
theorem reuse (U T : ℝ) (r u v a : Vec) (k : Fin 3) (pos : 0 < length r) :
    term U T r u v a k = compact U T (dot r r) (length r^3)⁻¹
      (dot u u) (dot (u-v) (u-v)) (dot r v) (dot r (u-v)) (dot r a) (r k) ((u-v) k) (a k) := by
  have rel : dot (u-v) (u-v) = dot u u + dot v v - 2*dot u v := by
    simp only [dot,Finset.mul_sum,← Finset.sum_add_distrib,← Finset.sum_sub_distrib,Pi.sub_apply]
    apply Finset.sum_congr rfl
    intro _ _
    ring
  have proj : dot r (u-v) = dot r u-dot r v := by simp [dot,mul_sub,Finset.sum_sub_distrib]
  unfold term compact
  rw [← length_sq r,rel,proj,Pi.sub_apply]
  field_simp
  ring

theorem swap (r u v : Vec) :
    dot (-r) (v-u) = dot r (u-v) ∧ dot (v-u) (v-u) = dot (u-v) (u-v) := by
  rw [show v-u = -(u-v) by abel]
  simp only [dot,Pi.neg_apply,neg_mul_neg,true_and]

/-- Recover exactly the solar test-particle formula for a stationary
    source with no self potential or other bodies. -/
theorem central (μ c : ℝ) (r u : Vec) (k : Fin 3) :
    μ/c^2*term (μ/length r) 0 r u 0 0 k = Solar.correction μ c r u k := by
  have z (x : Vec) : dot x 0 = 0 := by simp [dot]
  simp only [term,z,Pi.zero_apply,Solar.correction,zero_div,zero_pow (by decide : 2 ≠ 0)]
  ring

open Taylor
/-- Smooth scalar coefficient stream. Product means convolution. -/
abbrev Jet (S : Set ℝ) := { f : Series // Valid S f }
namespace Jet
variable {S : Set ℝ}

def value (x : Jet S) (t : ℝ) := x.val 0 t
def times (x y : Jet S) : Jet S := ⟨_,x.property.prod y.property⟩
def byReal (x : Jet S) (k : ℝ) : Jet S := ⟨_,x.property.scaled k⟩
def plus (x y : Jet S) : Jet S := ⟨_,x.property.sub (y.property.scaled (-1))⟩

theorem times_zero (x y : Jet S) (t : ℝ) :
    (x.times y).value t = x.value t*y.value t := by simp [times,value,product]

theorem scale_zero (x : Jet S) (k t : ℝ) :
    (x.byReal k).value t = k*x.value t := rfl

theorem plus_zero (x y : Jet S) (t : ℝ) :
    (x.plus y).value t = x.value t+y.value t := by simp [plus,value,scale]

end Jet
variable {S : Set ℝ}

def pair (U T q w speed relative proj diff ra r y a : Jet S) :=
  let h := proj.times (q.times w)
  let radial := (((((U.byReal 4).plus T).plus speed).plus (relative.byReal (-2))).plus
    ((h.times h).byReal (3/2))).plus (ra.byReal (1/2))
  w.times (((radial.times r).plus (((diff.byReal 4).plus proj).times y)).plus
    ((q.times a).byReal (7/2)))

theorem all_orders (domain : IsOpen S)
    (U T q w speed relative proj diff ra r y a result : Jet S)
    (law : ∀ t ∈ S, result.value t =
      compact (U.value t) (T.value t) (q.value t) (w.value t) (speed.value t)
        (relative.value t) (proj.value t) (diff.value t) (ra.value t)
        (r.value t) (y.value t) (a.value t))
    (n : ℕ) {t : ℝ} (ht : t ∈ S) :
    result.val n t = (pair U T q w speed relative proj diff ra r y a).val n t := by
  refine Taylor.unique domain result.property (pair ..).property ?_ n ht
  intro u hu
  change result.value u = Jet.value _ u
  rw [law u hu]
  simp only [pair,Jet.times_zero,Jet.scale_zero,Jet.plus_zero,compact]
  ring

end Principles.PN
