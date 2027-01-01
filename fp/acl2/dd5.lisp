; dd5.lisp
;
; Purpose: In double precision, fma_spec.sv gives what the integer model k-fma9 gives
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-spec-rtl")
(include-book "spec-cases")
(value-triple (acl2::tshell-ensure))
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-t_48_50_1
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(t 48 50 1) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-t_77_92_1
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(t 77 92 1) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-x_m55_m1_1
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(nil -55 -1 1) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-t_x_m110_2
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(t nil -110 2) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-t_30_50_2
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(t 30 50 2) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-t_96_108_2
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(t 96 108 2) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-d-x_51_56_2
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 106 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (dp)) (unbox b (dp)) (dp)) (fma-case '(nil 51 56 2) np nz a b c (dp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (dp)) (unbox b (dp)) (unbox c (dp)) p np nz md (dp))
             (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl))))
  :rule-classes nil)
