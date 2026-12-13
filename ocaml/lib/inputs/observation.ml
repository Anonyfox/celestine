(* Source: constants of the observation layer (Spec.Observe). Every value is a published
   definition or measurement; units in each comment. *)

(* Source: WGS84 reference ellipsoid, NGA.STND.0036 (2014): semi-major axis (m) and inverse
   flattening. *)
let wgs84_a_m = 6378137.0
let wgs84_inverse_flattening = 298.257223563

(* Source: IERS Conventions (2010), Table 1.1: nominal mean angular velocity of the Earth (rad/s). *)
let earth_rotation_rad_s = 7.292115e-5

(* Source: IAU 2012 Resolution B2: astronomical unit (m), exact. *)
let au_m = 149597870700.0

(* Source: IAU 2015 Resolution B3 nominal solar radius (km); IAU WGCCRE 2015 (Archinal et al.
   2018, Celest. Mech. Dyn. Astr. 130:22) mean radii of the Moon and Pluto and equatorial radii of
   the planets (km). *)
let radius_sun_km = 695700.0
let radius_moon_km = 1737.4
let radius_mercury_km = 2440.53
let radius_venus_km = 6051.8
let radius_mars_km = 3396.19
let radius_jupiter_km = 71492.0
let radius_saturn_km = 60268.0
let radius_uranus_km = 25559.0
let radius_neptune_km = 24764.0
let radius_pluto_km = 1188.3

