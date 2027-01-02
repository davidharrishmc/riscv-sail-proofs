; expo.lisp
;
; Purpose: The exponent of a CVFPU division in every round
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "start")
(include-book "post-base")
(value-triple (acl2::tshell-ensure))

; The exponent and the decision to skip the rounds, in round j, when no earlier round was the last
(defmacro def-expo-at (fmt j)
  `(def-svtv-generalized-thm ,(div-name "DIV-EXPO-" fmt j)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 4) (fmt ,fmt))
     ,@(and (< 0 j) `(:override-vars ,(names "LAST" (upto0 (1- j)))))
     :output-vars (,(nm "E" j) ,(nm "SK" j))
     :hyp (and ,@(zeros (names "LAST" (upto0 (1- j)))))
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f)))
              (implies (not (nodigits x y f)) (and (equal ,(nm "E" j) (loghead 13 (expn x y f))) (equal ,(nm "SK" j) (if (far (expn x y f) ,fmt) 1 0)))))))
(defun expos (fmt n) (declare (xargs :mode :program)) (if (< n 0) nil (cons `(def-expo-at ,fmt ,n) (expos fmt (1- n)))))
(defmacro def-expos (fmt) `(progn ,@(expos fmt (last-of fmt))))
(def-expos 2) (def-expos 0) (def-expos 1)
