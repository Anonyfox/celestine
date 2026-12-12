import RevolutionData
import Principles.Exchange

/-! Interpret the finite rational checks over the reals. -/
noncomputable section
namespace Full
open Principles Principles.Orbit Principles.Revolution Set
set_option maxHeartbeats 600000
set_option maxRecDepth 8192

def band (b : Box) (h : valid b) : Band :=
  ⟨⟨b.f,b.e,b.v,b.lo,b.hi,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.2.2.2.1,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.2.2.2.2.2.1,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.2.2.2.2.1,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.2.2.2.2.2.2,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.2.1,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.2.2.1⟩,b.l,b.r,by
    simp only [valid,decide_eq_true_eq] at h; exact_mod_cast h.1⟩

theorem certified (p : Seed) (b : Box) (hv : valid b) (ok : eligible p b) :
    Fits (band b hv) p.gm Full.horizon p.state := by
  simp only [eligible,Bool.and_eq_true,decide_eq_true_eq] at ok
  obtain ⟨check,hp,left,right,bot,top⟩ := ok
  obtain ⟨h,small⟩ := check_sound _ _ check
  have l := (Rat.cast_le (K := ℝ)).mpr left
  have r := (Rat.cast_le (K := ℝ)).mpr right
  push_cast at l r
  rw [scalar_correct,scalar_correct] at l r
  let s := p.state
  let μ : ℝ := p.gm
  have pos : 0 < length s.p := h.separated
  have eq : (σ μ s^2+dot s.v s.v)*length s.p = 2*μ := by
    rw [Orbit.energy h,sub_add_cancel,div_mul_cancel₀ _ pos.ne']
  have v0 : 0 ≤ dot s.v s.v := (length_sq s.v) ▸ sq_nonneg _
  have x : ((speedLow b:ℝ)^2+dot s.v s.v)^2*dot s.p s.p ≤ (2*μ)^2 := l
  have y : (2*μ)^2 ≤ ((speedHigh b:ℝ)^2+dot s.v s.v)^2*dot s.p s.p := r
  rw [← length_sq s.p,← mul_pow,← eq] at x y
  have i := (sq_le_sq₀ (by positivity) (by positivity)).mp x
  have j := (sq_le_sq₀ (by positivity) (by positivity)).mp y
  have low : (speedLow b:ℝ) ≤ σ μ s := by nlinarith [positive h,le_of_mul_le_mul_right i pos]
  have high : σ μ s ≤ (speedHigh b:ℝ) := by
    have pos' : 0 < (speedHigh b:ℝ) := by exact_mod_cast hp
    nlinarith [le_of_mul_le_mul_right j pos]
  have e : h.shape.e ≤ (ecc b:ℝ) := small
  unfold speedLow at low
  unfold speedHigh at high
  unfold ecc at e
  push_cast at low high e
  refine ⟨h,?_,?_,?_⟩
  · have hn : (0:ℝ) ≤ (Full.horizon:ℝ) := by norm_num [Full.horizon]
    constructor <;> simp only [band,Envelope.U,abs_of_nonneg hn] <;> linarith
  · simp only [band]; exact_mod_cast bot
  · simp only [band]; exact_mod_cast top

theorem floor_sound {p : Seed} {x : Box} (hx : valid x) (ok : floorOK p x) :
    Floor p.gm Full.horizon (band x hx) p.state (low x) := by
  simp only [floorOK,decide_eq_true_eq] at ok
  refine ⟨by exact_mod_cast ok.1,?_⟩
  rcases ok.2 with h|h
  · left; simp only [band]; exact_mod_cast h
  right
  have g := (Rat.cast_le (K := ℝ)).mpr h
  unfold base at g
  push_cast at g
  rw [scalar_correct,scalar_correct] at g
  exact g

theorem radial_sound {p : Vec} {r k a d z t : ℚ} (eq : (r:ℝ) = length p^2)
    (pos : 0 < length p) (ok : radial r k a d z t) :
    Gap t k a d p z := by
  simp only [radial,decide_eq_true_eq] at ok
  obtain ⟨h,lt,sq⟩ := ok
  have g := (Rat.cast_lt (K := ℝ)).mpr lt
  have l := (Rat.cast_lt (K := ℝ)).mpr sq
  push_cast at g l
  rw [eq] at g l
  rw [← mul_pow] at l
  have w := (abs_lt_of_sq_lt_sq' l g.le).2
  refine ⟨by exact_mod_cast h,?_⟩
  field_simp
  linarith

theorem late_sound {p q : Seed} {x y : Box} {s d : ℚ} {t : ℝ} (hx : valid x) (hy : valid y)
    (ok : late p q x y s d) (lo : (early:ℝ) ≤ |t|) (hi : |t| ≤ (Full.horizon:ℝ))
    (direction : (s:ℝ)*|t| = t) :
    beyond p.gm q.gm d t (band x hx) (band y hy) (low y) p.state q.state := by
  simp only [late,decide_eq_true_eq] at ok
  have a := (Rat.cast_lt (K := ℝ)).mpr ok.1
  have b := (Rat.cast_lt (K := ℝ)).mpr ok.2
  unfold base high at a b
  push_cast at a b
  simp only [scalar_correct] at a b
  have g := tail_sound (t := |t|) ⟨a,b⟩ (abs_nonneg _) lo hi
  rw [mul_assoc _ (s:ℝ),direction,sq_abs] at g
  simp only [beyond,quadraticRadius,top,bottom,band,Seed.state]
  linarith

theorem pair (p q : Seed) (x y : Box) (hx : valid x) (hy : valid y)
    (fx : floorOK p x) (fy : floorOK q y) (ok : pass p q x y) :
    Separation central ((p.gm-central:ℚ):ℝ) ((q.gm-central:ℚ):ℝ) Full.horizon (gap x y)
      (band x hx) (band y hy) p.state q.state := by
  simp only [pass,Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq] at ok
  have dp : 0 < (gap x y:ℝ) := by exact_mod_cast ok.1
  refine ⟨dp,?_⟩
  rcases ok.2 with (l|r)|test
  · left; simp only [band]; exact_mod_cast l
  · right; left; simp only [band]; exact_mod_cast r
  have nd : (scalar (p.p-q.p) (p.p-q.p):ℝ) = length (p.state.p-q.state.p)^2 := by
    rw [length_sq,scalar_correct]; simp only [Pi.sub_apply,Rat.cast_sub]; rfl
  let j := scalar (p.p-q.p) (p.v-q.v)
  have jd : (j:ℝ) = dot (p.state.p-q.state.p) (p.state.v-q.state.v) := by
    unfold j; rw [scalar_correct]; simp only [Pi.sub_apply,Rat.cast_sub]; rfl
  simp only [route,Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq] at test
  have start : (gap x y:ℝ) < length (p.state.p-q.state.p) := by
    have e := (Rat.cast_lt (K := ℝ)).mpr test.1
    push_cast at e; rw [nd] at e
    exact (sq_lt_sq₀ dp.le (Real.sqrt_nonneg _)).mp e
  have pos := dp.trans start
  right; right
  refine ⟨⟨low x,low y,?_,?_,start,?_⟩⟩
  · rw [Rat.cast_sub,add_sub_cancel]; exact floor_sound hx fx
  · rw [Rat.cast_sub,add_sub_cancel]; exact floor_sound hy fy
  intro t ht
  rw [← jd,Rat.cast_sub,Rat.cast_sub,add_sub_cancel,add_sub_cancel]
  have pay : -|(j:ℝ)| * |t| ≤ (j:ℝ)*t := by rw [neg_mul,← abs_mul]; exact neg_abs_le _
  simp only [Band.extra,band]
  rcases test.2 with all|⟨⟨first,out⟩,last⟩
  · left; refine ⟨_,_,ht,pay,?_⟩
    have e := radial_sound nd pos all
    unfold Full.extra at e; push_cast at e; exact e
  by_cases soon : |t| ≤ (early:ℝ)
  · left; refine ⟨_,_,soon,pay,?_⟩
    have e := radial_sound nd pos first
    unfold Full.extra at e; push_cast at e; exact e
  by_cases away : 0 ≤ (j:ℝ)*t
  · left; refine ⟨_,0,ht,by simpa using away,?_⟩
    have e := radial_sound nd pos out
    unfold Full.extra at e; push_cast at e; exact e
  have signed : (((if j ≤ 0 then 1 else -1):ℚ):ℝ)*|t| = t := by
    split
    next hj =>
      have neg : (j:ℝ) ≤ 0 := by exact_mod_cast hj
      have tp : 0 ≤ t := by
        by_contra! h; exact away (mul_nonneg_of_nonpos_of_nonpos neg h.le)
      simp [abs_of_nonneg tp]
    next hj =>
      have plus : 0 ≤ (j:ℝ) := by exact_mod_cast (not_le.mp hj).le
      have tn : t ≤ 0 := by
        by_contra! h; exact away (mul_nonneg plus h.le)
      simp [abs_of_nonpos tn]
  right
  exact last.imp (fun a => late_sound hx hy a (not_le.mp soon).le ht signed)
    (fun a => late_sound hy hx a (not_le.mp soon).le ht signed)

theorem row (i : Full.Id) : 0 ≤ mass i ∧ valid (boxes i) ∧ eligible (seeds i) (boxes i) := by
  simpa only [bodyOK,Bool.and_eq_true,decide_eq_true_eq,and_assoc] using bodies i

def rings (i : Full.Id) := band (boxes i) (row i).2.1
def distances (i j : Full.Id) : ℝ := gap (boxes i) (boxes j)
def masses (i : Full.Id) : ℝ := mass i
def initial (i : Full.Id) := (seeds i).state

theorem certifiedTest : Test central masses initial Full.horizon rings distances := by
  constructor
  · intro i
    rw [masses,mass,Rat.cast_sub,add_sub_cancel]
    exact certified _ _ _ (row i).2.2
  · intro i j dif
    have h := pairs i j
    simp only [pairOK,Bool.or_eq_true,decide_eq_true_eq,Ne.symm dif,false_or] at h
    exact pair _ _ _ _ _ _ (floors i) (floors j) h
  · intro i
    have h := (Rat.cast_le (K := ℝ)).mpr (of_decide_eq_true (totals i))
    unfold budget charge at h
    push_cast at h
    exact h

theorem mercury_limits : Revolution.spread masses rings distances 0 ≤ 282/10^11 ∧
    movement masses rings distances 0 ≤ 206/10^12 := by
  have l := (Rat.cast_le (K := ℝ)).mpr mercury_swing
  have r := (Rat.cast_le (K := ℝ)).mpr mercury_motion
  unfold Full.spread Full.swing at l
  unfold motion Full.variation charge at r
  push_cast at l r
  exact ⟨l,r⟩
end Full
