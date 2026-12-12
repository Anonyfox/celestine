import RevolutionTest
import Principles.WholeTurns
import Mathlib.Analysis.Real.Pi.Bounds

/-! A worked full-system return, in both time directions. -/
noncomputable section
namespace Full.Mercury
open Principles Principles.Orbit Principles.Revolution Set Real
set_option maxHeartbeats 1000000
set_option maxRecDepth 8192

def envelope : Envelope :=
  ⟨156/10^10,2059/10000,126/100,27644/10^6,27652/10^6,
    by norm_num,by norm_num,by norm_num,by norm_num,by norm_num,by norm_num⟩
def shell : Band := ⟨envelope,307/1000,467/1000,by norm_num⟩

theorem data : rings 0 = shell ∧
    29591/10^8 ≤ (central:ℝ)+masses 0 ∧ (central:ℝ)+masses 0 ≤ 29592/10^8 ∧
    466/1000 ≤ length (initial 0).p := by
  constructor
  · change band ⟨0.307,0.467,1.26,0.027644,0.027652,0.2059,15.6/10^9,0⟩ (row 0).2.1 = shell
    norm_num [band,shell,envelope]
  rw [masses,mass,Rat.cast_sub,add_sub_cancel]
  have low : 29591/10^8 ≤ (seeds 0).gm := by decide +kernel
  have high : (seeds 0).gm ≤ 29592/10^8 := by decide +kernel
  have rad : (466/1000)^2 ≤ scalar (seeds 0).p (seeds 0).p := by decide +kernel
  have l := (Rat.cast_le (K := ℝ)).mpr low
  have u := (Rat.cast_le (K := ℝ)).mpr high
  have r := (Rat.cast_le (K := ℝ)).mpr rad
  push_cast at l u r
  rw [scalar_correct] at r
  exact ⟨l,u,Real.le_sqrt_of_sq_le r⟩

structure Domain (μ : ℝ) (p : State) : Prop where
  low : 29591/10^8 ≤ μ
  high : μ ≤ 29592/10^8
  rad : 466/1000 ≤ length p.p
  fit : Fits shell μ 176 p

variable {μ t : ℝ} {p : State} (d : Domain μ p)
include d

theorem constants :
    let h := d.fit.start
    let r := envelope.rates h.mass
    r.work ≤ 153/10^9 ∧ r.shape ≤ 113/10^8 ∧ r.length ≤ 107/10^8 ∧
    r.speed ≤ 76/10^9 ∧ 3*envelope.hi/μ ≤ 281 := by
  have gainBound : gain ≤ 7/3 := by rw [gain,Real.sqrt_le_iff]; norm_num
  have hm := d.fit.start.mass
  have prod := mul_le_mul_of_nonneg_left gainBound hm.le
  dsimp only [Envelope.rates,Envelope.K,Envelope.T,Envelope.U,envelope]
  refine ⟨?_,?_,?_,?_,?_⟩ <;> field_simp <;> linarith [d.low,d.high]

theorem scale : 27647/10^6 ≤ σ μ p ∧ σ μ p ≤ 27649/10^6 ∧
    1201/1000 ≤ R μ p ∧ p.axis μ ≤ 388/1000 ∧ d.fit.start.shape.e ≤ 206/1000 := by
  have l := d.fit.room.lower
  have u := d.fit.room.upper
  have e := d.fit.room.inside
  norm_num [shell,envelope,Envelope.U] at l u e
  have lo : 27647/10^6 ≤ σ μ p := by linarith
  have hi : σ μ p ≤ 27649/10^6 := by linarith
  have hp := d.fit.start.mass
  have sq := pow_le_pow_left₀ (by norm_num) lo 2
  refine ⟨lo,hi,?_,?_,by linarith⟩
  · rw [R,le_div_iff₀ hp]
    linarith [mul_le_mul d.rad sq (by norm_num) (Real.sqrt_nonneg _),d.high]
  · rw [← units d.fit.start,div_le_iff₀ (pow_pos (positive d.fit.start) 2)]
    linarith [d.high]

