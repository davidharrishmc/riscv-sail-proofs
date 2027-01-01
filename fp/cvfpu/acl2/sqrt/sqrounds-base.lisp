; sqrounds-base.lisp
;
; Purpose: The statement about one round of a square root inside the whole run
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "run-base")
(include-book "sqmodel16")
(value-triple (acl2::tshell-ensure))

(defmacro def-sq-round (j)
  (let* ((i (1+ j)) (r (nm "R" j)) (q (nm "Q" j)) (qm (nm "QM" j)) (bs (nm "BS" j)) (sk (nm "SK" j)) (w (expt 2 (- 54 (* 4 j)))) (lasts (names "LAST" (upto0 (1- j)))))
    `(def-svtv-generalized-thm ,(nm "SQRT-ROUND-" j)
       :svtv div-run :unsigned-byte-hyps t
       :input-vars (a b fmt rm) :input-var-bindings ((op 5))
       :override-vars (,@lasts ,r ,q ,qm ,bs)
       :output-vars (,(nm "VALID" (+ 3 j)) ,(nm "LAST" j) ,sk ,(nm "R" i) ,(nm "Q" i) ,(nm "QM" i) ,(nm "BS" i) ,(nm "RS" i))
       :hyp (and (fmt-ok fmt) (<= ,j (last-of fmt)) ,@(zeros lasts)
                 ,(if (= j 0) `(and (equal ,q 0) (equal ,qm 0) (<= (expt 2 52) ,r) (< ,r (expt 2 54))) `(rtl::sq-form ,j ,q ,qm ,bs)))
       :concl (let* ((rem-new (rtl::sq-rem1 ,j ,w ,r ,q ,bs)) (root-new (rtl::sq-s1 ,j ,w ,r ,q ,bs)))
                (and (equal ,(nm "VALID" (+ 3 j)) 0)
                     (equal ,(nm "LAST" j) (if (or (equal ,sk 1) (equal ,j (last-of fmt)) (equal ,r 0)) 1 0))
                     (equal ,(nm "R" i) rem-new) (equal ,(nm "Q" i) (loghead 58 root-new)) (equal ,(nm "QM" i) (loghead 58 (- root-new ,w))) (equal ,(nm "BS" i) (loghead 7 (ash root-new -50)))
                     ; After the last round the sign of the remainder is kept for the rounding
                     (implies (equal ,(nm "LAST" j) 1) (equal ,(nm "RS" i) (if (logbitp 60 rem-new) 1 0))))))))
