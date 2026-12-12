open Vsop
open Angular_geometry
open Observation

let correction c x = Chebyshev.series c x 0 (Array.length c - 1)

let heliocentric jd =
  let t = Time.to_julian_centuries jd in
  let j = (34.35 +. (3034.9057 *. t)) *. radians
  and s = (50.08 +. (1222.1138 *. t)) *. radians
  and p = (238.96 +. (144.96 *. t)) *. radians in
  let lon = ref 0. and lat = ref 0. and r = ref 0. in
  for i_term = 0 to Array.length Pluto_terms.pluto - 1 do
    let i, k, n, ls, lc, bs, bc, rs, rc = Array.unsafe_get Pluto_terms.pluto i_term in
    let a = (i *. j) +. (k *. s) +. (n *. p) in
    let x, y = Harmonics.sin_cos a in
    lon := !lon +. ((ls *. x) +. (lc *. y));
    lat := !lat +. ((bs *. x) +. (bc *. y));
    r := !r +. ((rs *. x) +. (rc *. y))
  done;
  (* Independent, tapered residuals outside the original 1885–2099 interval.
     Zero slopes at the joins keep both longitude and its velocity continuous. *)
  let correct mid half left right l b radius =
    let x = (jd -. mid) /. half in
    let w = min 1. (min ((jd -. (mid -. half)) /. left) ((mid +. half -. jd) /. right)) in
    let w = w *. w *. (3. -. (2. *. w)) in
    let angle = w *. (5000. /. 3600.) in
    lon := !lon +. (angle *. correction l x);
    lat := !lat +. (angle *. correction b x);
    r := !r +. (w *. 10. *. correction radius x)
  in
  if jd > 2376674. && jd < 2409542. then
    correct 2393110. 16436. 1826.25 365.25 Pluto_history.longitude Pluto_history.latitude
      Pluto_history.radius
  else if jd > 2488069. && jd < 2526421. then
    correct 2507245. 19176. 365.25 1826.25 Pluto_future.longitude Pluto_future.latitude
      Pluto_future.radius;
  (* Generated secular elements. *)
  {
    lon = (238.957866 +. (144.9594066 *. t) +. (!lon /. 1e6)) *. radians;
    lat = (-3.908224 +. (!lat /. 1e6)) *. radians;
    r = 40.7242889 +. (!r /. 1e7);
  }
  (* End secular elements. *)

let position epoch =
  observed
    (fun[@u] s ->
      let earth = cartesian s.earth in
      let days = s.jd -. 2451545. in
      let m = (14.89 +. (0.003969 *. days)) *. radians in
      let delay =
        light_days_per_au *. (39.48 *. (1. -. (0.2488 *. cos (m +. (0.2488 *. sin m)))))
      in
      let target = Precession.of_j2000 s.centuries (heliocentric (s.jd -. delay)) in
      apparent_relative s earth target)
    epoch
