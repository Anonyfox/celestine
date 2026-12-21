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
              "\| position is checked against JPL Horizons. The same code, compiled to JavaScript
              "\| with Melange, is the npm package celestine.
 )
 (tags (astronomy astrology ephemeris))
 (depends
  (ocaml (>= 5.3))
  (yojson (and :with-test (>= 2.0)))))

; The JavaScript build (ocaml/js): the engine's sources compiled by Melange, bundled by npm into the
; npm package celestine. Never published to opam; a package of its own so celestine needs no Melange.
(package
 (name celestine-js)
 (synopsis "Melange build of celestine for the npm package (not published to opam)")
 (depends
  (ocaml (>= 5.3))
  (melange (>= 6.0.0))))
