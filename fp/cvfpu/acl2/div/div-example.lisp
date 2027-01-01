; div-example.lisp
;
; Purpose: Three divisions that meet every assumption of the theorems about CVFPU, so they are not empty
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "chain")

; The assumptions can be met: 1/3 in each format, rounded to nearest.  The result appears in the last possible cycle, with the flag NX.
(set-slow-alist-action nil)
(defmacro def-example (name fmt a b k res)
  `(defthm ,name
     (let ((env '((a . ,a) (b . ,b) (op . 4) (rm . 0) (fmt . ,fmt))))
       (and (inputs-ok ,fmt env) ,@(eqs "VALID" 0 0 (1- k)) (equal (sg "VALID" ,k) 1) (equal (sg "RES" ,k) ,res) (equal (sg "FL" ,k) 1)))
     :rule-classes nil
     :hints (("Goal" :in-theory (enable inputs-ok (div-run) (svtv-run))))))
(def-example div-example-h 2 #xffffffffffff3c00 #xffffffffffff4200 9 #xffffffffffff3555)
(def-example div-example-s 0 #xffffffff3f800000 #xffffffff40400000 12 #xffffffff3eaaaaab)
(def-example div-example-d 1 #x3ff0000000000000 #x4008000000000000 19 #x3fd5555555555555)
