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

(* Source: Simon et al. 1994, A&A 282:663 (mean lunar longitude L and mean node Ω, mean ecliptic
   and equinox of date; degrees and degrees per Julian century) and IAU 2006 (Capitaine et al. 2003)
   general precession in longitude p_A (arcsec per century) and J2000 obliquity ε0 (arcsec).
   Used only to orient the Moon's figure (Cassini state). *)
let moon_mean_longitude_j2000 = 218.3164477
let moon_mean_longitude_rate = 481267.88123421
let moon_node_j2000 = 125.0445479
let moon_node_rate = -1934.1362891
let precession_longitude_rate = 5028.796195
let obliquity_j2000 = 84381.406

(* Source: Williams et al. 2001 / lunar laser ranging, Cassini-state inclination of the lunar
   equator to the ecliptic. degrees. *)
let moon_equator_inclination = 1.5427

(* Source: DE440 header (ssd.jpl.nasa.gov/ftp/eph/planets/ascii/de440/header.440, sha256
   0f4636b663e6f00af9efa2b605ef23635489f56b23dd1a5e3821d3acc6ac3359; Park et al. 2021 §3.2–3.3).
   Earth's degree-2 Love numbers by band (zonal, diurnal, semidiurnal), orbital time lags (days)
   and rotational time lags (days); Earth J2 and the lunar figure as used by DE440. *)
let de440_k20 = 0.335
let de440_k21 = 0.277
let de440_k22 = 0.283
let de440_orbit_lag0 = 0.077
let de440_orbit_lag1 = -0.01
let de440_orbit_lag2 = -0.20982243826832672
let de440_rotation_lag1 = 0.011929122823877609
let de440_rotation_lag2 = -0.000742362752988307
let de440_earth_j2 = 0.00108262539
let de440_moon_j2 = 0.000203214360135
let de440_moon_c22 = 2.2380850528171017e-05

(* Source: DE440 header (as above): lunar degree-2 Love number K2M and its time lag TAUM (days). *)
let de440_moon_k2 = 0.02419
let de440_moon_tide_lag = 0.14519388258636395

(* Source: IERS Conventions 2010, Table 1.1: dynamical flattening of the Earth H = (C − A)/C,
   from VLBI precession (MHB2000). Used in the torque turning the spin axis. *)
let earth_dynamical_ellipticity = 3.273795e-3

(* Source: IERS Conventions 2010, eq. 5.21 / Table 5.? frame bias of the J2000 mean pole and mean
   equinox relative to the ICRF: ξ0, η0 (pole offsets) and dα0 (equinox offset), arcsec. *)
let frame_bias_xi0 = -0.0166170
let frame_bias_eta0 = -0.0068192
let frame_bias_dalpha0 = -0.01460
