; join16.lisp
;
; Purpose: After the last round the registers hold the quotient of the two operands, cut off, with the bounds that the unit relies on
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "quot16")
(include-book "round-rtl")
(value-triple (acl2::tshell-ensure))
(local (include-book "arithmetic-5/top" :dir :system))

; An operand as a number with its top bit at place 63, and the exponent that goes with it: |x| = nman * 2^nex
(defund nman (x f) (mv-let (m j) (nrm (isig x f) 6 64) (declare (ignore j)) m))
(defund nex (x f) (mv-let (m j) (nrm (isig x f) 6 64) (declare (ignore m)) (- (iex x f) j)))
(defund num (x f) (/ (nman x f) (expt 2 (- 64 (prec f)))))

(local (defthm e-le (implies (and (integerp a) (integerp b) (<= a b)) (<= (expt 2 a) (expt 2 b))) :rule-classes nil))
(local (defthm e-int (implies (natp n) (posp (expt 2 n))) :rule-classes nil))
(local (defthm times-lt (implies (and (rationalp a) (rationalp n) (rationalp c) (< 0 c) (< n a)) (< (* n c) (* a c))) :rule-classes nil))
(local (defthm shift-1 (implies (and (rationalp n) (rationalp a) (rationalp c) (< 0 c) (< n a) (<= (* a c) k)) (< (* n c) k)) :rule-classes nil
  :hints (("Goal" :in-theory (theory 'minimal-theory) :use (times-lt (:instance (:theorem (implies (and (< x y) (<= y z)) (< x z))) (x (* n c)) (y (* a c)) (z k)))))))
(local (defthm shift-2 (implies (and (natp p) (natp j)) (equal (* (expt 2 p) (expt 2 j)) (expt 2 (+ p j)))) :rule-classes nil))
(local (defthm shift-big
  (implies (and (posp n) (posp p) (<= p 53) (< n (expt 2 p)) (natp j) (<= (expt 2 63) (* n (expt 2 j)))) (<= (- 64 p) j))
  :rule-classes nil
  :hints (("Goal" :in-theory (union-theories (theory 'minimal-theory) '(posp natp))
           :use (shift-2 (:instance e-int (n p)) (:instance e-int (n j)) (:instance e-le (a (+ p j)) (b 63)) (:instance shift-1 (a (expt 2 p)) (c (expt 2 j)) (k (expt 2 63)))
                 (:instance (:theorem (implies (and (integerp p) (integerp j) (not (<= (- 64 p) j))) (and (integerp 63) (integerp (+ p j)) (<= (+ p j) 63)))))
                 (:instance (:theorem (implies (integerp n) (rationalp n))))  (:instance (:theorem (implies (integerp n) (rationalp n))) (n (expt 2 p))) (:instance (:theorem (implies (integerp n) (rationalp n))) (n (expt 2 j))))))))
(defthm num-is
  (implies (and (stdfmt f) (<= (prec f) 53) (codep x f) (not (= (isig x f) 0)))
           (and (posp (num x f)) (<= (expt 2 (1- (prec f))) (num x f)) (< (num x f) (expt 2 (prec f))) (integerp (nex x f)) (equal (nman x f) (* (num x f) (expt 2 (- 64 (prec f)))))
                (equal (* (isig x f) (expt 2 (iex x f))) (* (num x f) (expt 2 (- 64 (prec f))) (expt 2 (nex x f))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (num nman nex) (stdfmt prec isig iex nrm codep))
           :use (mag-facts (:instance e-le (a (prec f)) (b 64)) (:instance nrm-is (x (isig x f)) (n 6) (l 64)) (:instance shift-big (n (isig x f)) (p (prec f)) (j (mv-nth 1 (nrm (isig x f) 6 64))))
                 (:instance e-int (n (- (mv-nth 1 (nrm (isig x f) 6 64)) (- 64 (prec f)))))))))

; The registers before round j, for a dividend x and a divisor d
(defund x-ok (x d) (and (integerp x) (< d (* 8 x)) (< (* 2 x) d)))
(defund regs-ok (j r q qm d bs x)
  (and (unsigned-byte-p 61 r) (unsigned-byte-p 58 q) (unsigned-byte-p 56 d) (<= (expt 2 55) d) (equal bs (acl2::loghead 7 (ash d -49))) (quo-ok j q qm) (x-ok x d) (r16-inv j (rval r) q x d)))
; What a round makes of the quotient
(defund quo-next (j r q bs) (let ((wm (tm (digit bs (est16 r)) (wt j)))) (if (logbitp 60 r) (- q wm) (+ q wm))))

(local (defthm wt-small (implies (and (natp j) (<= j 13)) (and (posp (wt j)) (<= (wt j) (expt 2 54)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable wt) :cases ((= j 0) (= j 1) (= j 2) (= j 3) (= j 4) (= j 5) (= j 6) (= j 7) (= j 8) (= j 9) (= j 10) (= j 11) (= j 12) (= j 13))))))
(local (defthm range-1
  (implies (and (integerp x) (posp d) (posp w) (<= w (expt 2 54)) (rationalp r) (<= (* 5 r) (* 3 d)) (<= (* -3 d) (* 5 r)))
           (and (<= (* 5 (* w r)) (* 3 (* w d))) (<= (* -3 (* w d)) (* 5 (* w r))) (<= (* w d) (* (expt 2 54) d))))
  :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (posp w) (rationalp a) (rationalp b) (<= a b)) (<= (* w a) (* w b)))) (a (* 5 r)) (b (* 3 d)))
                        (:instance (:theorem (implies (and (posp w) (rationalp a) (rationalp b) (<= a b)) (<= (* w a) (* w b)))) (a (* -3 d)) (b (* 5 r)))
                        (:instance (:theorem (implies (and (posp d) (rationalp a) (rationalp b) (<= a b)) (<= (* a d) (* b d)))) (a w) (b (expt 2 54))))))))
