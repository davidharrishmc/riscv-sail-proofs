; special.lisp
;
; Purpose: Divisions of CVFPU that need no digits: NaN, infinity, zero and division by zero
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "run-base")
(value-triple (acl2::tshell-ensure))

; What a division gives if it needs no digits
(defund special-out (x y f)
  (let ((s (logxor (rtl::sgnf x f) (rtl::sgnf y f))))
    (cond ((or (rtl::snanp x f) (rtl::snanp y f)) (mv (rtl::qnan f) 16)) ((or (rtl::nanp x f) (rtl::nanp y f)) (mv (rtl::qnan f) 0))
          ((or (and (rtl::infp x f) (rtl::infp y f)) (and (rtl::zerp x f) (rtl::zerp y f))) (mv (rtl::qnan f) 16))
          ((rtl::infp x f) (mv (rtl::iencode s f) 0)) ((rtl::zerp y f) (mv (rtl::iencode s f) 8)) (t (mv (rtl::zencode s f) 0)))))
(defmacro def-special (fmt)
  `(def-svtv-generalized-thm ,(nm "DIV-SPECIAL-" fmt)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 4) (fmt ,fmt))
     :output-vars (valid0 valid1 valid2 valid3 valid4 valid5 valid6 res6 fl6)
     :hyp (nodigits (rtl::unbox a (fmtf ,fmt)) (rtl::unbox b (fmtf ,fmt)) (fmtf ,fmt))
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f)))
              (mv-let (res fl) (special-out x y f)
                (and (equal valid0 0) (equal valid1 0) (equal valid2 0) (equal valid3 0) (equal valid4 0) (equal valid5 0) (equal valid6 1) (equal res6 (rtl::box res f)) (equal fl6 fl))))))
(def-special 2) (def-special 0) (def-special 1)
; Nothing is signalled before the first round
(def-svtv-generalized-thm div-early
  :svtv div-run :unsigned-byte-hyps t
  :input-vars (a b rm fmt) :input-var-bindings ((op 4))
  :output-vars (valid0 valid1 valid2)
  :hyp (fmt-ok fmt)
  :concl (and (equal valid0 0) (equal valid1 0) (equal valid2 0)))
