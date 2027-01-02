; sqrt-example.lisp
;
; Purpose: Three square roots that meet every assumption of the theorems about CVFPU, so they are not empty
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqchain")

; The assumptions can be met: the root of 2 in each format, rounded to nearest.  The result appears in the last possible cycle, with the flag NX.
(set-slow-alist-action nil)
(defmacro def-example (name fmt a k res)
  `(defthm ,name
     (let ((env '((a . ,a) (b . 0) (op . 5) (rm . 0) (fmt . ,fmt))))
       (and (sqrt-inputs-ok ,fmt env) ,@(eqs "VALID" 0 0 (1- k)) (equal (sg "VALID" ,k) 1) (equal (sg "RES" ,k) ,res) (equal (sg "FL" ,k) 1)))
     :rule-classes nil
     :hints (("Goal" :in-theory (enable sqrt-inputs-ok (div-run) (svtv-run))))))
(def-example sqrt-example-h 2 #xffffffffffff4000 9 #xffffffffffff3da8)
(def-example sqrt-example-s 0 #xffffffff40000000 12 #xffffffff3fb504f3)
(def-example sqrt-example-d 1 #x4000000000000000 19 #x3ff6a09e667f3bcd)