(local (defthm pos-cancel (implies (and (rationalp a) (rationalp b) (posp d) (< (* a d) (* b d))) (< a b)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm lin-range
  (implies (and (rationalp x) (rationalp d) (rationalp wr) (rationalp wd) (rationalp vd) (< d (* 8 x)) (< (* 2 x) d) (equal wr (- (* (expt 2 58) x) vd)) (<= (* 5 wr) (* 3 wd)) (<= (* -3 wd) (* 5 wr)) (<= wd (* (expt 2 54) d)))
           (and (< wd vd) (< vd (* (expt 2 58) d))))
  :rule-classes nil))
(local (defthm range-types (implies (and (integerp x) (posp d) (posp w) (integerp r) (integerp v)) (and (rationalp r) (rationalp w) (rationalp v) (rationalp (expt 2 58)) (rationalp (* w r)) (rationalp (* w d)) (rationalp (* v d)) (rationalp d) (rationalp x))) :rule-classes nil))
(local (defthm range-pos (implies (and (rationalp v) (rationalp w) (< w v)) (< 0 (- v w))) :rule-classes nil))
(defthm quo-range
  (implies (and (integerp x) (posp d) (< d (* 8 x)) (< (* 2 x) d) (posp w) (<= w (expt 2 54)) (integerp r) (integerp v) (equal (* w r) (- (* (expt 2 58) x) (* v d))) (<= (* 5 r) (* 3 d)) (<= (* -3 d) (* 5 r)))
           (and (< 0 (- v w)) (< v (expt 2 58))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (range-1 (:instance lin-range (wr (* w r)) (wd (* w d)) (vd (* v d)))
                 range-types range-pos (:instance pos-cancel (a w) (b v)) (:instance pos-cancel (a v) (b (expt 2 58)))))))
(local (defthm wt-next (implies (natp j) (equal (* 16 (wt (1+ j))) (wt j))) :rule-classes nil :hints (("Goal" :in-theory (theory 'minimal-theory) :use wt-step))))
(local (defthm wt-val (implies (natp j) (equal (wt j) (expt 2 (- 54 (* 4 j))))) :rule-classes nil :hints (("Goal" :in-theory (union-theories (theory 'minimal-theory) '(wt))))))
(local (defthm quo-next-is (implies (and (natp j) (integerp q) (natp (digit bs (est16 r))) (<= (digit bs (est16 r)) 9) (equal bs (acl2::loghead 7 (ash d -49)))) (equal (quo-next j r q bs) (+ q (* (sdigit r d) (wt j))))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (quo-next sdigit) (tm digit est16)) :use (wt-pos (:instance tm-is (m (digit bs (est16 r))) (d (wt j))))))))
(defthm inv-range
  (implies (and (natp j) (<= j 13) (r16-inv (1+ j) r v x d) (x-ok x d) (posp d)) (and (integerp v) (< 0 (- v (wt j))) (< v (expt 2 58)) (integerp (/ v (wt j))) (integerp r)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable r16-inv x-ok) :use (wt-small wt-next (:instance quo-range (w (wt j)))))))
(local (defthm low-zero (implies (and (natp v) (natp n) (integerp (/ v (expt 2 n)))) (equal (acl2::loghead n v) 0)) :rule-classes nil
  :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod)))))
(local (defthm keep-58 (implies (and (integerp v) (<= 0 v) (< v (expt 2 58))) (and (equal (acl2::loghead 58 v) v) (unsigned-byte-p 58 v))) :rule-classes nil
  :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod)))))
