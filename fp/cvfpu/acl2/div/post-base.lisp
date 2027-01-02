; post-base.lisp
;
; Purpose: The statement about the rounding, the flags and the special results of a division
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "run-base")
(value-triple (acl2::tshell-ensure))

; The quotient that the registers stand for when the rounds are over, and whether something is left
(defund zval (r q qm) (if (logbitp 60 r) qm q))
(defund stk (r) (if (equal r 0) 0 1))
(defund sign-of (x y f) (logxor (rtl::sgnf x f) (rtl::sgnf y f)))
; The quotient is z * 2^(e-56); the sticky bit goes below it
(defund k-out (s z stk e md f) (rtl::kround s (+ (* 2 z) stk) (- (logext 13 e) 57) md f 6))
; z has the digits of rounds 0 to m and is between 1/2 and 2, and only the last round may leave something.
; The unit does not handle a quotient that rounds up to the next power of two.  Two numbers of p bits cannot give one:
; their quotient is at most 2 - 2^(1-p), and if it is not 1 it differs from 1 by more than 2^-p.
; Nor does it handle a tie in a normal result.  There is none: an exact quotient has at most p significant bits.
(defund quot-ok (m r q qm fmt)
  (let ((z (zval r q qm)) (p (case fmt (0 24) (1 53) (otherwise 11))))
    (and (rtl::quo-ok (1+ m) q qm) (<= (expt 2 55) z) (<= (+ (* 2 z) (stk r)) (* 2 (- (expt 2 57) (expt 2 (- 57 p))))) (or (and (equal z (expt 2 56)) (equal r 0)) (<= (+ (expt 2 56) (expt 2 (- 56 p))) z) (< z (- (expt 2 56) (expt 2 (- 56 p))))) (equal (loghead (- 54 (* 4 m)) z) 0) (or (equal r 0) (equal m (last-of fmt)))
         (implies (equal r 0) (equal (loghead (- (if (<= (expt 2 56) z) 57 56) p) z) 0)))))
(defun div-name (s fmt m) (declare (xargs :mode :program)) (nm (concatenate 'string s (case fmt (0 "S") (1 "D") (otherwise "H"))) m))
(defmacro def-post (fmt m)
  (let* ((i (1+ m)) (lasts (names "LAST" (upto0 m))) (r (nm "R" i)) (q (nm "Q" i)) (qm (nm "QM" i)) (e (nm "E" m)) (rs (nm "RS" i)))
    `(def-svtv-generalized-thm ,(div-name "DIV-POST-" fmt m)
       :svtv div-run :unsigned-byte-hyps t
       :input-vars (a b rm) :input-var-bindings ((op 4) (fmt ,fmt))
       :override-vars (,@lasts ,r ,q ,qm ,rs ,e)
       :output-vars (,(nm "VALID" (+ 4 m)) ,(nm "VALID" (+ 5 m)) ,(nm "VALID" (+ 6 m)) ,(nm "RES" (+ 6 m)) ,(nm "FL" (+ 6 m)))
       :hyp (and (<= rm 4) ,@(zeros (names "LAST" (upto0 (1- m)))) (equal ,(nm "LAST" m) 1) (equal ,rs (if (logbitp 60 ,r) 1 0))
                 (not (nodigits (rtl::unbox a (fmtf ,fmt)) (rtl::unbox b (fmtf ,fmt)) (fmtf ,fmt))) (quot-ok ,m ,r ,q ,qm ,fmt) (not (far (logext 13 ,e) ,fmt)))
       :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f)))
                (mv-let (res fl) (k-out (sign-of x y f) (zval ,r ,q ,qm) (stk ,r) ,e rm f)
                  (and (equal ,(nm "VALID" (+ 4 m)) 0) (equal ,(nm "VALID" (+ 5 m)) 0) (equal ,(nm "VALID" (+ 6 m)) 1)
                       (equal ,(nm "RES" (+ 6 m)) (rtl::box res f)) (equal ,(nm "FL" (+ 6 m)) fl)))))))

; The difference of two exponents, 2100 at most for double precision
(defund e-lim (fmt) (case fmt (0 280) (1 2100) (otherwise 40)))
(defund e-ok (e fmt) (and (<= e (e-lim fmt)) (<= (- (e-lim fmt)) e)))
(defmacro def-range (fmt)
  `(fgl::def-fgl-thm ,(nm "EXPN-RANGE-" fmt)
     :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b))
     :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f))) (implies (not (nodigits x y f)) (and (integerp (expn x y f)) (e-ok (expn x y f) ,fmt))))
     :rule-classes nil))

; If the exponent is far outside the format, the unit gives the result without dividing, and every quotient would round to the same result with the same flags
(defmacro def-far (fmt)
  `(progn
     (def-range ,fmt)
     (def-svtv-generalized-thm ,(nm "DIV-FAR-" fmt)
       :svtv div-run :unsigned-byte-hyps t
       :input-vars (a b rm) :input-var-bindings ((op 4) (fmt ,fmt))
       :override-vars (last0 r1 q1 qm1 rs1 e0)
       :output-vars (valid4 valid5 valid6 res6 fl6)
       :hyp (and (<= rm 4) (equal last0 1) (not (nodigits (rtl::unbox a (fmtf ,fmt)) (rtl::unbox b (fmtf ,fmt)) (fmtf ,fmt))) (e-ok (logext 13 e0) ,fmt) (far (logext 13 e0) ,fmt)
                 ; the one round that is done anyway leaves one digit
                 (rtl::quo-ok 1 q1 qm1) (equal rs1 (if (logbitp 60 r1) 1 0)) (<= (expt 2 55) (zval r1 q1 qm1)) (< (zval r1 q1 qm1) (expt 2 57)))
       :concl (let* ((f (fmtf ,fmt)) (x (rtl::unbox a f)) (y (rtl::unbox b f)))
                (mv-let (res fl) (k-out (sign-of x y f) (expt 2 56) 1 e0 rm f)
                  (and (equal valid4 0) (equal valid5 0) (equal valid6 1) (equal res6 (rtl::box res f)) (equal fl6 fl)))))
     (fgl::def-fgl-thm ,(nm "FAR-SAME-" fmt)
       :hyp (and (unsigned-byte-p 1 s) (unsigned-byte-p 57 z) (<= (expt 2 55) z) (unsigned-byte-p 1 stk) (unsigned-byte-p 13 e) (far (logext 13 e) ,fmt) (unsigned-byte-p 3 md) (<= md 4))
       :concl (equal (k-out s z stk e md (fmtf ,fmt)) (k-out s (expt 2 56) 1 e md (fmtf ,fmt)))
       :rule-classes nil)))
