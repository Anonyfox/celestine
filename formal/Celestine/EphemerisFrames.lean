import Celestine.HarmonicSeries

namespace Celestine.EphemerisFrames
open DeltaT.FloatAudit

/-- Spherical-to-Cartesian conversion preserves squared distance,
    including at a pole and for zero radius. Angles are in radians. -/
theorem spherical_norm (r lon lat : ℝ) :
    (r*Real.cos lat*Real.cos lon)^2 + (r*Real.cos lat*Real.sin lon)^2 +
    (r*Real.sin lat)^2 = r^2 := by
  linear_combination r^2 * (Real.cos lat)^2 * Real.sin_sq_add_cos_sq lon +
    r^2 * Real.sin_sq_add_cos_sq lat

/-- Obliquity rotates the y,z plane without changing the physical range. -/
theorem obliquity_norm (x y z e : ℝ) :
    x^2+(y*Real.cos e-z*Real.sin e)^2+(y*Real.sin e+z*Real.cos e)^2 =
    x^2+y^2+z^2 := by
  linear_combination (y^2+z^2)*Real.sin_sq_add_cos_sq e

/-- Component errors for the actual three multiplication chains. The four
    trig values have explicit error contracts, so this applies to either
    a proved kernel or a host trig function with a supplied bound. -/
theorem components (r lon lat cl sl cb sb xy x y z : ℝ) (radius : |r| ≤ 100)
    (hl : |cl-Real.cos lon| ≤ 35/10^16) (hs : |sl-Real.sin lon| ≤ 35/10^16)
    (hb : |cb-Real.cos lat| ≤ 35/10^16) (ht : |sb-Real.sin lat| ≤ 35/10^16)
    (hxy : Rounded (r*cb) xy) (hx : Rounded (xy*cl) x)
    (hy : Rounded (xy*sl) y) (hz : Rounded (r*sb) z) :
    |x-r*Real.cos lat*Real.cos lon| ≤ 8/10^13 ∧
    |y-r*Real.cos lat*Real.sin lon| ≤ 8/10^13 ∧
    |z-r*Real.sin lat| ≤ 4/10^13 := by
  let t : Box := ⟨1,35/10^16⟩
  let b : Box := ⟨100,0⟩
  have rad : Fits b r r := ⟨by simpa [b] using radius,by simp [b]⟩
  have fit (v w : ℝ) (m : |v| ≤ 1) (e : |w-v| ≤ 35/10^16) : Fits t v w :=
    ⟨by simpa [t] using m,by simpa [t] using e⟩
  have flat := fits_mul rad (fit _ _ (Real.abs_cos_le_one _) hb) hxy
  have X := (fits_mul flat (fit _ _ (Real.abs_cos_le_one _) hl) hx).2
  have Y := (fits_mul flat (fit _ _ (Real.abs_sin_le_one _) hs) hy).2
  have Z := (fits_mul rad (fit _ _ (Real.abs_sin_le_one _) ht) hz).2
  norm_num [b,t,mul,extent,noise,u,tiny] at X Y Z ⊢
  exact ⟨by linarith, by linarith, by linarith⟩

/-- Roundoff in either component of a planar rotation. The y and z inputs
    may already carry error from spherical conversion. The sign of either
    term is absorbed in its signed coefficient. Fused operations can use
    the exact intermediate product. -/
theorem rotation_component (y z Y Z c s C S a b out : ℝ)
    (hy : |Y| ≤ 100) (hz : |Z| ≤ 100)
    (ey : |y-Y| ≤ 8/10^13) (ez : |z-Z| ≤ 8/10^13)
    (hc : |C| ≤ 1) (hs : |S| ≤ 1)
    (ec : |c-C| ≤ 35/10^16) (es : |s-S| ≤ 35/10^16)
    (pa : Rounded (y*c) a) (pb : Rounded (z*s) b) (sum : Rounded (a+b) out) :
    |out-(Y*C+Z*S)| ≤ 24/10^13 := by
  let axis : Box := ⟨100,8/10^13⟩
  let angle : Box := ⟨1,35/10^16⟩
  have ya : Fits axis Y y := ⟨by simpa [axis] using hy, by simpa [axis] using ey⟩
  have za : Fits axis Z z := ⟨by simpa [axis] using hz, by simpa [axis] using ez⟩
  have ca : Fits angle C c := ⟨by simpa [angle] using hc, by simpa [angle] using ec⟩
  have sa : Fits angle S s := ⟨by simpa [angle] using hs, by simpa [angle] using es⟩
  have h := (fits_add (fits_mul ya ca pa) (fits_mul za sa pb) sum).2
  norm_num [axis,angle,add,mul,extent,noise,u,tiny] at h ⊢
  linarith

end Celestine.EphemerisFrames