(local (defthm dig-range (and (natp (digit b e)) (<= (digit b e) 9)) :rule-classes nil :hints (("Goal" :in-theory (enable digit) :use ((:instance digit-from-range (m 9)))))))
(local (defthm step-types
  (implies (and (natp j) (<= j 13) (unsigned-byte-p 58 q) (unsigned-byte-p 56 d) (<= (expt 2 55) d) (x-ok x d))
           (and (natp (1+ j)) (not (equal (1+ j) 0)) (equal (- 58 (* 4 (1+ j))) (- 54 (* 4 j))) (natp (- 54 (* 4 j))) (integerp q) (posp d) (integerp x) (natp (digit bs (est16 r))) (<= (digit bs (est16 r)) 9)
                (unsigned-byte-p 61 (rem-next r d)) (posp (wt j))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (x-ok rem-next) (digit est16 tm logbitp acl2::loghead)) :use (wt-small (:instance dig-range (b bs) (e (est16 r))))))))
(local (defthm v-less (implies (and (posp w) (integerp v) (< v (expt 2 58))) (< (- v w) (expt 2 58))) :rule-classes nil))
(local (defthm v-nat (implies (and (integerp v) (posp w) (< 0 (- v w))) (and (natp v) (<= 0 v) (<= 0 (- v w)) (integerp (- v w)))) :rule-classes nil))
(defthm regs-step
  (implies (and (natp j) (<= j 13) (regs-ok j r q qm d bs x))
           (let ((v (quo-next j r q bs))) (regs-ok (1+ j) (rem-next r d) (acl2::loghead 58 v) (acl2::loghead 58 (- v (wt j))) d bs x)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(regs-ok quo-ok))
           :use (step-types wt-val quo-next-is (:instance round-keeps (rem r)) (:instance inv-range (r (rval (rem-next r d))) (v (quo-next j r q bs)))
                 (:instance low-zero (v (quo-next j r q bs)) (n (- 54 (* 4 j)))) (:instance keep-58 (v (quo-next j r q bs))) (:instance keep-58 (v (- (quo-next j r q bs) (wt j)))) (:instance v-less (w (wt j)) (v (quo-next j r q bs)))
                 (:instance v-nat (v (quo-next j r q bs)) (w (wt j)))))))

; The start: the operands as the unit prepares them
(fgl::def-fgl-thm row-of
  :hyp (and (unsigned-byte-p 64 n) (<= (expt 2 63) n))
  :concl (let ((d (ash n -8)) (x (ash n -10))) (and (unsigned-byte-p 56 d) (<= (expt 2 55) d) (equal (ash n -57) (acl2::loghead 7 (ash d -49))) (unsigned-byte-p 61 x) (equal (rval x) x)))
  :rule-classes nil)
(defthm opnd-is
  (implies (and (stdfmt f) (<= (prec f) 53) (codep x f) (not (= (isig x f) 0)))
           (let ((n (nman x f)))
             (and (unsigned-byte-p 64 n) (<= (expt 2 63) n) (equal (ash n -10) (* (num x f) (expt 2 (- 54 (prec f))))) (equal (ash n -8) (* (num x f) (expt 2 (- 56 (prec f))))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (ash unsigned-byte-p) (stdfmt prec isig codep))
           :use (num-is mag-facts (:instance e-int (n (- 54 (prec f)))) (:instance e-int (n (- 56 (prec f)))) (:instance shift-1 (n (num x f)) (a (expt 2 (prec f))) (c (expt 2 (- 64 (prec f)))) (k (expt 2 64)))
                 (:instance (:theorem (implies (and (rationalp a) (rationalp b) (rationalp c) (< 0 c) (<= a b)) (<= (* a c) (* b c)))) (a (expt 2 (1- (prec f)))) (b (num x f)) (c (expt 2 (- 64 (prec f)))))))))
(defthm regs-start
  (implies (and (integerp nx) (integerp ny) (unsigned-byte-p 64 nx) (unsigned-byte-p 64 ny) (<= (expt 2 63) nx) (<= (expt 2 63) ny) (equal (ash nx -10) (/ nx (expt 2 10))) (equal (ash ny -8) (/ ny (expt 2 8))))
           (regs-ok 0 (ash nx -10) 0 0 (ash ny -8) (ash ny -57) (ash nx -10)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (regs-ok x-ok quo-ok unsigned-byte-p) (ash acl2::loghead))
           :use ((:instance row-of (n nx)) (:instance row-of (n ny)) (:instance r16-start (x (ash nx -10)) (d (ash ny -8)))))))

