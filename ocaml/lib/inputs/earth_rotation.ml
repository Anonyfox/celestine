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

(* Source: assumption (Fox, 2026-12-12; ocaml/docs/time.md): e-folding time of decade-scale core-mantle fluctuations of
   the residual rotation rate, used only outside the measured record. years. Candidate for
   derivation from the record's autocorrelation. *)
let residual_relaxation = 30.0

(* Source: LP150Q lunar gravity field with permanent tide, unnormalized, JPL D-32296 (Williams
   et al. 2005), as used for the Moon's figure (Spec.Dynamics.Figure.locked). Reference radius km. *)
let moon_j2 = 2.033542482111609e-4
let moon_c22 = 2.240509900845084e-5
let moon_radius = 1738.0

(* Source: IAU 2006 (Capitaine et al. 2003): the J2000 obliquity ε0 (arcsec), orienting the Moon's
   figure in the oracle (Cassini state). *)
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

(* Source: DE440 header (as above): the Sun's J2 (J2SUN) and its reference radius (ASUN, km). *)
let de440_sun_j2 = 2.1961391516529825e-07
let de440_sun_radius_km = 696000.0

(* Source: IAU WGCCRE 2015 (Archinal et al. 2018, Celest. Mech. Dyn. Astr. 130:22): the Sun's north
   pole in the ICRF, right ascension and declination (degrees). *)
let sun_pole_ra = 286.13
let sun_pole_dec = 63.87

(* Source: DE440 header (as above): lunar degree-2 Love number K2M and its time lag TAUM (days). *)
let de440_moon_k2 = 0.02419
let de440_moon_tide_lag = 0.14519388258636395

(* Source: IERS Conventions 2010, Table 1.1: dynamical flattening of the Earth H = (C − A)/C,
   from VLBI precession (MHB2000). Used in the torque turning the spin axis. *)
let earth_dynamical_ellipticity = 3.273795e-3

(* Source: IERS Conventions 2010, eq. 5.21: frame bias of the J2000 mean pole relative to the ICRF,
   pole offsets ξ0, η0 (arcsec). *)
let frame_bias_xi0 = -0.0166170
let frame_bias_eta0 = -0.0068192

(* Source: Mathews, Herring & Buffett 2002, JGR 107(B4) 2068, doi:10.1029/2001JB000390 ("MHB2000",
   the non-rigid Earth model behind IAU 2000A; IERS Conventions 2010 §5.6.1). The whole Earth's
   dynamical ellipticity e = (C − A)/A estimated from VLBI nutation and precession (abstract and
   Table 2; uncertainty 12 in the last digit). Its H = e/(1 + e) is the H above. *)
let mhb_ellipticity = 0.0032845479

(* Source: as above, Table 6 ("Parameters for Use in New Resonance Formula"), the coefficients of
   the transfer function eq. (42) from rigid to non-rigid nutation amplitudes,
     T(σ) = (e_R − σ)/(e_R + 1) N₀ [1 + (1 + σ)(Q₀ + Σ_α Q_α/(σ − s_α))],
   σ in cycles per sidereal day in the terrestrial frame. Resonances α = 1..4: Chandler wobble,
   retrograde free core nutation, prograde free core nutation, inner-core wobble. Complex values as
   (real, imaginary). The table's N₀ = 1 + 1.224e-5 refers to the rigid series REN-2000; N₀ =
   H_d/H_dR (eq. 15) is recomputed for the rigid Earth actually integrated. *)
let mhb_s = [| (3.11279e-3, 3.76098e-4); (-1.0 -. 2.31811e-3, 2.50607e-5);
               (-1.0 +. 9.73555e-4, 7.78663e-4); (4.1324e-4, 9.28220e-8) |]
let mhb_q0 = (-1.65291e-1, 3.18995e-2)
let mhb_q = [| (-9.48081e-1, 6.78857e-2); (4.89324e-2, 1.61700e-3);
               (2.96114e-4, -9.56740e-5); (-1.10856e-5, -1.22654e-6) |]
