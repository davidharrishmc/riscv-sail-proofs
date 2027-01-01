; sqpost-base.lisp
;
; Purpose: The statement about the rounding and the flags of a square root, and what the operand looks like to the unit
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "post-base")
(value-triple (acl2::tshell-ensure))

; The cases that need no digits
(defund nodigits1 (x f) (or (rtl::nanp x f) (rtl::infp x f) (rtl::zerp x f) (equal (rtl::sgnf x f) 1)))
; The operand is v * 2^(2e) with v in [1,4).  The start remainder is v at place 52, and e is the exponent of the root.
(defund sq-exp (x f) (ash (+ 63 (nex x f)) -1))
(defund sq-start (x f) (ash (nman x f) (if (logbitp 0 (+ 63 (nex x f))) -10 -11)))

; z has the digits of rounds 0 to m, and only the last round may leave something.  The root is at least 1 and less than 2 - 2^-p.
; This is stricter than the unit needs.  It relies on the root register not being exactly 2 with a negative remainder: the exponent
; would be wrong then.  The largest root belongs to 4 - 4 * 2^-p, and that is less than the square of 2 - 2^-p.
; An exact root has at most p significant bits, so there is no tie.
(defund root-ok (m r q qm fmt)
  (let ((z (zval r q qm)) (p (case fmt (0 24) (1 53) (otherwise 11))))
    (and (rtl::quo-ok (1+ m) q qm) (<= (expt 2 56) z) (< z (- (expt 2 57) (expt 2 (- 56 p)))) (equal (loghead (- 54 (* 4 m)) z) 0) (or (equal r 0) (equal m (last-of fmt)))
         (implies (equal r 0) (equal (loghead (- 57 p) z) 0)))))
(defund root-e-ok (e fmt) (case fmt (0 (and (<= -75 e) (<= e 63))) (1 (and (<= -537 e) (<= e 511))) (otherwise (and (<= -12 e) (<= e 7)))))
(defmacro def-sq-post (fmt m)
  (let* ((i (1+ m)) (lasts (names "LAST" (upto0 m))) (r (nm "R" i)) (q (nm "Q" i)) (qm (nm "QM" i)) (e (nm "E" m)) (rs (nm "RS" i)))
    `(def-svtv-generalized-thm ,(div-name "SQRT-POST-" fmt m)
       :svtv div-run :unsigned-byte-hyps t
       :input-vars (a b rm) :input-var-bindings ((op 5) (fmt ,fmt))
       :override-vars (,@lasts ,r ,q ,qm ,rs ,e)
       :output-vars (,(nm "VALID" (+ 4 m)) ,(nm "VALID" (+ 5 m)) ,(nm "VALID" (+ 6 m)) ,(nm "RES" (+ 6 m)) ,(nm "FL" (+ 6 m)))
       :hyp (and (<= rm 4) ,@(zeros (names "LAST" (upto0 (1- m)))) (equal ,(nm "LAST" m) 1) (equal ,rs (if (logbitp 60 ,r) 1 0))
                 (not (nodigits1 (rtl::unbox a (fmtf ,fmt)) (fmtf ,fmt))) (root-ok ,m ,r ,q ,qm ,fmt) (root-e-ok (logext 13 ,e) ,fmt))
       :concl (let* ((f (fmtf ,fmt)))
                (mv-let (res fl) (k-out 0 (zval ,r ,q ,qm) (stk ,r) ,e rm f)
                  (and (equal ,(nm "VALID" (+ 4 m)) 0) (equal ,(nm "VALID" (+ 5 m)) 0) (equal ,(nm "VALID" (+ 6 m)) 1)
                       (equal ,(nm "RES" (+ 6 m)) (rtl::box res f)) (equal ,(nm "FL" (+ 6 m)) fl)))))))
