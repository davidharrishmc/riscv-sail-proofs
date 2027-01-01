; start.lisp
;
; Purpose: The unit prepares the operands of a division as the model expects them, subnormal numbers included
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "run-base")
(value-triple (acl2::tshell-ensure))

(defmacro def-start (fmt)
  `(def-svtv-generalized-thm ,(nm "DIV-START-" fmt)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 4) (fmt ,fmt))
     :output-vars (r0 q0 qm0 d0 bs0)
     :hyp t
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f)))
              (implies (not (nodigits x y f))
                       (and (equal r0 (ash (nman x f) -10)) (equal d0 (ash (nman y f) -8)) (equal bs0 (ash (nman y f) -57)) (equal q0 0) (equal qm0 0))))))
(defmacro def-skip (fmt)
  `(def-svtv-generalized-thm ,(nm "DIV-SKIP-" fmt)
     :svtv div-run :unsigned-byte-hyps t
     :input-vars (a b rm) :input-var-bindings ((op 4) (fmt ,fmt))
     :output-vars (last0)
     :hyp t
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f))) (implies (nodigits x y f) (equal last0 1)))))
(def-start 2) (def-start 0) (def-start 1)
(def-skip 2) (def-skip 0) (def-skip 1)
