(* Source: inputs to the Earth-rotation (ΔT) physics of Spec.Time. Units in each comment.
   Every value is a published measurement or a stated assumption; none is chosen to match ΔT data. *)

(* Source: DE440 header, Park et al. 2021, AJ 161:105. km^3/s^2. *)
let gm_earth = 398600.435507
let gm_moon = 4902.800118
let gm_sun = 132712440041.279419

(* Source: Simon et al. 1994, A&A 282:663, lunar mean longitude rate. arcsec per Julian century. *)
let moon_mean_motion = 1732559343.73604

(* Source: Simon et al. 1994, mean lunar orbital eccentricity. *)
let moon_eccentricity = 0.0549

(* Source: Williams & Boggs 2016, Celest. Mech. Dyn. Astr. 126:89, tidal acceleration of the
   lunar mean longitude from lunar laser ranging. arcsec per century^2. *)
let moon_tidal_ndot = -25.82

(* Source: IERS Conventions 2010, sidereal year. days. *)
let sidereal_year = 365.256363004

(* Source: Yoder 1995, AGU Reference Shelf 1, polar moment factor C/(M a_e^2). *)
let earth_polar_moment = 0.3307

(* Source: IERS Conventions 2010, equatorial radius. km. *)
let earth_radius = 6378.1366

(* Source: IERS Conventions 2010, nominal mean angular velocity. rad/s. *)
let earth_spin = 7.292115e-5

(* Source: Cheng, Ries & Tapley 2013, JGR Solid Earth 118:740, secular J2 rate from satellite
   laser ranging (glacial isostatic adjustment). per year; uncertainty about 0.3e-11. *)
let j2_rate = -2.7e-11

(* Source: Morrison & Stephenson 2004, J. Hist. Astron. 35:327: epoch at which the mean solar
   day equalled 86400 SI seconds (the ephemeris second's calibration era). Julian year. *)
let mean_day_epoch = 1820.0

(* Source: assumption (REWRITE.md D3): e-folding time of decade-scale core-mantle fluctuations of
   the residual rotation rate, used only outside the measured record. years. Candidate for
   derivation from the record's autocorrelation. *)
let residual_relaxation = 30.0

(* Source: assumption: equal tidal lag for solar and lunar tides (solar torque ∝ field²). *)
let equal_tidal_lag = true

(* Source: IERS Conventions 2010, Table 1.1: Earth's dynamical form factor J2 (zero-tide). *)
let earth_j2 = 1.0826359e-3

(* Source: LP150Q lunar gravity field with permanent tide, unnormalized, JPL D-32296 (Williams
   et al. 2005), as used for the Moon's figure (Spec.Dynamics.Figure.locked). Reference radius km. *)
let moon_j2 = 2.033542482111609e-4
let moon_c22 = 2.240509900845084e-5
let moon_radius = 1738.0
