; sqclose16.lisp
;
; Purpose: When the digits of a square root have ended, the registers meet every condition of the rounding theorems, and the result is the specified one
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqpost-base")
(include-book "sqend16")
(include-book "close16")
(value-triple (acl2::tshell-ensure))
(local (include-book "arithmetic-5/top" :dir :system))

; The operand is x/2^52 * 2^(2h), for the start remainder x and the exponent h of the root
(local (defthm shift-down (implies (and (integerp n) (natp k) (integerp (/ n (expt 2 k)))) (equal (ash n (- k)) (/ n (expt 2 k)))) :rule-classes nil :hints (("Goal" :in-theory (enable ash)))))
(local (defthm pow-int (implies (natp n) (integerp (expt 2 n))) :rule-classes nil))
(local (defthm shifts (implies (and (posp n) (posp p) (<= p 53)) (and (equal (ash (* n (expt 2 (- 64 p))) -10) (* n (expt 2 (- 54 p)))) (equal (ash (* n (expt 2 (- 64 p))) -11) (* n (expt 2 (- 53 p)))) (posp (* n (expt 2 (- 54 p)))) (posp (* n (expt 2 (- 53 p)))))) :rule-classes nil
  :hints (("Goal" :use ((:instance shift-down (n (* n (expt 2 (- 64 p)))) (k 10)) (:instance shift-down (n (* n (expt 2 (- 64 p)))) (k 11)) (:instance pow-int (n (- 54 p))) (:instance pow-int (n (- 53 p))))))))
(local (defthm half-exp (implies (integerp e) (and (integerp (ash e -1)) (equal (* 2 (ash e -1)) (if (logbitp 0 e) (1- e) e)))) :rule-classes nil :hints (("Goal" :in-theory (enable ash logbitp)))))
(local (defthm units (implies (and (posp p) (<= p 53)) (let ((u (expt 2 (- 53 p)))) (and (posp u) (equal (expt 2 (- 54 p)) (* 2 u)) (equal (* (expt 2 (1- p)) u) (expt 2 52)) (equal (* (expt 2 p) u) (expt 2 53)) (rationalp (expt 2 (1- p))) (posp (expt 2 p))))) :rule-classes nil
  :hints (("Goal" :use ((:instance pow-int (n p)) (:instance pow-int (n (- 53 p))))))))
(local (defthm scale-le (implies (and (rationalp a) (rationalp b) (posp u) (<= a b)) (<= (* a u) (* b u))) :rule-classes nil))
(local (defthm x-lin (implies (and (rationalp nu) (posp u) (<= (expt 2 52) nu) (<= (+ nu u) (expt 2 53)))
  (and (<= (expt 2 53) (* 2 nu)) (<= (* 2 nu) (- (expt 2 54) (* 2 u))) (<= nu (- (expt 2 54) (* 2 u))) (< (* 2 nu) (expt 2 54)) (< nu (expt 2 54)))) :rule-classes nil))
