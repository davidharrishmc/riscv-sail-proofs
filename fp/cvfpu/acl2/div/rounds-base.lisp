; rounds-base.lisp
;
; Purpose: The statement about one round of a division inside the whole run
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "run-base")
(value-triple (acl2::tshell-ensure))

(defmacro def-round (j)
  (let* ((i (1+ j)) (r (nm "R" j)) (q (nm "Q" j)) (qm (nm "QM" j)) (d (nm "D" j)) (bs (nm "BS" j)) (sk (nm "SK" j)) (w (expt 2 (- 54 (* 4 j)))) (lasts (names "LAST" (upto0 (1- j)))))
    `(def-svtv-generalized-thm ,(nm "DIV-ROUND-" j)
       :svtv div-run :unsigned-byte-hyps t
       :input-vars (a b fmt rm) :input-var-bindings ((op 4))
       :override-vars (,@lasts ,r ,q ,qm ,d ,bs)
       :output-vars (,(nm "VALID" (+ 3 j)) ,(nm "LAST" j) ,sk ,(nm "R" i) ,(nm "Q" i) ,(nm "QM" i) ,(nm "D" i) ,(nm "BS" i) ,(nm "RS" i))
       :hyp (and (fmt-ok fmt) (<= ,j (last-of fmt)) ,@(zeros lasts) (div-regs ,j ,q ,qm ,d ,bs))
       :concl (let* ((m (rtl::digit ,bs (rtl::est16 ,r))) (wm (rtl::tm m ,w)) (v (if (logbitp 60 ,r) (- ,q wm) (+ ,q wm))))
                (and (equal ,(nm "VALID" (+ 3 j)) 0)
                     (equal ,(nm "LAST" j) (if (or (equal ,sk 1) (equal ,j (last-of fmt)) (equal ,r 0)) 1 0))
                     (equal ,(nm "R" i) (rtl::rem-next ,r ,d)) (equal ,(nm "Q" i) (loghead 58 v)) (equal ,(nm "QM" i) (loghead 58 (- v ,w)))
                     (equal ,(nm "D" i) ,d) (equal ,(nm "BS" i) ,bs)
                     ; After the last round the sign of the remainder is kept for the rounding
                     (implies (equal ,(nm "LAST" j) 1) (equal ,(nm "RS" i) (if (logbitp 60 (rtl::rem-next ,r ,d)) 1 0))))))))
