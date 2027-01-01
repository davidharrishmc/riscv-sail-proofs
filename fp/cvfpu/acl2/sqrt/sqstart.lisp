; sqstart.lisp
;
; Purpose: The unit prepares the operand of a square root as the model expects it, and the exponent of the root stays in every round
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqpost-base")
(value-triple (acl2::tshell-ensure))

(defmacro def-sq-start (fmt)
  `(def-svtv-generalized-thm ,(nm "SQRT-START-" fmt)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 5) (fmt ,fmt))
     :output-vars (r0 q0 qm0 bs0)
     :hyp t
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)))
              (implies (not (nodigits1 x f)) (and (equal r0 (sq-start x f)) (unsigned-byte-p 61 r0) (integerp (sq-start x f)) (unsigned-byte-p 7 bs0) (<= (expt 2 52) r0) (< r0 (expt 2 54)) (equal q0 0) (equal qm0 0) (integerp (nex x f)) (root-e-ok (sq-exp x f) ,fmt))))))
(defmacro def-sq-expo-at (fmt j)
  `(def-svtv-generalized-thm ,(div-name "SQRT-EXPO-" fmt j)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 5) (fmt ,fmt))
     ,@(and (< 0 j) `(:override-vars ,(names "LAST" (upto0 (1- j)))))
     :output-vars (,(nm "E" j) ,(nm "SK" j))
     :hyp (and ,@(zeros (names "LAST" (upto0 (1- j)))))
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)))
              (implies (not (nodigits1 x f)) (and (equal ,(nm "E" j) (loghead 13 (sq-exp x f))) (equal ,(nm "SK" j) 0))))))
(defun sq-expos (fmt n) (declare (xargs :mode :program)) (if (< n 0) nil (cons `(def-sq-expo-at ,fmt ,n) (sq-expos fmt (1- n)))))
(defmacro def-sq-expos (fmt) `(progn ,@(sq-expos fmt (last-of fmt))))
(def-sq-start 2) (def-sq-start 0) (def-sq-start 1)
(def-sq-expos 2) (def-sq-expos 0) (def-sq-expos 1)