(local (defthm x-sum (implies (and (posp n) (posp u)) (and (equal (* (1+ n) u) (+ (* n u) u)) (equal (* n (* 2 u)) (* 2 (* n u))) (rationalp (* n u)) (rationalp n) (rationalp (1+ n)))) :rule-classes nil))
(local (defthm n-next (implies (and (posp n) (posp k) (< n k)) (and (<= (1+ n) k) (rationalp k))) :rule-classes nil))
(local (defthm x-range (implies (and (posp n) (posp p) (<= p 53) (<= (expt 2 (1- p)) n) (< n (expt 2 p)))
  (and (<= (expt 2 53) (* n (expt 2 (- 54 p)))) (<= (expt 2 52) (* n (expt 2 (- 53 p)))) (<= (* n (expt 2 (- 54 p))) (- (expt 2 54) (expt 2 (- 54 p)))) (<= (* n (expt 2 (- 53 p))) (- (expt 2 54) (expt 2 (- 54 p))))
       (< (* n (expt 2 (- 54 p))) (expt 2 54)) (< (* n (expt 2 (- 53 p))) (expt 2 54)))) :rule-classes nil
  :hints (("Goal" :in-theory (theory 'minimal-theory)
           :use (units (:instance n-next (k (expt 2 p))) (:instance x-sum (u (expt 2 (- 53 p)))) (:instance x-lin (nu (* n (expt 2 (- 53 p)))) (u (expt 2 (- 53 p))))
                 (:instance scale-le (a (expt 2 (1- p))) (b n) (u (expt 2 (- 53 p)))) (:instance scale-le (a (1+ n)) (b (expt 2 p)) (u (expt 2 (- 53 p)))))))))
(local (defthm value-is (implies (and (posp n) (posp p) (<= p 53) (integerp nx) (integerp h) (equal (* 2 h) (if c (+ 62 nx) (+ 63 nx))))
  (equal (* n (expt 2 (+ (- 64 p) nx))) (rtl::root-of (* n (expt 2 (if c (- 54 p) (- 53 p)))) h))) :rule-classes nil :hints (("Goal" :in-theory (enable rtl::root-of)))))
(local (defthm scale-k (implies (and (posp n) (posp p) (<= p 53)) (and (equal (* (expt 2 60) (* n (expt 2 (- 54 p)))) (* (expt 2 (- 114 p)) n)) (equal (* (expt 2 60) (* n (expt 2 (- 53 p)))) (* (expt 2 (- 113 p)) n)) (natp (- 114 p)) (natp (- 113 p)))) :rule-classes nil))
(defund sq-k (x f) (if (logbitp 0 (+ 63 (nex x f))) (- 114 (rtl::prec f)) (- 113 (rtl::prec f))))
(defthm start-value
  (implies (and (rtl::stdfmt f) (<= (rtl::prec f) 53) (rtl::codep x f) (not (rtl::zerp x f)) (equal (rtl::sgnf x f) 0))
           (let ((s (sq-start x f)) (h (sq-exp x f)) (p (rtl::prec f)))
             (and (integerp s) (integerp h) (posp p) (<= (expt 2 52) s) (< s (expt 2 54)) (<= s (- (expt 2 54) (expt 2 (- 54 p)))) (equal (rtl::decode x f) (rtl::root-of s h))
                  (natp (sq-k x f)) (posp (rtl::num x f)) (< (rtl::num x f) (expt 2 p)) (equal (* (expt 2 60) s) (* (expt 2 (sq-k x f)) (rtl::num x f))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(sq-start sq-exp sq-k posp (:e rtl::sg) (:e expt)))
           :cases ((logbitp 0 (+ 63 (nex x f))))
           :use (same-man (:instance rtl::decode-num (rtl::x x) (rtl::f f)) (:instance rtl::num-is (rtl::x x) (rtl::f f)) (:instance rtl::mag-facts (rtl::x x) (rtl::f f))
                 (:instance shifts (n (rtl::num x f)) (p (rtl::prec f))) (:instance half-exp (e (+ 63 (nex x f)))) (:instance x-range (n (rtl::num x f)) (p (rtl::prec f))) (:instance scale-k (n (rtl::num x f)) (p (rtl::prec f)))
                 (:instance value-is (n (rtl::num x f)) (p (rtl::prec f)) (nx (nex x f)) (h (ash (+ 63 (nex x f)) -1)) (c (logbitp 0 (+ 63 (nex x f)))))
                 (:instance (:theorem (implies (integerp n) (and (integerp (+ 63 n)) (equal (1- (+ 63 n)) (+ 62 n))))) (n (nex x f))) (:instance (:theorem (implies (posp n) (and (equal (* 1 (* n k)) (* n k)) (integerp n)))) (n (rtl::num x f)) (k (expt 2 (+ (- 64 (rtl::prec f)) (rtl::nex x f)))))
                 (:instance (:theorem (implies (and (< 1 p) (integerp p)) (posp p))) (p (rtl::prec f))) (:instance (:theorem (implies (posp n) (integerp n))) (n (* (rtl::num x f) (expt 2 (- 54 (rtl::prec f)))))) (:instance (:theorem (implies (posp n) (integerp n))) (n (* (rtl::num x f) (expt 2 (- 53 (rtl::prec f))))))))))

; The operand of a root that needs digits
(defthm plain-root (implies (and (not (nodigits1 x f)) (rtl::stdfmt f)) (and (not (rtl::nanp x f)) (not (rtl::infp x f)) (not (rtl::zerp x f)) (equal (rtl::sgnf x f) 0))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (nodigits1 bitp) (rtl::nanp rtl::infp rtl::zerp rtl::sgnf rtl::stdfmt)) :use ((:instance rtl::mag-facts (rtl::x x) (rtl::f f))))))
(defthm rv-sqrt-plain (implies (and (not (rtl::nanp x f)) (not (rtl::infp x f)) (not (rtl::zerp x f)) (equal (rtl::sgnf x f) 0))
    (equal (rtl::rv-sqrt x mode f) (rtl::rv-round (rtl::qsqrt (rtl::decode x f) (* 2 (rtl::prec f))) mode f))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::rv-sqrt) (rtl::rv-round rtl::decode rtl::qsqrt)) :use ((:instance rtl::snan-nan-16 (rtl::x x) (rtl::f f))))))