; The end
(local (defthm wt-gg (implies (natp m) (and (equal (wt m) (gg m)) (equal (* 16 (wt (1+ m))) (gg m)) (equal (expt 2 (- 58 (* 4 (1+ m)))) (gg m)))) :rule-classes nil :hints (("Goal" :in-theory (enable gg wt)))))
(local (defthm end-scale
  (implies (and (posp n1) (posp n2) (posp p) (<= p 53) (rationalp z) (rationalp h))
           (let ((x (* n1 (expt 2 (- 54 p)))) (d (* n2 (expt 2 (- 56 p)))))
             (and (iff (<= (* z d) (* (expt 2 58) x)) (<= (* z n2) (* (expt 2 56) n1))) (iff (< (* (expt 2 58) x) (* h d)) (< (* (expt 2 56) n1) (* h n2))) (iff (equal (* z d) (* (expt 2 58) x)) (equal (* z n2) (* (expt 2 56) n1))))))
  :rule-classes nil))
(fgl::def-fgl-thm sign-is :hyp (unsigned-byte-p 61 r) :concl (and (iff (logbitp 60 r) (< (rval r) 0)) (iff (equal (rval r) 0) (equal r 0))) :rule-classes nil)
(defund zend (r q qm) (if (logbitp 60 r) qm q))
(local (defthm prec-pos (implies (stdfmt f) (posp (prec f))) :rule-classes nil :hints (("Goal" :use mag-facts :in-theory (disable stdfmt prec)))))
(local (defthm end-types (implies (and (natp m) (unsigned-byte-p 56 d) (<= (expt 2 55) d)) (and (posp d) (natp (1+ m)) (not (equal (1+ m) 0)))) :rule-classes nil))
(local (defthm int-num (implies (integerp z) (acl2-numberp z)) :rule-classes nil))
(local (defthm gg-pos (implies (and (natp m) (<= m 13)) (posp (gg m))) :rule-classes nil
  :hints (("Goal" :in-theory (enable gg) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm times-back (implies (and (acl2-numberp z) (posp g)) (equal (* (/ z g) g) z)) :rule-classes nil))
(local (defthm int-times (implies (and (integerp a) (posp g)) (integerp (* a g))) :rule-classes nil))
(local (defthm z-types-1 (implies (and (acl2-numberp z) (natp m) (<= m 13) (integerp (/ z (gg m)))) (integerp z)) :rule-classes nil
  :hints (("Goal" :in-theory (theory 'minimal-theory) :use (gg-pos (:instance times-back (g (gg m))) (:instance int-times (a (/ z (gg m))) (g (gg m))))))))
(local (defthm z-types (implies (and (acl2-numberp z) (natp m) (<= m 13) (integerp (/ z (gg m)))) (and (integerp z) (rationalp z) (rationalp (+ z (gg m))) (natp (1+ m)))) :rule-classes nil
  :hints (("Goal" :in-theory (disable gg) :use (gg-pos z-types-1)))))
(local (defthm x-int (implies (x-ok x d) (integerp x)) :rule-classes nil :hints (("Goal" :in-theory (enable x-ok)))))
(defthm zend-is
  (implies (and (natp m) (<= m 13) (regs-ok (1+ m) r q qm d bs x)) (and (acl2-numberp (zend r q qm)) (equal (zend r q qm) (r16-quo (1+ m) (rval r) q)) (integerp x) (posp d) (r16-inv (1+ m) (rval r) q x d) (unsigned-byte-p 61 r)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(regs-ok quo-ok zend r16-quo))
           :use (x-int sign-is gg-pos wt-gg end-types (:instance int-num (z (zend r q qm))) (:instance inv-range (j m) (r (rval r)) (v q)) (:instance keep-58 (v (- q (gg m)))) (:instance v-nat (v q) (w (gg m))) (:instance v-less (v q) (w (gg m)))))))
(local (defthm next-nat (implies (natp m) (natp (1+ m))) :rule-classes nil))
(defthm regs-end
  (implies (and (stdfmt f) (<= (prec f) 53) (codep a f) (codep b f) (not (= (isig a f) 0)) (not (= (isig b f) 0)) (natp m) (<= m 13)
                (regs-ok (1+ m) r q qm (ash (nman b f) -8) bs (ash (nman a f) -10)) (or (equal r 0) (<= (prec f) (+ 1 (* 4 m)))))
           (let ((z (zend r q qm)))
             (and (cut-ok z (num a f) (num b f) (prec f) m) (iff (equal (* z (num b f)) (* (expt 2 56) (num a f))) (equal r 0)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok))
           :use (next-nat sign-is wt-gg (:instance z-types (z (zend r q qm))) (:instance zend-is (x (ash (nman a f) -10)) (d (ash (nman b f) -8))) (:instance num-is (x a)) (:instance num-is (x b)) (:instance opnd-is (x a)) (:instance opnd-is (x b)) (:instance mag-facts (x a)) prec-pos
                 (:instance r16-end (j (1+ m)) (r (rval r)) (x (ash (nman a f) -10)) (d (ash (nman b f) -8)))
                 (:instance end-scale (n1 (num a f)) (n2 (num b f)) (p (prec f)) (z (zend r q qm)) (h (+ (zend r q qm) (gg m))))))))