theorem period {k : ℤ} (one : |(k:ℝ)| = 1 ∨ |(k:ℝ)| = 2) (turn : mean μ p*t=k*(2*π)) :
    879/10*|(k:ℝ)| < |t| ∧ |t| < 88*|(k:ℝ)| := by
  obtain ⟨l,u,_⟩ := scale d
  have pos := positive d.fit.start
  have mass := d.fit.start.mass
  have eq := congrArg abs turn
  rw [mean,abs_mul,abs_of_pos (by positivity : 0 < σ μ p^3/μ),abs_mul,
    abs_of_pos (by positivity : 0 < 2*π),div_mul_eq_mul_div,div_eq_iff mass.ne'] at eq
  have tl := mul_le_mul_of_nonneg_right (pow_le_pow_left₀ (by norm_num) l 3) (abs_nonneg t)
  have th := mul_le_mul_of_nonneg_right (pow_le_pow_left₀ pos.le u 3) (abs_nonneg t)
  have pl := mul_le_mul pi_gt_d4.le d.low (by norm_num) pi_pos.le
  have ph := mul_le_mul pi_lt_d4.le d.high mass.le (by norm_num)
  rcases one with i|i <;> rw [i] at eq ⊢ <;> constructor <;> linarith


structure Caps (H P X V : ℝ) : Prop where
  horizon : H ≤ 176
  phase : ((793/10^9+113/10^8*(145/100))*H+58/10^9/2*H^2) ≤ P*(12/10-113/10^8*(97/10))
  positive : 0 ≤ P
  pos : (107/10^8*(145/100*H+97/10*P)+388/1000*P)*149597870700 < X*1000
  vel : (76/10^9*H+27649/10^6*P+(113/10^8*H+206/1000*P)*(35/1000))*149597870700 <
    V*86400*(12/10)
  vn : 0 ≤ V

def angle (k : ℤ) : ℝ := if |(k:ℝ)| = 1 then 366/10^6 else 1106/10^6
def km (k : ℤ) : ℝ := if |(k:ℝ)| = 1 then 42000 else 106000
def mps (k : ℤ) : ℝ := if |(k:ℝ)| = 1 then 34 else 86

omit d in
theorem caps {k : ℤ} (one : |(k:ℝ)| = 1 ∨ |(k:ℝ)| = 2) :
    Caps (88*|(k:ℝ)|) (angle k) (km k) (mps k) := by
  rcases one with i|i <;> constructor <;> norm_num [angle,km,mps,i]

def directCap (k : ℤ) : ℝ := if |(k:ℝ)| = 1 then 997/10^6 else 3486/10^6

theorem direct {x : ℝ} {k : ℤ} (one : |(k:ℝ)| = 1 ∨ |(k:ℝ)| = 2)
    (time : |x| ≤ 88*|(k:ℝ)|) :
    (envelope.rates d.fit.start.mass).phase d.fit.start.shape.e x ≤ directCap k := by
  obtain ⟨work,sh,_⟩ := constants d
  have sm := (scale d).2.2.2.2
  have sq := pow_le_pow_left₀ (abs_nonneg _) time 2
  rw [sq_abs] at sq
  let r := envelope.rates d.fit.start.mass
  have ch : r.chord x ≤ 2*(88*|(k:ℝ)|) := (min_le_left ..).trans (by linarith)
  rw [Rates.phase,div_le_iff₀ (sub_pos.mpr d.fit.start.shape.bound)]
  have w := mul_le_mul work sq (sq_nonneg _) (by norm_num)
  have f := mul_le_mul_of_nonneg_left ch r.shape0
  rcases one with i|i <;> norm_num [directCap,i] at w f ⊢ <;> linarith

def K : ℝ := 793/10^9
def L : ℝ := 58/10^9

theorem corrected {x H P X V : ℝ} (time : |x| ≤ H) (cap : Caps H P X V) :
    turnPhase x K L (145/100) (97/10) (envelope.rates d.fit.start.mass).shape (12/10)
      ≤ P := by
  have sh := (constants d).2.1
  have sq := pow_le_pow_left₀ (abs_nonneg _) time 2
  rw [sq_abs] at sq
  rw [turnPhase,div_le_iff₀ (by linarith)]
  unfold K L
  linarith [mul_le_mul sh time (abs_nonneg _) (by norm_num),cap.phase,
    mul_le_mul_of_nonneg_right sh cap.positive]

omit d in
theorem window {y : State} (band : Within shell y.p)
    (lo : shell.w.lo ≤ σ μ y) (hi : σ μ y ≤ shell.w.hi) :
    Support (97/10) (145/100) (omega μ y) := by
  have l := band.1
  have u := band.2
  simp only [shell,envelope] at l u lo hi
  have hp : 0 < length y.p := by linarith
  apply endpoints (l := 5919/10^5) (h := 9008/10^5)
  · norm_num [Support]
  · norm_num [Support]
  · rw [omega,le_div_iff₀ hp]; linarith
  · rw [omega,div_le_iff₀ hp]; linarith
  · norm_num

omit d in
theorem full_turn {a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} {k : ℤ}
    (dom : Domain μ (s a)) (h : Arc μ s f a b)
    (one : |(k:ℝ)| = 1 ∨ |(k:ℝ)| = 2) (eq : mean μ (s a)*(b-a) = k*(2*π))
    (perturb : ∀ t ∈ uIcc a b, length (f t) ≤ envelope.F)
    (motion : ∀ t ∈ uIcc a b, |mean μ (s t)-mean μ (s a)| ≤ K+L*|t-a|)
    : ∃ θ : ℝ → ℝ, (∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t) ∧
    |θ b-θ a-k*(2*π)| ≤ angle k ∧
    ∀ i, |(s b).p i-(s a).p i| * 149597870700 < km k*1000 ∧
    |(s b).v i-(s a).v i| * 149597870700/86400 < mps k := by
  let r := envelope.rates h.start.mass
  have time := (period dom one eq).2.le
  have cap := caps one
  have fit := dom.fit.sub (time.trans cap.horizon)
  have covers : ∀ t ∈ uIcc a b, r.Covers μ (s t) (f t) := h.envelope fit perturb
  have ok : ∀ t ∈ uIcc a b, Support (97/10) (145/100) (omega μ (s t)) := by
    intro t ht
    obtain ⟨lo,hi,e⟩ := h.elements fit perturb t ht
    exact window (dom.fit.radius (h t ht).bound lo hi e) lo hi
  obtain ⟨θ,rate⟩ := h.primitive
  obtain ⟨_,hi,rad,axis,ecc⟩ := scale dom
  obtain ⟨_,sh,len,vel,_⟩ := constants dom
  have init := h.phase covers rate
  rw [(nominal h.start eq).1] at init
  have coarse := init.trans (direct dom one time)
  have rough : |θ b-θ a-k*(2*π)| ≤ 3486/10^6 := coarse.trans (by
    unfold directCap; split <;> norm_num)
  have slope : 12/10*|θ b-θ a-k*(2*π)| ≤ |h.start.shape.clock (θ b-θ a)-k*(2*π)| := by
    apply le_trans _ (inverse_turn h.start.shape k (θ b-θ a))
    apply mul_le_mul_of_nonneg_right _ (abs_nonneg _)
    rw [← (match_clock h.start).2.1]
    linarith [mul_le_mul ecc rough (abs_nonneg _) (by norm_num)]
  have angle := (clock_turn h covers rate (by norm_num) (by norm_num) ok eq
    (by norm_num [K]) (by norm_num [L]) motion slope (by linarith)).trans (corrected dom time cap)
  have speed : length (s b).v ≤ 35/1000 := by
    obtain ⟨_,u,e⟩ := h.elements fit perturb b right_mem_uIcc
    have le := (relative_speed h.finish e.le envelope.v0 envelope.speed).trans
      (mul_le_mul_of_nonneg_left u envelope.v0)
    exact le.trans (by norm_num [shell,envelope])
  refine ⟨θ,rate,angle,?_⟩
  intro i
  have p := position_turn h covers rate (by norm_num) (by norm_num) ok angle i
  have v := velocity_turn h covers rate eq angle speed i
  constructor
  · have lenb := mul_le_mul len (show 145/100*|b-a| +97/10*Full.Mercury.angle k ≤
        145/100*(88*|(k:ℝ)|)+97/10*Full.Mercury.angle k by linarith)
        (by have := cap.positive; positivity) (by norm_num)
    linarith [cap.pos,mul_le_mul_of_nonneg_right axis cap.positive]
  · have z := mul_le_mul sh time (abs_nonneg _) (by norm_num)
    have y := mul_le_mul vel time (abs_nonneg _) (by norm_num)
    rw [le_div_iff₀ (by linarith : 0 < R μ (s a))] at v
    have lower : 12/10 ≤ R μ (s a) := by linarith
    linarith [mul_le_mul_of_nonneg_right lower (abs_nonneg ((s b).v i-(s a).v i)),cap.vel,
      mul_le_mul_of_nonneg_right hi cap.positive,mul_le_mul_of_nonneg_right ecc cap.positive]

omit d in
/-- Both signs and all perturbers. The sole epoch is the initial
    condition. There is no assumed post-epoch force envelope. -/
theorem system {a b : ℝ} {s : ℝ → Full.Id → State} {k : ℤ}
    (sys : System central masses s a b) (seed : s a = initial)
    (one : |(k:ℝ)| = 1 ∨ |(k:ℝ)| = 2)
    (turn : mean ((central:ℝ)+masses 0) (initial 0)*(b-a) = k*(2*π)) :
    879/10*|(k:ℝ)| < |b-a| ∧ |b-a| < 88*|(k:ℝ)| ∧
    ∃ θ : ℝ → ℝ, (∀ t ∈ uIcc a b, HasDerivAt θ (omega ((central:ℝ)+masses 0) (s t 0)) t) ∧
    |θ b-θ a-k*(2*π)| ≤ angle k ∧
    ∀ i, |(s b 0).p i-(s a 0).p i| * 149597870700 < km k*1000 ∧
      |(s b 0).v i-(s a 0).v i| * 149597870700/86400 < mps k := by
  have test : Test central masses (s a) Full.horizon rings distances := seed.symm ▸ certifiedTest
  have ring_eq := data.1
  have dom : Domain ((central:ℝ)+masses 0) (s a 0) := by
    have fit := test.fit 0
    rw [ring_eq] at fit
    norm_num [Full.horizon] at fit
    exact ⟨data.2.1,data.2.2.1,by rw [seed]; exact data.2.2.2,fit⟩
  have eq := turn
  rw [← seed] at eq
  have time := period dom one eq
  have size : |b-a| ≤ (Full.horizon:ℝ) := by norm_num [Full.horizon]; exact time.2.le.trans (caps one).horizon
  have arc := orbit sys test size 0
  refine ⟨time.1,time.2,full_turn dom arc one eq ?_ ?_⟩
  · have f := forces sys test size 0
    rw [ring_eq] at f
    exact f
  intro t ht
  have sub := uIcc_subset_uIcc_left ht
  have localArc : Arc ((central:ℝ)+masses 0) (fun u => s u 0)
      (fun u => forcing masses (s u) 0) a t := fun u hu => arc u (sub hu)
  have change := localArc.mean_shift
    (U := fun u => Revolution.energy masses (s u) 0)
    (S := envelope.hi) (B := 206/10^12) (W := 282/10^11)
    (fun u hu => by
      obtain ⟨z,der,bound⟩ := exchange sys test size 0 u (sub hu)
      exact ⟨z,der,bound.trans mercury_limits.2⟩)
    (fun u hu => by
      have l := (state sys test size (sub hu) 0).2.2
      rw [ring_eq] at l; exact l)
    (fun u hu => (oscillation sys test size 0 u (sub hu)).trans mercury_limits.1)
  apply change.trans
  have coeff := (constants dom).2.2.2.2
  apply (mul_le_mul_of_nonneg_right coeff (by positivity : 0 ≤ (282:ℝ)/10^11+206/10^12*|t-a|)).trans
  unfold K L
  linarith [abs_nonneg (t-a)]

#print axioms system

end Full.Mercury

namespace Full
open Principles Principles.Orbit Principles.Revolution Real
set_option maxHeartbeats 600000
set_option maxRecDepth 8192

-- No other nonzero nominal returns in the certified force window.
theorem frequencies : ∀ i, 176*(boxes i).hi^3 <
    (if i = 0 then 18 else 6)*(seeds i).gm := by decide +kernel

theorem returns {i : Full.Id} {t : ℝ} {k : ℤ} (nz : k ≠ 0) (size : |t| ≤ 176)
    (turn : mean ((central:ℝ)+masses i) (initial i)*t=k*(2*π)) :
    i = 0 ∧ (|(k:ℝ)| = 1 ∨ |(k:ℝ)| = 2) := by
  let μ : ℝ := (central:ℝ)+masses i
  let p := initial i
  have fit := certifiedTest.fit i
  have mass : 0 < μ := fit.start.mass
  have pos : 0 < σ μ p := positive fit.start
  have le : σ μ p ≤ (rings i).w.hi := by
    exact (le_add_of_nonneg_right
      (mul_nonneg (mul_nonneg (rings i).w.v0 (rings i).w.f0)
        (abs_nonneg _))).trans fit.room.upper
  have data := (Rat.cast_lt (K := ℝ)).mpr (frequencies i)
  push_cast at data
  have high : 176*(rings i).w.hi^3 < (if i = 0 then (18:ℝ) else 6)*μ := by
    rw [show μ = ((seeds i).gm:ℝ) by unfold μ; rw [masses,Full.mass,Rat.cast_sub,add_sub_cancel]]
    by_cases h : i = 0
    · rw [if_pos h] at data ⊢; push_cast at data; exact data
    · rw [if_neg h] at data ⊢; push_cast at data; exact data
  have eq := congrArg abs turn
  change |σ μ p^3/μ*t| = _ at eq
  rw [abs_mul,abs_of_pos (by positivity : 0 < σ μ p^3/μ),abs_mul,
    abs_of_pos (by positivity : 0 < 2*π),div_mul_eq_mul_div,div_eq_iff mass.ne'] at eq
  have h := mul_le_mul (pow_le_pow_left₀ pos.le le 3) size (abs_nonneg _) (by
    have := pos.trans_le le; positivity)
  have kt : |(k:ℝ)| * 6 < (if i = 0 then (18:ℝ) else 6) := by
    apply lt_of_mul_lt_mul_right _ mass.le
    have z := mul_le_mul_of_nonneg_right (mul_le_mul_of_nonneg_left
      (show (6:ℝ) ≤ 2*π by linarith [pi_gt_d2]) (abs_nonneg (k:ℝ))) mass.le
    linarith only [eq,h,high,z]
  have kp := abs_pos.mpr nz
  have kn : 1 ≤ |(k:ℝ)| := by
    have : 1 ≤ |k| := by omega
    exact_mod_cast this
  have body : i = 0 := by
    by_contra ne
    rw [if_neg ne] at kt
    linarith
  rw [if_pos body] at kt
  have small : |(k:ℝ)| < 3 := by linarith
  have small' : |k| < 3 := by exact_mod_cast small
  have res : |k| = 1 ∨ |k| = 2 := by omega
  exact ⟨body,by exact_mod_cast res⟩

#print axioms returns
end Full
