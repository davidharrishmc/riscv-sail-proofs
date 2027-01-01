; fma-spec-h.lisp
;
; Purpose: In half precision, fma_spec.sv gives what the integer model k-fma9 gives
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-spec-rtl-sh")
(include-book "sat")
(include-book "product")
(include-book "kfma9")
(value-triple (acl2::tshell-ensure))
(fgl::def-fgl-thm fma-spec-h
  :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 22 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz)
            (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (hp)) (unbox b (hp)) (hp)))
  :concl (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps 0) (cons 'sv::ph p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
           (mv-let (r fl) (k-fma9 (unbox a (hp)) (unbox b (hp)) (unbox c (hp)) p np nz md (hp))
             (and (equal (cdr (assoc 'sv::wdh outs)) (box r (hp))) (equal (cdr (assoc 'sv::flh outs)) fl))))
  :rule-classes nil)
