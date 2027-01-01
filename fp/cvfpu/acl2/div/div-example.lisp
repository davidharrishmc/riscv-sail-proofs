; div-example.lisp
;
; Purpose: One division that meets every assumption of the theorems about CVFPU, so they are not empty
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "chain")

; The assumptions can be met: 1/3 in double precision, rounded to nearest, appears in cycle 19 as 3FD5555555555555 with the flag NX
(set-slow-alist-action nil)
(defconst *third* '((a . #x3ff0000000000000) (b . #x4008000000000000) (op . 4) (rm . 0) (fmt . 1)))
(defthm div-example
  (let ((env *third*)) (and (inputs-ok 1 env) (equal (sg "VALID" 18) 0) (equal (sg "VALID" 19) 1) (equal (sg "RES" 19) #x3fd5555555555555) (equal (sg "FL" 19) 1)))
  :rule-classes nil
  :hints (("Goal" :in-theory (enable inputs-ok (div-run) (svtv-run)))))
