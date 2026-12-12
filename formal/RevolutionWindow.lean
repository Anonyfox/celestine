import RevolutionNet
import RevolutionDay

/-! The largest simultaneous integer-minute interval for the uncorrected
    drift at J2000. Both endpoints are included. A separate lower bound
    proves actual failure, in both directions, at the very next minute. -/
noncomputable section
namespace Full.Window
open Principles Principles.Revolution Principles.Orbit Set
set_option maxHeartbeats 1200000
set_option maxRecDepth 8192

-- The exceptional index is a witness for the limiting body. The predicted
-- orbit itself uses exactly the same function for every target.
def residual (i : Full.Id) : ℝ := if i = 5 then 186/10^14 else 23/10^12
def rate (i : Full.Id) : ℝ := if i = 5 then 70/10^12 else 85/10^11

theorem saturn_data : (8:ℝ) ≤ (rings 5).inner ∧ (rings 5).w.F ≤ 40/10^9 ∧
    Day.variation 5 ≤ 303/10^12 := by
  obtain ⟨v,l,f⟩ := Net.saturn
  rw [Day.variation_eq]
  change (8:ℝ) ≤ ((boxes 5).l:ℝ) ∧ ((boxes 5).f:ℝ) ≤ _ ∧ _
  have a := (Rat.cast_le (K := ℝ)).mpr f
  have b := (Rat.cast_le (K := ℝ)).mpr v
  push_cast at a b
  exact ⟨by exact_mod_cast l,a,b⟩

private theorem saturn_scale : 2*((central:ℝ)+masses 5)/(rings 5).inner^3 ≤ 12/10^7 := by
  rw [div_le_iff₀ (pow_pos (rings 5).pos 3)]
  linarith [(Day.starting 5).high,pow_le_pow_left₀ (by norm_num) saturn_data.1 3]

theorem cap (i : Full.Id) :
    2*((central:ℝ)+masses i)/(rings i).inner^3*(residual i+(rings i).w.F/2)+
      23/100*Day.variation i ≤ rate i := by
  have lp := (rings i).pos
  have hm := (certifiedTest.fit i).start.mass
  by_cases sat : i = 5
  · subst i
    obtain ⟨_,f,v⟩ := saturn_data
    have z := (rings 5).w.f0
    simp only [residual,rate,if_true]
    linarith [mul_le_mul_of_nonneg_right saturn_scale
      (show 0 ≤ (186:ℝ)/10^14+(rings 5).w.F/2 by positivity)]
  have vn : 0 ≤ Day.variation i := by
    apply Finset.sum_nonneg
    intro j hj
    have v (k : Full.Id) : 0 ≤ Day.V k := by
      rw [Day.V,Day.speed,Rat.cast_mul]
      exact mul_nonneg (rings k).w.v0 (rings k).w.hp.le
    have a := sub_pos.mpr (Day.apart i j (Finset.mem_erase.mp hj).1).1
    have b := sub_pos.mpr (Day.range j).1
    have vi := v i
    have vj := v j
    unfold Revolution.price; positivity
  simp only [residual,rate,if_neg sat]
  have coeff : 0 ≤ 2*((central:ℝ)+masses i)/(rings i).inner^3 := by positivity
  linarith [Day.certified i]

private theorem remove_offset (p : Vec) (q : State) (w : Vec) (t : ℝ) :
    |length (p-q.p)-|t|^2/2*length w| ≤ length (p-(offset w t q).p) := by
  let z : Vec := fun j => t^2/2*w j
  have rev := reverse_triangle (p-q.p) z
  rw [show p-q.p-z = p-(q.p+z) by abel,
    show length z = |t|^2/2*length w by
      unfold z; rw [Control.scaled,abs_of_nonneg (by positivity : 0 ≤ t^2/2),sq_abs]] at rev
  exact rev

/-- Accounting for the quadratic offset in both directions gives a
    two-sided error interval for the uncorrected answer. -/
