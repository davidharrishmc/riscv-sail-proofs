; ss1.lisp
;
; Purpose: In single precision, fma_spec.sv gives what the integer model k-fma9 gives
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-spec-rtl-sh")
(include-book "spec-cases")
(value-triple (acl2::tshell-ensure))
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-s-t_x_m26
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 48 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (sp)) (unbox b (sp)) (sp)) (fma-case '(t nil -26) np nz a b c (sp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) p np nz md (sp))
             (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-s-t_0_15
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 48 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (sp)) (unbox b (sp)) (sp)) (fma-case '(t 0 15) np nz a b c (sp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) p np nz md (sp))
             (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-s-t_22_26
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 48 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (sp)) (unbox b (sp)) (sp)) (fma-case '(t 22 26) np nz a b c (sp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) p np nz md (sp))
             (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-s-t_51_x
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 48 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (sp)) (unbox b (sp)) (sp)) (fma-case '(t 51 nil) np nz a b c (sp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) p np nz md (sp))
             (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl))))
  :rule-classes nil)
(value-triple (gc$ :full t))
(fgl::def-fgl-thm fma-spec-s-x_0_26
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 48 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (sp)) (unbox b (sp)) (sp)) (fma-case '(nil 0 26) np nz a b c (sp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) p np nz md (sp))
             (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl))))
  :rule-classes nil)
