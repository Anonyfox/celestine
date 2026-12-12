import Principles.Revolutions

/-! On short arcs the force residual of the exact Kepler solution
    is cheaper and tighter than bounding rotating elements. The
    decision needs only two inequalities, no intermediate states. -/
noncomputable section
namespace Principles.Revolution
open Real Set Orbit

theorem euclidean {p : Vec} {e : ℝ} (le : ∀ i, |p i| ≤ e) : length p ≤ 2*e := by
  have ep := (abs_nonneg _).trans (le 0)
  have sq (i) := pow_le_pow_left₀ (abs_nonneg _) (le i) 2
  simp only [sq_abs] at sq
  rw [← sq_le_sq₀ (show 0 ≤ length _ from sqrt_nonneg _) (by positivity),length_sq]
  simp only [dot,Fin.sum_univ_three]
  linarith [sq 0,sq 1,sq 2,sq_nonneg e]

/-- A constant acceleration in AU/day², supplied at the initial epoch. -/
def offset (g : Vec) (t : ℝ) (s : State) : State :=
  ⟨s.p+(fun j => t^2/2*g j),s.v+(fun j => t*g j)⟩

variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
include h

theorem local_orbit {F L E A G : ℝ} {w : Vec} (speed : length w ≤ G) (lp : 0 < L)
    (inner : ∀ t ∈ uIcc a b, L ≤ length (s t).p)
    (peri : L ≤ (s a).axis μ*(1-h.start.shape.e))
    (perturb : ∀ t ∈ uIcc a b, length (f t-w) ≤ F)
    (ap : 0 ≤ A) (acc : 2*μ/L^3*(E+|b-a|^2/2*G)+F ≤ A) (short : |b-a|^2/2*A < E) :
    let k := offset w (b-a) (h.start.atDay (b-a))
    length ((s b).p-k.p) < E ∧ length ((s b).v-k.v) ≤ |b-a| * A := by
  let k := fun t => h.start.atDay (t-a)
  let m := fun t => offset w (t-a) (k t)
  let r := fun t => (s t).p-(m t).p
  let v := fun t => (s t).v-(m t).v
  let g := fun t => field μ (s t).p-field μ (k t).p+(f t-w)
  have dr : Control.Rate r v a b := by
    intro t ht i
    have d := (h.start.dynamics (t-a) i).2.1.scomp t ((hasDerivAt_id' t).sub_const a)
    have e : HasDerivAt (fun u => (u-a)^2/2*w i) ((t-a)*w i) t := by
      convert (((((hasDerivAt_id' t).sub_const a).pow 2).div_const 2).mul_const (w i)) using 1
      norm_num
    simpa only [one_smul,Function.comp_def] using ((h t ht).position i).sub (d.add e)
  have dv : Control.Rate v g a b := by
    intro t ht i
    have d := (h.start.dynamics (t-a) i).2.2.scomp t ((hasDerivAt_id' t).sub_const a)
    convert ((h t ht).velocity i).sub (d.add (((hasDerivAt_id' t).sub_const a).mul_const (w i))) using 1
    simp only [one_smul,g,k,Pi.add_apply,Pi.sub_apply]; ring
  have zero : length (r a) = 0 ∧ length (v a) = 0 := by
    simp [r,v,m,k,offset,h.start.initial,length,dot]
  have ok (t : ℝ) (ht : t ∈ uIcc a b) (small : length (r t) < E) : length (g t) ≤ A := by
    have bound : L ≤ length (k t).p := by
      unfold k
      rw [h.start.distance]
      exact peri.trans (mul_le_mul_of_nonneg_left (h.start.shape.lower _) h.start.major.le)
    have d := stability μ (s t).p (k t).p L lp (inner t ht) bound
    rw [abs_of_pos h.start.mass] at d
    have e : length ((s t).p-(k t).p) ≤ E+|b-a|^2/2*G := by
      let z : Vec := fun j => (t-a)^2/2*w j
      have eq : (s t).p-(k t).p = r t-(-z) := by
        unfold r m z offset; dsimp; abel
      rw [eq]
      apply (triangle ..).trans
      rw [length_neg]
      apply add_le_add small.le
      unfold z
      rw [Control.scaled,abs_of_nonneg (by positivity : 0 ≤ (t-a)^2/2),← sq_abs]
      exact mul_le_mul (div_le_div_of_nonneg_right (pow_le_pow_left₀ (abs_nonneg _)
        (abs_sub_left_of_mem_uIcc ht) 2) (by norm_num)) speed (sqrt_nonneg _) (by positivity)
    have tri := triangle (field μ (s t).p-field μ (k t).p) (-(f t-w))
    rw [sub_neg_eq_add,length_neg] at tri
    exact tri.trans ((add_le_add (d.trans (mul_le_mul_of_nonneg_left e
      (div_nonneg (by linarith [h.start.mass]) (by positivity)))) (perturb t ht)).trans acc)
  have res := Control.certify (ι := Unit) (r := fun _ => r) (v := fun _ => v) (a := fun _ => g)
    (fun _ => dr) (fun _ => dv) (fun _ => E) (fun _ => A) (fun _ => ap)
    (fun t ht small _ => ok t ht (small ())) (fun _ => by rw [zero.1,zero.2]; simpa using short)
    b right_mem_uIcc ()
  rw [zero.2,zero_add] at res
  exact res

/-- Composition with the finite-polynomial readout. -/
theorem offset_skip {F L E A G : ℝ} {w : Vec} (speed : length w ≤ G) (lp : 0 < L)
    (inner : ∀ t ∈ uIcc a b, L ≤ length (s t).p)
    (peri : L ≤ (s a).axis μ*(1-h.start.shape.e))
    (perturb : ∀ t ∈ uIcc a b, length (f t-w) ≤ F)
    (ap : 0 ≤ A) (acc : 2*μ/L^3*(E+|b-a|^2/2*G)+F ≤ A) (short : |b-a|^2/2*A < E)
    (ecc : h.start.shape.e ≤ 1/2) :
    let q := offset w (b-a) (drift h.start (b-a))
    length ((s b).p-q.p) < E+2*((s a).axis μ*tolerance) ∧
    ∀ j, |(s b).v j-q.v j| ≤ |b-a| * A+4*σ μ (s a)*tolerance/driftRadius h.start (b-a) := by
  intro q
  let k := h.start.atDay (b-a)
  let m := offset w (b-a) k
  obtain ⟨p,v⟩ := local_orbit h speed lp inner peri perturb ap acc short
  obtain ⟨rad,pos⟩ := drift_range h.start ecc (b-a)
  constructor
  · have tri := triangle ((s b).p-m.p) (q.p-m.p)
    rw [sub_sub_sub_cancel_right] at tri
    exact tri.trans_lt (add_lt_add_of_lt_of_le p
      (euclidean (fun j => by
        simp only [q,m,offset,Pi.sub_apply,Pi.add_apply,add_sub_add_right_eq_sub]
        exact (drift_error h.start ecc (b-a) j).1)))
  intro j
  apply (abs_sub_le _ (m.v j) _).trans
  apply add_le_add ((coordinate _ j).trans v)
  simp only [m,q,offset,Pi.add_apply,add_sub_add_right_eq_sub]
  have lo : 1/2 ≤ distance h.start (b-a) := le_trans (by linarith : 1/2 ≤ 1-h.start.shape.e)
    (h.start.shape.lower _)
  have speed : |k.v j| ≤ 2*σ μ (s a) := by
    have num : |distance h.start (b-a)*k.v j| ≤ σ μ (s a) := by
      unfold k
      rw [(prediction j h.start (b-a)).2,distance,mul_div_cancel₀ _ (h.start.shape.positive _).ne']
      exact (Transport.sides (units_bound h.start j).2 (positive h.start).le _).1
    rw [abs_mul,abs_of_pos (by linarith : 0 < distance h.start (b-a))] at num
    linarith [mul_le_mul_of_nonneg_right lo (abs_nonneg (k.v j))]
  have ev := (drift_error h.start ecc (b-a) j).2
  rw [abs_sub_comm] at ev rad
  apply (quotient ev rad speed pos).trans
  exact div_le_div_of_nonneg_right (by
    unfold tolerance
    linarith [mul_le_mul_of_nonneg_right ecc (positive h.start).le,positive h.start]) pos.le

theorem short_skip {F L E A : ℝ} (lp : 0 < L)
    (inner : ∀ t ∈ uIcc a b, L ≤ length (s t).p)
    (peri : L ≤ (s a).axis μ*(1-h.start.shape.e))
    (perturb : ∀ t ∈ uIcc a b, length (f t) ≤ F)
    (ap : 0 ≤ A) (acc : 2*μ/L^3*E+F ≤ A) (short : |b-a|^2/2*A < E)
    (ecc : h.start.shape.e ≤ 1/2) :
    let q := drift h.start (b-a)
    length ((s b).p-q.p) < E+2*((s a).axis μ*tolerance) ∧
    ∀ j, |(s b).v j-q.v j| ≤ |b-a| * A+4*σ μ (s a)*tolerance/driftRadius h.start (b-a) := by
  have g : length (0 : Vec) ≤ 0 := by simp [length,dot]
  have force : ∀ t ∈ uIcc a b, length (f t-0) ≤ F := by simpa
  simpa [offset,show (fun _ : Fin 3 => (0:ℝ)) = (0 : Vec) by rfl] using offset_skip h g lp inner peri force ap (by simpa) short ecc

end Principles.Revolution

