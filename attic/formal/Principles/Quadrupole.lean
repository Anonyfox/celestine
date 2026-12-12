import Principles.Solar

/-! Quadrupole of an oblate body with a fixed axis. k = J₂R² has
    units AU². z is its pole unit vector. μ is supplied by each
    direction of the pair interaction. -/
noncomputable section
namespace Principles.Figure
open Taylor Solar

def potential (k r h : ℝ) := k/2*(1/r^3-3*h^2/r^5)

def field (k : ℝ) (z p : Vec) : Vec := fun i =>
  3*k/2/length p^7*((5*dot z p^2-dot p p)*p i-2*dot z p*dot p p*z i)

theorem variation {r h : ℝ → ℝ} {a b t : ℝ} (k : ℝ) (positive : 0 < r t)
    (dr : HasDerivAt r a t) (dh : HasDerivAt h b t) :
    HasDerivAt (fun u => potential k (r u) (h u))
      (3*k/2/(r t)^7*((5*h t^2-(r t)^2)*r t*a-2*h t*r t^2*b)) t := by
  convert (((hasDerivAt_const t (1:ℝ)).div (dr.pow 3) (pow_ne_zero 3 positive.ne')).sub
    (((dh.pow 2).const_mul 3).div (dr.pow 5) (pow_ne_zero 5 positive.ne'))).const_mul (k/2) using 1
  norm_num
  field_simp
  ring

theorem gradient (k : ℝ) (z : Vec) {p : ℝ → Vec} {v : Vec} {t : ℝ}
    (dp : ∀ i, HasDerivAt (fun s => p s i) (v i) t) (pos : 0 < length (p t)) :
    HasDerivAt (fun s => potential k (length (p s)) (dot z (p s)))
      (dot (field k z (p t)) v) t := by
  have dh : HasDerivAt (fun s => dot z (p s)) (dot z v) t := by
    unfold dot
    exact HasDerivAt.fun_sum fun i _ => (dp i).const_mul _
  have eq : dot (field k z (p t)) v = 3*k/2/length (p t)^7*
      ((5*dot z (p t)^2-dot (p t) (p t))*dot (p t) v-2*dot z (p t)*dot (p t) (p t)*dot z v) := by
    let a := 5*dot z (p t)^2-dot (p t) (p t)
    let b := 2*dot z (p t)*dot (p t) (p t)
    let c := 3*k/2/length (p t)^7
    change dot (fun i => c*(a*p t i-b*z i)) v = c*(a*dot (p t) v-b*dot z v)
    simp only [dot,Finset.mul_sum,← Finset.sum_sub_distrib]
    apply Finset.sum_congr rfl
    intro i _
    ring
  rw [eq]
  convert variation (r := fun s => length (p s)) k pos (length_rate p v t dp pos) dh using 1
  rw [← length_sq]
  field_simp

def height (p : Path) (z : Vec) : Series := fun n t => ∑ i, scale (z i) (p i) n t

/-- t = q w³ = |p|⁻⁷. The entire extra field is a polynomial in
    the existing gravity variables. No incoming power series division. -/
def jet (k : ℝ) (z : Vec) (p : Path) (w : Series) (i : Fin 3) : Series :=
  let q := square p
  let h := height p z
  let t := product q (product w (product w w))
  let a := product (minus (scale 5 (product h h)) q) (p i)
  let b := scale (2*z i) (product h q)
  scale (3*k/2) (product t (minus a b))

variable {S : Set ℝ} {p : Path} {w : Series}

theorem regular (k : ℝ) (z : Vec) (hp : ∀ i, Valid S (p i)) (hw : Valid S w) (i : Fin 3) :
    Valid S (jet k z p w i) := by
  have hq := square_valid hp
  have hh : Valid S (height p z) :=
    Valid.summed (p := fun j => scale (z j) (p j)) fun j _ => (hp j).scaled _
  have ht := hq.prod (hw.prod (hw.prod hw))
  have ha := (((hh.prod hh).scaled 5).sub hq).prod (hp i)
  have hb := (hh.prod hq).scaled (2*z i)
  exact (ht.prod (ha.sub hb)).scaled _

theorem at_zero (k : ℝ) (z : Vec) (i : Fin 3) {t : ℝ}
    (pos : 0 < length (value p t)) (inverse : w 0 t = (length (value p t)^3)⁻¹) :
    jet k z p w i 0 t = field k z (value p t) i := by
  have mul (f g : Series) : product f g 0 t = f 0 t*g 0 t := by simp [product]
  have h : height p z 0 t = dot z (value p t) := rfl
  simp only [jet,scale,minus,mul,inverse,h,square_zero,field,← length_sq]
  change _ = _ * ((_ - _) * p i 0 t - _)
  field_simp

theorem all_orders (k : ℝ) (z : Vec) (domain : IsOpen S)
    (hp : ∀ i, Valid S (p i)) (hw : Valid S w)
    (pos : ∀ t ∈ S, 0 < length (value p t))
    (inverse : ∀ t ∈ S, w 0 t = (length (value p t)^3)⁻¹)
    (i : Fin 3) (a : Series) (ha : Valid S a)
    (law : ∀ t ∈ S, a 0 t = field k z (value p t) i)
    (n : ℕ) {t : ℝ} (ht : t ∈ S) : a n t = jet k z p w i n t := by
  refine Taylor.unique domain ha (regular k z hp hw i) ?_ n ht
  intro u hu
  rw [law u hu,at_zero k z i (pos u hu) (inverse u hu)]

theorem pole (ε : ℝ) : length ![0,Real.sin ε,Real.cos ε] = 1 := by
  simp [length,dot,Fin.sum_univ_succ,← sq,Real.sin_sq_add_cos_sq]

theorem reaction (a : Vec) (μ ν : ℝ) (k : Fin 3) :
    μ*(-ν*a k)+ν*(μ*a k) = 0 := by ring

end Principles.Figure
