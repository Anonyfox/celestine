import RevolutionDayData
import Principles.InitialForce

/-! No new samples. The initial acceleration is computed once from the
    same state as the Kepler ellipse. It can be shared by all offsets. -/
noncomputable section
namespace Full.Day
open Principles Principles.Revolution Principles.Orbit Set
set_option maxHeartbeats 1000000
set_option maxRecDepth 8192

theorem sound {p : Fin 3 → ℚ} {v : ℚ} (h : good p v) :
    (v:ℝ) < radius p ∧ (radius p:ℝ) ≤ length (fun k => p k) := by
  simp only [good,decide_eq_true_eq] at h
  have sq := (Rat.cast_le (K := ℝ)).mpr h.2.2
  push_cast at sq
  rw [scalar_correct] at sq
  exact ⟨by exact_mod_cast h.2.1,Real.le_sqrt_of_sq_le sq⟩

def R (i : Full.Id) : ℝ := radius (seeds i).p
def D (i j : Full.Id) : ℝ := radius (pair i j)
def V (i : Full.Id) : ℝ := speed i

theorem range (i : Full.Id) :
    V i < R i ∧ R i ≤ length (initial i).p ∧ 4/10 ≤ R i - V i := by
  have h := radii i
  simp only [unitOK,Bool.and_eq_true,decide_eq_true_eq] at h
  have g := (Rat.cast_le (K := ℝ)).mpr h.2
  push_cast at g
  exact ⟨(sound h.1).1,(sound h.1).2,g⟩

theorem apart (i j : Full.Id) (ne : j ≠ i) :
    V i+V j < D i j ∧ D i j ≤ length ((initial i).p-(initial j).p) := by
  have h := gaps i j
  simp only [Day.pairOK,Bool.or_eq_true,decide_eq_true_eq,Ne.symm ne,false_or] at h
  have g := sound h
  rw [Rat.cast_add] at g
  refine ⟨g.1,?_⟩
  have eq : (fun k => (pair i j k:ℝ)) = (initial i).p-(initial j).p := by
    funext k; simp only [pair,Pi.sub_apply,Rat.cast_sub]; rfl
  rw [eq] at g
  exact g.2

def variation (i : Full.Id) := ∑ j ∈ Finset.univ.erase i,
  (Revolution.price (masses j) (V i+V j) (D i j)+Revolution.price (masses j) (V j) (R j))

theorem variation_eq (i : Full.Id) : variation i = (Day.bound i:ℝ) := by
  unfold bound Day.price
  push_cast
  rfl

theorem certified (i : Full.Id) :
    2*((central:ℝ)+masses i)/(rings i).inner^3*(43/10^11+(rings i).w.F/2)+
      variation i ≤ 85/10^11 := by
  have h := (Rat.cast_le (K := ℝ)).mpr (of_decide_eq_true (steps i))
  unfold bound Day.price at h
  push_cast at h
  rw [masses,mass,Rat.cast_sub,add_sub_cancel]
  exact h

theorem starting (i : Full.Id) : Span ((central:ℝ)+masses i) 0 (rings i) := by
  rw [masses,mass,Rat.cast_sub,add_sub_cancel]
  apply span _ (short_conditions i)
  have h := short_conditions i
  simp only [shortTest,decide_eq_true_eq] at h
  have pos : 0 < (minutes i:ℝ) := by exact_mod_cast h.1
  rw [abs_zero]; positivity

