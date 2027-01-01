; sqspecial.lisp
;
; Purpose: Square roots of CVFPU that need no digits: NaN, infinity, zero and negative numbers
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqpost-base")
(value-triple (acl2::tshell-ensure))

; What a square root gives if it needs no digits
(defund special-root (x f)
  (cond ((rtl::snanp x f) (mv (rtl::qnan f) 16)) ((rtl::nanp x f) (mv (rtl::qnan f) 0)) ((rtl::zerp x f) (mv (rtl::zencode (rtl::sgnf x f) f) 0))
        ((equal (rtl::sgnf x f) 1) (mv (rtl::qnan f) 16)) (t (mv (rtl::iencode 0 f) 0))))
(defmacro def-sq-special (fmt)
  `(def-svtv-generalized-thm ,(nm "SQRT-SPECIAL-" fmt)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 5) (fmt ,fmt))
     :output-vars (valid0 valid1 valid2 valid3 valid4 valid5 valid6 res6 fl6)
     :hyp (nodigits1 (rtl::unbox a (fmtf ,fmt)) (fmtf ,fmt))
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)))
              (mv-let (res fl) (special-root x f)
                (and (equal valid0 0) (equal valid1 0) (equal valid2 0) (equal valid3 0) (equal valid4 0) (equal valid5 0) (equal valid6 1) (equal res6 (rtl::box res f)) (equal fl6 fl))))))
(def-sq-special 2) (def-sq-special 0) (def-sq-special 1)
; Nothing is signalled before the first round
(def-svtv-generalized-thm sqrt-early
  :svtv div-run :unsigned-byte-hyps t
  :input-vars (a b rm fmt) :input-var-bindings ((op 5))
  :output-vars (valid0 valid1 valid2)
  :hyp (fmt-ok fmt)
  :concl (and (equal valid0 0) (equal valid1 0) (equal valid2 0)))