(local (defthm low-0 (implies (and (integerp v) (natp n) (integerp (/ v (expt 2 n)))) (equal (loghead n v) 0)) :rule-classes nil :hints (("Goal" :in-theory (enable loghead acl2::imod)))))
(local (defthm root-parts (implies (rtl::root-cut z x p m) (and (integerp z) (integerp p) (<= p 53) (natp (- 57 p)) (natp m) (<= m 13) (natp (- 54 (* 4 m))) (integerp (/ z (expt 2 (- 54 (* 4 m))))))) :rule-classes nil :hints (("Goal" :in-theory (enable rtl::root-cut rtl::gg)))))
(local (defthm regs-quo (implies (and (natp m) (<= m 13) (rtl::sq-regs (1+ m) r q qm bs x)) (rtl::quo-ok (1+ m) q qm)) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::sq-regs rtl::sq-form rtl::quo-ok) (rtl::sq-near rtl::rval)) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm m-in (implies (and (fmt-ok fmt) (natp m) (<= m (last-of fmt)) (or (equal r 0) (equal m (last-of fmt))))
    (let ((p (rtl::prec (fmtf fmt)))) (and (<= m 13) (<= 11 p) (<= (+ 3 (* 4 m)) (1- (* 2 p))) (or (equal r 0) (<= p (+ 1 (* 4 m))))))) :rule-classes nil
  :hints (("Goal" :in-theory (enable fmt-ok last-of) :use fmt-facts))))
(defthm root-ok-holds
  (implies (and (fmt-ok fmt) (equal p (case fmt (0 24) (1 53) (otherwise 11))) (rtl::quo-ok (1+ m) q qm) (rtl::root-cut (zval r q qm) x p m) (<= x (- (expt 2 54) (expt 2 (- 54 p))))
                (natp k) (posp n) (< n (expt 2 p)) (equal (* (expt 2 60) x) (* (expt 2 k) n)) (iff (equal (* (zval r q qm) (zval r q qm)) (* (expt 2 60) x)) (equal r 0)) (or (equal r 0) (equal m (last-of fmt))))
           (root-ok m r q qm fmt))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(root-ok))
           :use ((:instance root-parts (z (zval r q qm))) (:instance rtl::root-range (rtl::z (zval r q qm)) (rtl::x x) (rtl::p p) (rtl::m m)) (:instance rtl::root-top (rtl::z (zval r q qm)) (rtl::x x) (rtl::p p) (rtl::m m))
                 (:instance rtl::root-exact (rtl::z (zval r q qm)) (rtl::x x) (rtl::p p) (rtl::m m) (rtl::k k) (rtl::n n))
                 (:instance low-0 (v (zval r q qm)) (n (- 54 (* 4 m)))) (:instance low-0 (v (zval r q qm)) (n (- 57 p)))))))
(defthm close-root
  (implies (and (fmt-ok fmt) (equal f (fmtf fmt)) (equal x (rtl::unbox a f)) (not (nodigits1 x f)) (natp md) (<= md 4) (equal (logext 13 e) (sq-exp x f))
                (natp m) (<= m (last-of fmt)) (rtl::sq-regs (1+ m) r q qm bs (sq-start x f)) (or (equal r 0) (equal m (last-of fmt))))
           (and (root-ok m r q qm fmt) (equal (k-out 0 (zval r q qm) (stk r) e md f) (rtl::rv-sqrt x (rtl::rv-mode md) f))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(k-out stk))
           :use (fmt-facts plain-root m-in zval-zend start-value (:instance codes-ok (v a)) (:instance rv-sqrt-plain (mode (rtl::rv-mode md))) (:instance regs-quo (x (sq-start x f)))
                 (:instance rtl::sq-regs-end (rtl::m m) (rtl::r r) (rtl::q q) (rtl::qm qm) (rtl::bs bs) (rtl::x (sq-start x f)) (rtl::p (rtl::prec f)))
                 (:instance root-ok-holds (p (rtl::prec f)) (x (sq-start x f)) (k (sq-k x f)) (n (rtl::num x f)))
                 (:instance rtl::root-round (rtl::f f) (rtl::z (zval r q qm)) (rtl::x (sq-start x f)) (rtl::m m) (rtl::h (sq-exp x f)) (rtl::md md))))))
; Without digits the unit gives what is specified, too, and the exponent fits into its register
(local (fgl::def-fgl-thm exp-13 :hyp (and (signed-byte-p 13 e)) :concl (and (equal (logext 13 (loghead 13 e)) e) (unsigned-byte-p 13 (loghead 13 e))) :rule-classes nil))
(defthm exp-fits (implies (and (integerp e) (root-e-ok e fmt)) (and (equal (logext 13 (loghead 13 e)) e) (unsigned-byte-p 13 (loghead 13 e)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable root-e-ok signed-byte-p) :use exp-13)))