theorem control {a b H E A : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (time : |b-a| ≤ H) (day : H ≤ 1) (i : Full.Id)
    (ap : 0 ≤ A) (short : H^2/2*A < E)
    (cap : 2*((central:ℝ)+masses i)/(rings i).inner^3*(E+(rings i).w.F/2)+H*variation i ≤ A) :
    let q := offset (forcing masses initial i) (b-a) (drift (certifiedTest.fit i).start (b-a))
    max (4/10) (rings i).inner ≤ length (s b i).p ∧
    length ((s b i).p-q.p) < E+2*(41*tolerance) ∧
    ∀ j, |(s b i).v j-q.v j| ≤ H*A+1/10^15 := by
  have test : Test central masses (s a) Full.horizon rings distances := seed.symm ▸ certifiedTest
  have size : |b-a| ≤ (Full.horizon:ℝ) := by norm_num [Full.horizon]; linarith
  have eq (k : Full.Id) : V k = (rings k).speed := by rw [V,speed,Rat.cast_mul]; rfl
  have vn (k : Full.Id) : 0 ≤ V k := by
    rw [eq]; exact mul_nonneg (rings k).w.v0 (rings k).w.hp.le
  have lim (k : Full.Id) : |b-a| * (rings k).speed ≤ H*V k := by
    rw [← eq]; exact mul_le_mul_of_nonneg_right time (vn k)
  have rad (k : Full.Id) : V k < R k ∧ R k ≤ length (s a k).p := by
    rw [seed]; exact ⟨(range k).1,(range k).2.1⟩
  have dist (i j : Full.Id) (ne : j ≠ i) :
      V i+V j < D i j ∧ D i j ≤ length ((s a i).p-(s a j).p) := by
    rw [seed]; exact apart i j ne
  have far : 4/10 ≤ length (s b i).p := by
    have moved := travel sys test size right_mem_uIcc i
      ((lim i).trans (mul_le_of_le_one_left (vn i) day))
    have near := (abs_le.mp ((reverse_triangle _ _).trans moved)).1
    linarith [(range i).2.2,(rad i).2]
  have tf := test.fit i
  norm_num [Full.horizon] at tf
  have arc := orbit sys test size i
  have f := forces sys test size i
  have inner (t : ℝ) (ht : t ∈ uIcc a b) := (state sys test size ht i).1.1.le
  obtain ⟨peri,axis,small,ok⟩ := geometry arc tf (starting i) (by linarith) f
  have sq := pow_le_pow_left₀ (abs_nonneg _) time 2
  have step : 2*((central:ℝ)+masses i)/(rings i).inner^3*
      (E+|b-a|^2/2*(rings i).w.F)+H*variation i ≤ A := by
    have mul := mul_le_mul_of_nonneg_right
      (pow_le_pow_left₀ (abs_nonneg _) (time.trans day) 2) (rings i).w.f0
    have pos := div_nonneg (mul_nonneg (show (0:ℝ) ≤ 2 by norm_num) arc.start.mass.le)
      (pow_pos (rings i).pos 3).le
    apply le_trans _ cap
    refine add_le_add (mul_le_mul_of_nonneg_left ?_ pos) le_rfl
    linarith only [mul]
  obtain ⟨p,v⟩ := offset_skip arc (f a left_mem_uIcc) (rings i).pos inner peri
    (variation_bound sys test size day vn lim rad dist i) ap step
    ((mul_le_mul_of_nonneg_right (div_le_div_of_nonneg_right sq (by norm_num)) ap).trans_lt short) small
  have replace : drift arc.start (b-a) = drift (certifiedTest.fit i).start (b-a) := by
    congr 1
    exact congrFun seed i
  have init : forcing masses (s a) i = forcing masses initial i := by rw [seed]
  dsimp only at p v ⊢
  rw [replace,init] at p
  refine ⟨max_le far (inner b right_mem_uIcc),p.trans_le (by unfold tolerance; linarith),?_⟩
  intro j
  have z := v j
  rw [replace,init] at z
  exact z.trans (add_le_add (mul_le_mul_of_nonneg_right time ap) ok)

theorem all {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (time : |b-a| ≤ 1) (i : Full.Id) :
    let q := offset (forcing masses initial i) (b-a) (drift (certifiedTest.fit i).start (b-a))
    length ((s b i).p-q.p)*149597870700 < 65 ∧ 0 < dot q.p (s b i).p ∧
    acuteAngle q.p (s b i).p * 648000 / Real.pi < 26/100000 ∧
    ∀ j, |(s b i).v j-q.v j| * 149597870700/86400 < 15/10000 := by
  intro q
  obtain ⟨far,p,v⟩ := control (E := 43/10^11) (A := 85/10^11) sys seed time le_rfl i
    (by norm_num) (by norm_num) (by rw [one_mul]; exact certified i)
  have obs := projection q.p (s b i).p (by norm_num : (3:ℝ)/10 ≤ 4/10)
    ((le_max_left ..).trans far) (p.trans_le (by norm_num [tolerance]))
  refine ⟨by unfold tolerance at p; linarith,obs.2.1,obs.2.2,?_⟩
  intro j
  linarith [v j]
end Full.Day
#print axioms Full.Day.all

