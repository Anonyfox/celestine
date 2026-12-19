(** The four angles of a chart and seven house systems. Spec: [Spec.Houses]
    (formal/Spec/Houses.lean).

    Pure spherical geometry in degrees. Inputs: local sidereal time [lst] (the right ascension
    of the meridian, RAMC), obliquity of the ecliptic [obliquity], geographic latitude
    [latitude] (north positive, in [[-90, 90]]), and for the cusp systems the ascendant and
    midheaven as ecliptic longitudes. Every returned longitude is in [\[0, 360)]. Pair mean
    sidereal time with mean obliquity, or apparent sidereal time with true obliquity (see
    {!Frames}). *)

(** {1 Types} *)

type angles = { ascendant : float; midheaven : float; descendant : float; imumCoeli : float }
(** The four angles as ecliptic longitudes, degrees in [\[0, 360)]. [descendant] is
    [ascendant + 180°], [imumCoeli] is [midheaven + 180°]. *)

type cusps = { cusps : float array }
(** Twelve house cusps: [cusps.(0)] is the cusp of house 1, … [cusps.(11)] of house 12; ecliptic
    longitudes in degrees, [\[0, 360)]. *)

(** {1 Angles} *)

val midheaven : float -> float -> float
(** [midheaven lst obliquity] is the MC: the ecliptic longitude culminating on the meridian. *)

val ascendant : float -> float -> float -> float
(** [ascendant lst obliquity latitude] is the ASC. Outside the polar circles it is the rising
    point of the ecliptic; inside them it is the side given by the sign of
    [cos ε + tan φ sin ε sin lst], the setting point when negative (the convention of ERFA's
    [pole × zenith]). Undefined (not finite) at [|latitude| = 90]. *)

val angles : float -> float -> float -> angles
(** [angles lst obliquity latitude] is ASC, MC and their opposites in one call, with the same
    conventions as {!val-ascendant} and {!val-midheaven}. *)

(** {1 House systems} *)

val equal : float -> cusps
(** [equal ascendant]: cusp [i] is [ascendant + 30° i]. *)

val whole_sign : float -> cusps
(** [whole_sign ascendant]: cusp 1 is the start of the ascendant's sign, then every 30°. *)

val porphyry : float -> float -> cusps
(** [porphyry ascendant midheaven]: each quadrant between the angles split into three equal
    arcs. *)

val regiomontanus : float -> float -> float -> float -> cusps
(** [regiomontanus ascendant midheaven latitude obliquity]: the celestial equator divided into
    30° arcs from the meridian, projected onto the ecliptic by great circles through the north
    and south points of the horizon. *)

val campanus : float -> float -> float -> float -> cusps
(** [campanus ascendant midheaven latitude obliquity]: the prime vertical divided into 30° arcs,
    projected onto the ecliptic by great circles through the north and south points of the
    horizon. *)

val koch : float -> float -> float -> float -> cusps
(** [koch ascendant midheaven latitude obliquity]: Koch (birthplace) houses. Undefined inside
    the polar circles ([|latitude| >= 90 - obliquity]), where the result is {!porphyry}. *)

val placidus : float -> float -> float -> float -> cusps
(** [placidus ascendant midheaven latitude obliquity]: Placidus houses, trisecting the diurnal
    and nocturnal semi-arcs. Undefined inside the polar circles
    ([|latitude| >= 90 - obliquity]), where the result is {!porphyry}. *)

(**/**)

val polar : float -> float -> bool
val placidus_solve : float -> float -> bool -> float -> bool -> float
