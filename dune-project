(lang dune 3.23)
(using melange 1.0)
(name celestine)
(generate_opam_files true)
(authors "Anonyfox <max@anonyfox.com>")
(maintainers "Anonyfox <max@anonyfox.com>")
(license MIT)
(source (github Anonyfox/celestine))
(homepage "https://anonyfox.github.io/celestine")
(bug_reports "https://github.com/Anonyfox/celestine/issues")
(documentation "https://anonyfox.github.io/celestine")
(package
 (name celestine)
 (synopsis "Astronomy and astrology engine: positions, houses, aspects, events and charts")
 (description "\| Celestine computes positions of the Sun, Moon, planets, Pluto, Chiron and the
              "\| main asteroids, house systems, aspects and patterns, stations, ingresses, lunar
              "\| phases, eclipses, rise and set, transits, progressions and complete charts.
              "\| The engine is derived from first principles (N-body dynamics and Earth rotation,
              "\| no fitted tables), its formulas are specified and proven in Lean 4, and every
              "\| position is checked against JPL Horizons. Native OCaml and JavaScript through
              "\| Melange; the same code is the npm package celestine.
 )
 (tags (astronomy astrology ephemeris melange))
 (depends
  (ocaml (>= 5.3))
  (melange (>= 6.0.0))
  (yojson (and :with-test (>= 2.0)))))
