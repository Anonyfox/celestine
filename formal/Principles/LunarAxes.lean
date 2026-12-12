import Principles.Optics

/-! Osculating lunar points. Construct with relative inertial states
    in AU and TDB days before rotating to the ecliptic of date. The
    physical μ includes both masses. No velocity of rotating axes is
    mistaken for orbital motion. -/
noncomputable section
namespace Principles.Lunar
open Optics DateFrame

def axis : Vec := ![0,0,1]
def node (h : Vec) := cross axis h
def momentum (s : State) := cross s.p s.v
def eccentricity (μ : ℝ) (s : State) := scaled (1/μ) (cross s.v (momentum s)) - unit s.p

theorem crossing (h : Vec) :
    node h 2 = 0 ∧ dot h (node h) = 0 ∧ (cross h (node h)) 2 = plan h h := by
  refine ⟨by simp [node,cross,axis,area],normal_right _ _,?_⟩
  simp [node,cross,axis,plan,area]

/-- At the node, the tangent h × node points north precisely when
    there is a nonzero projection of h into the ecliptic. -/
theorem ascending (h : Vec) :
    0 < (cross h (node h)) 2 ↔ 0 < plan (node h) (node h) := by
  rw [(crossing h).2.2]
  have e : plan (node h) (node h) = plan h h := by
    simp [plan,node,cross,axis]; ring
  rw [e]

theorem conic {μ : ℝ} (s : State) (mass : 0 < μ) (_pos : 0 < length s.p) :
    length s.p + dot (eccentricity μ s) s.p = length (momentum s)^2/μ := by
  have eq : dot (eccentricity μ s) s.p =
      (1/μ)*dot (cross s.v (momentum s)) s.p - (1/length s.p)*dot s.p s.p := by
    simp only [eccentricity,unit,scaled,Pi.sub_apply,dot,sub_mul,mul_assoc,
      Finset.sum_sub_distrib,Finset.mul_sum]
  rw [eq,dot_flip _ s.p,← turn_dot,← length_sq]
  unfold momentum
  rw [← length_sq]
  field_simp
  ring

/-- For an ellipse, the opposite eccentricity direction attains the
    radial upper bound. Circular orbits have no unique apside. -/
theorem apogee {μ : ℝ} (s : State) (mass : 0 < μ) (pos : 0 < length s.p)
    (bound : length (eccentricity μ s) < 1) :
    let e := eccentricity μ s
    let far := length (momentum s)^2/μ/(1-length e)
    length s.p ≤ far ∧
    (length s.p = far ↔ dot e s.p = -length e*length s.p) := by
  intro e far
  have p := sub_pos.mpr bound
  have eq := conic s mass pos
  unfold far e
  rw [le_div_iff₀ p,eq_div_iff p.ne']
  constructor
  · linarith [(abs_le.mp (cauchy (eccentricity μ s) s.p)).1]
  · constructor <;> intro <;> linarith

def plane (s : State) (a : Vec) : State :=
  ⟨momentum s,cross s.v s.v+cross s.p a⟩

def apsis (μ : ℝ) (s : State) (a : Vec) : State :=
  let h := plane s a
  ⟨scaled (-1) (eccentricity μ s),
    scaled (-1) (scaled (1/μ) (cross a h.p + cross s.v h.v) - unitRate s.p s.v)⟩

theorem constant {p : ℝ → Vec} {v : Vec} {t : ℝ}
    (h : Tangent p v t) (k : ℝ) :
    Tangent (fun u => scaled k (p u)) (scaled k v) t := fun i => (h i).const_mul k

theorem elements {s : ℝ → State} {a : ℝ → Vec} {t : ℝ} (μ : ℝ)
    (hp : tracks s t) (hv : Tangent (fun u => (s u).v) (a t) t) (pos : 0 < length (s t).p) :
    tracks (fun u => plane (s u) (a u)) t ∧ tracks (fun u => apsis μ (s u) (a u)) t := by
  have h := Tangent.exterior hp hv
  exact ⟨h,constant ((constant (hv.exterior h) (1/μ)).diff (unit_rate hp pos)) (-1)⟩

def north (s : State) : State := ⟨node s.p,node s.v⟩
def south (s : State) : State := ⟨-s.p,-s.v⟩

theorem nodes {h : ℝ → State} {t : ℝ} (dh : tracks h t) :
    tracks (fun s => north (h s)) t ∧ tracks (fun s => south (north (h s))) t := by
  have z : Tangent (fun _ => axis) 0 t := fun i => hasDerivAt_const _ _
  have n : tracks (fun s => north (h s)) t := by
    have d := z.exterior dh
    rw [show cross 0 (h t).p = 0 by simp [cross,area],zero_add] at d
    exact d
  exact ⟨n,fun i => (n i).neg⟩

theorem opposite (s : State) :
    longitudeRate (south s).p (south s).v = longitudeRate s.p s.v := by
  simp [longitudeRate,south,area,plan]

def meanRay (l : Law) (t : ℝ) := (aroundZ l).apply t ⟨![1,0,0],0⟩

theorem mean_motion (l : Law) (t : ℝ) :
    tracks (meanRay l) t ∧ longitudeRate (meanRay l t).p (meanRay l t).v = l.slope t := by
  have e : Tangent (fun _ => ![1,0,0]) 0 t := fun i => hasDerivAt_const _ _
  refine ⟨(aroundZ l).rate e,?_⟩
  have h := z_speed (l.atDay t) (l.slope t) ![1,0,0] 0 (by simp [plan])
  simpa [meanRay,Rotation.apply,aroundZ,longitudeRate,area] using h

end Principles.Lunar
