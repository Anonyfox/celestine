import Principles.Longitude

/-! Exact synthetic checks in normalized units. There are no measured
    positions here. Run with lake env lean -DwarningAsError=true EphemerisExamples.lean. -/
noncomputable section
namespace BoundaryCases
open Principles Direction Optics Real Set
open scoped NNReal

theorem third (a b c : ℝ) : ![a,b,c] 2 = c := rfl
def axis (x : ℝ) : Vec := ![x,0,0]
theorem axis_length (x : ℝ) : length (axis x) = |x| := by
  simp [axis,length,dot,Fin.sum_univ_three,← sq,sqrt_sq_eq_abs]

/-- At reception the body is 2 units away, receding at 1 per day.
    Light travels at 3. The exact delay is 2/(3+1). -/
def target (t : ℝ) : State := ⟨axis (2+t),axis 1⟩
def observer (_ : ℝ) : State := ⟨0,0⟩
def window : Reception.Segment target 3 where
  a := -2
  b := 1
  order := by norm_num
  k := 1/3
  slow := by norm_num
  positive := by norm_num
  motion t _ := by
    intro i
    fin_cases i
    · exact (hasDerivAt_id' t).const_add 2
    · exact hasDerivAt_const _ _
    · exact hasDerivAt_const _ _
  bound t _ := by norm_num [target,axis_length]

theorem ready : window.ready observer 0 := by
  norm_num [Reception.Segment.ready,window,observer,target,axis_length,Set.mem_Ioo]

theorem exact_delay : (window.light observer).delay 0 = 1/2 := by
  symm
  apply window.unique ready
  · norm_num [window,mem_Icc]
  · norm_num [target,observer,axis_length]

example : (window.light observer).lagRate 0 = 1/4 := by
  rw [Light.lagRate,Light.line,Light.emission,Light.ray,exact_delay]
  have e : window.clip (0-1/2) = 0-1/2 :=
    window.unchanged (by norm_num [window,mem_Icc])
  simp only [Reception.Segment.light,e,target,observer,sub_zero,axis_length]
  simp [dot,axis,Fin.sum_univ_three,third]
  norm_num

/-- A reversal precisely on the longitude cut. -/
def station (t : ℝ) : State := ⟨![1,t^2,0],![0,2*t,0]⟩
theorem tracks_station (t : ℝ) : tracks station t := by
  intro i
  fin_cases i
  · exact hasDerivAt_const _ _
  · simpa [station] using (hasDerivAt_id' t).pow 2
  · exact hasDerivAt_const _ _

example (t : ℝ) : (Direction.read (station t) 1 true).retrograde = true ↔ t < 0 := by
  rw [stationary]
  simp [station,plan,area]
  rw [and_iff_left (by positivity : 0 < 1+t^2*t^2)]
  constructor <;> intro <;> linarith

example : HasDerivAt (fun t => lift (station 0).p (station t).p) 0 0 := by
  have h : 0 < plan (station 0).p (station 0).p := by norm_num [station,plan]
  have d := (angular _ _ _ h (tracks_station 0)).const_add (longitude (station 0).p)
  have z : longitudeRate (station 0).p (station 0).v = 0 := by norm_num [longitudeRate,area,station]
  rw [z] at d
  exact d

/-- An exactly circular equatorial orbit has neither distinguished
    apside nor ascending direction. -/
example :
    let q : State := ⟨axis 1,![0,1,0]⟩
    Lunar.node (Lunar.momentum q) = 0 ∧ Lunar.eccentricity 1 q = 0 := by
  intro q
  constructor <;> funext i <;> fin_cases i <;>
    simp [Lunar.node,Lunar.axis,Lunar.eccentricity,Lunar.momentum,unit,scaled,
      q,axis,area,cross,length,dot,Fin.sum_univ_three]

/-- Phase convention at the two syzygies. -/
theorem syzygies :
    (Phenomena.phase (axis 1) (axis 2)).illumination = 0 ∧
    (Phenomena.phase (axis 1) (axis (-2))).illumination = 1 := by
  have collinear (x : ℝ) : cross (-axis 1) (axis x-axis 1) = 0 := by
    funext j; fin_cases j <;> simp [cross,area,axis]
  have d (x : ℝ) : dot (-axis 1) (axis x-axis 1) = 1-x := by
    simp [dot,axis,Fin.sum_univ_three]
  have zero : length 0 = 0 := by simp [length,dot]
  have a : angle 0 (1-2) = π := Complex.arg_ofReal_of_neg (by norm_num : (1:ℝ)-2 < 0)
  have b : angle 0 (1- -2) = 0 := Complex.arg_ofReal_of_nonneg (by norm_num : (0:ℝ) ≤ 1- -2)
  simp only [Phenomena.phase,Direction.separation,collinear,d,zero,a,b]
  norm_num

end BoundaryCases