theorem bracket {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (time : |b-a| ≤ 23/100) (i : Full.Id) :
    let q := drift (certifiedTest.fit i).start (b-a)
    max (4/10) (rings i).inner ≤ length (s b i).p ∧
    |length ((s b i).p-q.p)-|b-a|^2/2*length (forcing masses initial i)| <
      residual i + 2*(41*tolerance) ∧
    ∀ j, |(s b i).v j-q.v j| * 149597870700/86400 < 14/1000 := by
  intro q
  obtain ⟨far,p,v⟩ := Day.control (E := residual i) (A := rate i) sys seed time (by norm_num) i
    (by unfold rate; split <;> norm_num) (by unfold rate residual; split <;> norm_num) (cap i)
  let w := forcing masses initial i
  refine ⟨far,(remove_offset _ q w (b-a)).trans_lt p,?_⟩
  intro j
  have lim : length w ≤ 25384/10^12 := (Net.max_force i).trans (by
    unfold Net.ceiling; split <;> norm_num)
  have A : rate i ≤ 85/10^11 := by unfold rate; split <;> norm_num
  have tri := abs_sub_le ((s b i).v j) (q.v j+(b-a)*w j) (q.v j)
  rw [add_sub_cancel_left,abs_mul] at tri
  have both := tri.trans (add_le_add (v j) (mul_le_mul time ((coordinate w j).trans lim)
    (abs_nonneg _) (by norm_num)))
  linarith

theorem safe {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (time : |b-a| ≤ 330/1440) (i : Full.Id) :
    let q := drift (certifiedTest.fit i).start (b-a)
    length ((s b i).p-q.p)*149597870700 < 100 ∧ 0 < dot q.p (s b i).p ∧
    acuteAngle q.p (s b i).p * 648000 / Real.pi < 26/100000 ∧
    ∀ j, |(s b i).v j-q.v j| * 149597870700/86400 < 14/1000 := by
  intro q
  obtain ⟨far,err,vel⟩ := bracket sys seed (by linarith) i
  have t := div_le_div_of_nonneg_right (pow_le_pow_left₀ (abs_nonneg _) time 2)
    (by norm_num : (0:ℝ) ≤ 2)
  have p := mul_le_mul t (Net.max_force i) (Real.sqrt_nonneg _) (by positivity)
  have close := (abs_lt.mp err).2
  obtain ⟨x,y,z⟩ := projection q.p (s b i).p
    ((by norm_num : (3:ℝ)/10 ≤ 4/10).trans (le_max_left ..)) far (by
      rw [← sub_lt_iff_lt_add,lt_min_iff]
      by_cases h : i = 5
      · subst i
        have l := le_max_right (4/10) (rings 5).inner
        norm_num [Net.ceiling,residual] at close p
        constructor <;> linarith [saturn_data.1]
      · have l := le_max_left (4/10) (rings i).inner
        norm_num [Net.ceiling,residual,h] at close p
        constructor <;> linarith)
  exact ⟨x,y,z,vel⟩

theorem edges {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) :
    let q := drift (certifiedTest.fit 5).start (b-a)
    let metres := length ((s b 5).p-q.p)*149597870700
    (|b-a| = 330/1440 → 99428/1000 < metres ∧ metres < 99994/1000) ∧
    (|b-a| = 331/1440 → 100033/1000 < metres ∧ metres < 100599/1000) := by
  intro q metres
  have high := Net.max_force 5
  norm_num [Net.ceiling] at high
  constructor <;> intro time <;>
    have h := abs_lt.mp (bracket sys seed (by linarith) 5).2.1
  all_goals
    rw [time] at h
    norm_num [residual,tolerance] at h
    constructor <;> linarith [Net.min_force]

private theorem increasing {t : ℝ} (le : 331/1440 ≤ t) (hi : t ≤ 1) :
    (331/1440)^2*(25382-(303*(331/1440)+1/10)) ≤
      t^2*(25382-(303*t+1/10)) := by
  have tn : 0 ≤ t := by linarith
  have sq : t^2 ≤ 1 := by linarith [pow_le_pow_left₀ tn hi 2]
  have z : 0 ≤ (t-331/1440)*(253819/10*(t+331/1440)-
      303*(t^2+t*(331/1440)+(331/1440)^2)) :=
    mul_nonneg (sub_nonneg.mpr le) (by linarith)
  linarith only [z]

/-- Every isolated offset from the first failing minute to a day
    is outside the 100 m band. The proof uses a monotone lower bound,
    without assuming that the actual error increases monotonically. -/
theorem outside {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (long : 331/1440 ≤ |b-a|) (day : |b-a| ≤ 1) :
    let q := drift (certifiedTest.fit 5).start (b-a)
    100 < length ((s b 5).p-q.p)*149597870700 := by
  intro q
  let t := |b-a|
  let A := (303*t+1/20)/10^12
  let E := t^2/2*((303*t+1/10)/10^12)
  have tp : 0 < t := by unfold t; linarith
  have hi : t ≤ 1 := day
  have ep : 0 ≤ E := by unfold E; positivity
  have small : E ≤ 152/10^12 := by
    unfold E
    have le := mul_le_mul (pow_le_pow_left₀ tp.le hi 2)
      (show 303*t+1/10 ≤ 304 by linarith) (by positivity) (by norm_num)
    linarith only [le]
  have capSat : 2*((central:ℝ)+masses 5)/(rings 5).inner^3*(E+(rings 5).w.F/2)+
      t*Day.variation 5 ≤ A := by
    obtain ⟨_,f,v⟩ := saturn_data
    have z := (rings 5).w.f0
    unfold A
    linarith [mul_le_mul_of_nonneg_right saturn_scale
      (show 0 ≤ E+(rings 5).w.F/2 by positivity),mul_le_mul_of_nonneg_left v tp.le]
  have short : t^2/2*A < E := by
    unfold A E; exact mul_lt_mul_of_pos_left (by linarith) (by positivity)
  have p := (Day.control sys seed le_rfl day 5 (by unfold A; positivity) short capSat).2.1
  let w := forcing masses initial 5
  have rev := remove_offset (s b 5).p q w (b-a)
  have estimate := (abs_lt.mp (rev.trans_lt p)).1
  change -(E+2*(41*tolerance)) < _ - t^2/2*length w at estimate
  unfold E tolerance at estimate
  have lo : 331/1440 ≤ t := long
  linarith only [estimate,increasing lo hi,
    mul_le_mul_of_nonneg_left Net.min_force (sq_nonneg t)]

theorem fails {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (time : |b-a| = 331/1440) :
    let q := drift (certifiedTest.fit 5).start (b-a)
    100 < length ((s b 5).p-q.p)*149597870700 := by
  exact outside sys seed time.ge (by linarith)

/-- Exact whole-minute cutoff for a continuous scan. This does not
    exclude isolated later returns to the tolerance band. -/
theorem scan {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) {n : ℕ} (duration : |b-a| = (n:ℝ)/1440) :
    (∀ t ∈ uIcc a b, ∀ i : Full.Id, let q := drift (certifiedTest.fit i).start (t-a)
      length ((s t i).p-q.p)*149597870700 < 100 ∧ 0 < dot q.p (s t i).p ∧
      acuteAngle q.p (s t i).p * 648000 / Real.pi < 26/100000 ∧
      ∀ j, |(s t i).v j-q.v j| * 149597870700/86400 < 14/1000) ↔ n ≤ 330 := by
  have restrict {t : ℝ} (ht : t ∈ uIcc a b) : System central masses s a t := by
    have sub := uIcc_subset_uIcc_left ht
    exact ⟨sys.solar,sys.masses,fun u hu => sys.sep u (sub hu),
      fun u hu => sys.distinct u (sub hu),fun u hu => sys.dp u (sub hu),
      fun u hu => sys.dv u (sub hu)⟩
  constructor
  · intro valid
    by_contra late
    have long : (331:ℝ) ≤ n := by exact_mod_cast (show 331 ≤ n by omega)
    have witness : ∃ t ∈ uIcc a b, |t-a| = 331/1440 := by
      rcases le_total a b with h|h
      · rw [uIcc_of_le h]
        rw [abs_of_nonneg (sub_nonneg.mpr h)] at duration
        exact ⟨a+331/1440,⟨by linarith,by linarith⟩,by rw [add_sub_cancel_left]; norm_num⟩
      · rw [uIcc_of_ge h]
        rw [abs_of_nonpos (sub_nonpos.mpr h)] at duration
        exact ⟨a-331/1440,⟨by linarith,by linarith⟩,by rw [sub_right_comm,sub_self]; norm_num⟩
    obtain ⟨t,ht,eq⟩ := witness
    exact (not_lt.mpr (fails (restrict ht) seed eq).le) (valid t ht 5).1
  · intro small t ht i
    have le : (n:ℝ) ≤ 330 := by exact_mod_cast small
    exact safe (restrict ht) seed (by linarith [abs_sub_left_of_mem_uIcc ht]) i

end Full.Window
#print axioms Full.Window.safe
#print axioms Full.Window.fails
#print axioms Full.Window.scan
#print axioms Full.Window.edges
#print axioms Full.Window.outside
