; sqquot16.lisp
;
; Purpose: The digits of a radix-16 square root give what the unit relies on, and rounding them gives the specified root
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "quot16")
(include-book "rvdiv")
(local (include-book "arithmetic-5/top" :dir :system))

; The root in units of 2^-56, cut off after the digits of rounds 0 to m: z*z <= 2^60 x < (z+g)*(z+g), for an operand x/2^52 between 1 and 4
(defund root-cut (z x p m)
  (and (posp p) (<= p 53) (natp m) (<= m 13) (integerp x) (<= (expt 2 52) x) (< x (expt 2 54)) (posp z) (integerp (/ z (gg m)))
       (<= (* z z) (* (expt 2 60) x)) (< (* (expt 2 60) x) (* (+ z (gg m)) (+ z (gg m)))) (or (equal (* z z) (* (expt 2 60) x)) (<= p (+ 1 (* 4 m))))))
(local (defthm sq-less (implies (and (rationalp a) (rationalp b) (<= 0 a) (<= 0 b) (< (* a a) (* b b))) (< a b)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm grid-1 (implies (and (integerp a) (integerp z) (posp g) (< (* a g) (+ (* z g) g))) (<= a z)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm grid (implies (and (posp g) (rationalp a) (rationalp z) (integerp (/ a g)) (integerp (/ z g)) (< a (+ z g))) (<= a z)) :rule-classes nil
  :hints (("Goal" :use ((:instance grid-1 (a (/ a g)) (z (/ z g))) (:instance (:theorem (implies (and (posp g) (rationalp a)) (equal (* (/ a g) g) a)))))))))
(local (defthm gg-facts
  (implies (and (natp m) (<= m 13)) (and (posp (gg m)) (integerp (/ (expt 2 56) (gg m))) (equal (gg m) (expt 2 (- 54 (* 4 m))))))
  :rule-classes nil :hints (("Goal" :in-theory (enable gg) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm x-ends (implies (and (integerp x) (<= (expt 2 52) x) (< x (expt 2 54))) (and (<= (* (expt 2 56) (expt 2 56)) (* (expt 2 60) x)) (< (* (expt 2 60) x) (* (expt 2 57) (expt 2 57))))) :rule-classes nil))
(local (defthm ty (implies (and (posp z) (posp g)) (and (rationalp z) (<= 0 z) (rationalp (+ z g)) (<= 0 (+ z g)) (rationalp (expt 2 56)) (<= 0 (expt 2 56)) (rationalp (expt 2 57)) (<= 0 (expt 2 57)))) :rule-classes nil))
(local (defthm le-lt (implies (and (<= a b) (< b c)) (< a c)) :rule-classes nil))
(defthm root-range (implies (root-cut z x p m) (and (<= (expt 2 56) z) (< z (expt 2 57)))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(root-cut))
           :use (gg-facts x-ends (:instance ty (g (gg m))) (:instance sq-less (a (expt 2 56)) (b (+ z (gg m)))) (:instance sq-less (a z) (b (expt 2 57))) (:instance grid (a (expt 2 56)) (g (gg m)))
                 (:instance le-lt (a (* (expt 2 56) (expt 2 56))) (b (* (expt 2 60) x)) (c (* (+ z (gg m)) (+ z (gg m))))) (:instance le-lt (a (* z z)) (b (* (expt 2 60) x)) (c (* (expt 2 57) (expt 2 57))))))))
; The largest root: it stays below 2 - 2^-p
(local (defthm top-e (implies (posp p) (let ((e (expt 2 (- p)))) (and (rationalp e) (< 0 e) (<= e 1/2) (equal (expt 2 (- 54 p)) (* (expt 2 54) e)) (equal (expt 2 (- 56 p)) (* (expt 2 56) e))))) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (integerp a) (integerp b) (<= a b)) (<= (expt 2 a) (expt 2 b)))) (a (- p)) (b -1)))))))
(local (defthm top-alg (implies (and (rationalp e) (< 0 e) (<= e 1/2) (integerp x) (<= x (- (expt 2 54) (* (expt 2 54) e)))) (let ((b (- (expt 2 57) (* (expt 2 56) e)))) (and (rationalp b) (<= 0 b) (< (* (expt 2 60) x) (* b b))))) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (rationalp e) (< 0 e)) (< 0 (* e e))))))))))
(local (defthm top-square (implies (and (posp p) (<= p 53) (integerp x) (<= x (- (expt 2 54) (expt 2 (- 54 p))))) (let ((b (- (expt 2 57) (expt 2 (- 56 p))))) (and (rationalp b) (<= 0 b) (< (* (expt 2 60) x) (* b b))))) :rule-classes nil
  :hints (("Goal" :in-theory (theory 'minimal-theory) :use (top-e (:instance top-alg (e (expt 2 (- p)))))))))
(defthm root-top (implies (and (root-cut z x p m) (<= x (- (expt 2 54) (expt 2 (- 54 p))))) (< z (- (expt 2 57) (expt 2 (- 56 p))))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(root-cut))
           :use (gg-facts top-square (:instance ty (g (gg m))) (:instance sq-less (a z) (b (- (expt 2 57) (expt 2 (- 56 p))))) (:instance le-lt (a (* z z)) (b (* (expt 2 60) x)) (c (* (- (expt 2 57) (expt 2 (- 56 p))) (- (expt 2 57) (expt 2 (- 56 p))))))))))
; An exact root has at most p significant bits, so it is never halfway between two numbers of the format
(defthm root-exact
  (implies (and (root-cut z x p m) (equal (* z z) (* (expt 2 60) x)) (natp k) (posp n) (< n (expt 2 p)) (equal (* (expt 2 60) x) (* (expt 2 k) n))) (integerp (/ z (expt 2 (- 57 p)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable root-cut) :use (root-range (:instance exact-bits (n z) (c n) (s (- 57 p)))))))

; qsqrt is between the same neighbours as the root
(local (defthm exact-n (implies (and (posp n) (posp k) (<= n (expt 2 k)) (integerp i)) (exactp (* n (expt 2 i)) k)) :rule-classes nil
  :hints (("Goal" :do-not-induct t :cases ((= n (expt 2 k))) :in-theory (enable bvecp)
           :use ((:instance bvecp-exactp (x n) (n k)) (:instance exactp-shift (x n) (n k) (k i)) (:instance exactp-2**n (n (+ k i)) (m k)))))))
(local (defthm qs-between
  (implies (and (rationalp v) (< 0 v) (posp n) (posp k) (< n (expt 2 k)) (integerp i) (<= (* n (expt 2 i) n (expt 2 i)) v) (< v (* (1+ n) (expt 2 i) (1+ n) (expt 2 i))))
           (let ((a (qsqrt v (1+ k))))
             (and (<= (* n (expt 2 i)) a) (< a (* (1+ n) (expt 2 i))) (iff (= (* n (expt 2 i)) a) (= (* n (expt 2 i) n (expt 2 i)) v)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (disable qsqrt exactp)
           :use (exact-n (:instance exact-n (n (1+ n))) (:instance exactp-cmp-qsqrt (x v) (q (* n (expt 2 i))) (n (1+ k))) (:instance exactp-cmp-qsqrt (x v) (q (* (1+ n) (expt 2 i))) (n (1+ k))))))))
(defund root-of (x h) (* (/ x (expt 2 52)) (expt 2 (* 2 h))))
; Everything in units of c = 2^(2h-112)
(local (defthm scale
  (implies (and (integerp x) (integerp z) (integerp h) (integerp e))
           (let ((g (expt 2 e)) (i (+ e h -56)) (c (expt 2 (- (* 2 h) 112))))
             (and (rationalp c) (< 0 c) (equal (root-of x h) (* (* (expt 2 60) x) c)) (equal (* (/ z g) (expt 2 i) (/ z g) (expt 2 i)) (* (* z z) c))
                  (equal (* (1+ (/ z g)) (expt 2 i) (1+ (/ z g)) (expt 2 i)) (* (* (+ z g) (+ z g)) c)) (equal (* (/ z g) (expt 2 i)) (* (+ (* 2 z) 0) (expt 2 (- h 57))))
                  (equal (* (1+ (* 2 z)) (expt 2 (- h 57))) (* (+ (/ z g) (/ 1 (* 2 g))) (expt 2 i))))))
  :rule-classes nil :hints (("Goal" :in-theory (enable root-of)))))
(local (defthm mul-iff (implies (and (rationalp a) (rationalp b) (rationalp c) (< 0 c)) (and (iff (< (* a c) (* b c)) (< a b)) (iff (<= (* a c) (* b c)) (<= a b)) (iff (equal (* a c) (* b c)) (equal a b)))) :rule-classes nil))
(local (defthm n-size (implies (and (posp z) (< z (expt 2 57)) (<= (expt 2 56) z) (natp m) (<= m 13) (integerp (/ z (gg m)))) (and (posp (/ z (gg m))) (< (/ z (gg m)) (expt 2 (+ 3 (* 4 m)))) (<= (expt 2 (+ 2 (* 4 m))) (/ z (gg m))))) :rule-classes nil
  :hints (("Goal" :in-theory (enable gg) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm e-mono (implies (and (integerp a) (integerp b) (<= a b)) (<= (expt 2 a) (expt 2 b))) :rule-classes nil))
(local (defthm expo-big (implies (and (posp n) (natp k) (<= (expt 2 k) n) (<= p k)) (<= p (expo n))) :rule-classes nil :hints (("Goal" :use ((:instance expo>= (x n) (n k)))))))
(local (defthm half-in (implies (and (posp g) (integerp n) (rationalp w) (< 0 w)) (and (rationalp (* (+ n (/ 1 (* 2 g))) w)) (< (* n w) (* (+ n (/ 1 (* 2 g))) w)) (< (* (+ n (/ 1 (* 2 g))) w) (* (1+ n) w)))) :rule-classes nil
  :hints (("Goal" :use ((:instance mul-iff (a n) (b (+ n (/ 1 (* 2 g)))) (c w)) (:instance mul-iff (b (1+ n)) (a (+ n (/ 1 (* 2 g)))) (c w)))))))
(local (defthm kinds
  (implies (and (root-cut z x p m) (integerp h) (<= 11 p) (<= (+ 3 (* 4 m)) (1- (* 2 p))))
           (let ((e (- 54 (* 4 m))) (c (expt 2 (- (* 2 h) 112))))
             (and (integerp e) (integerp (+ e h -56)) (posp (1- (* 2 p))) (equal (1+ (1- (* 2 p))) (* 2 p)) (rationalp (* (expt 2 60) x)) (rationalp (* z z)) (rationalp (* (+ z (gg m)) (+ z (gg m)))) (integerp z) (integerp x) (posp (gg m)) (natp m) (<= m 13)
                  (integerp (+ 3 (* 4 m))) (integerp (1- (* 2 p))) (rationalp (* (* (expt 2 60) x) c)) (< 0 (* (* (expt 2 60) x) c)) (rationalp (expt 2 (+ e h -56))) (< 0 (expt 2 (+ e h -56))) (natp (+ 2 (* 4 m))) (integerp (/ z (gg m))))))
  :rule-classes nil :hints (("Goal" :in-theory (enable root-cut) :use gg-facts))))
(local (defthm qs-rat (rationalp (qsqrt v n)) :rule-classes nil))
(local (defthm n-rat (implies (and (integerp n) (rationalp w)) (rationalp (* n w))) :rule-classes nil))
(local (defthm below (implies (and (<= u a) (not (equal u a)) (rationalp a) (rationalp u)) (< u a)) :rule-classes nil))
(local (defthm p-more (implies (and (integerp p) (natp m) (<= p (+ 1 (* 4 m)))) (<= p (+ 2 (* 4 m)))) :rule-classes nil))
(local (defthm lt-tr (implies (and (< a b) (<= b c)) (< a c)) :rule-classes nil))
; The root, and the number that the unit rounds, are between the same neighbours
(defthm root-between
  (implies (and (root-cut z x p m) (integerp h) (<= 11 p) (<= (+ 3 (* 4 m)) (1- (* 2 p))))
           (let* ((a (qsqrt (root-of x h) (* 2 p))) (n (/ z (gg m))) (i (+ (- 54 (* 4 m)) h -56)) (w (expt 2 i)))
             (and (posp n) (integerp i) (if (equal (* z z) (* (expt 2 60) x)) (equal a (* (+ (* 2 z) 0) (expt 2 (- h 57)))) (and (<= p (expo n)) (< (* n w) a) (< a (* (1+ n) w))))
                  (rationalp (* (1+ (* 2 z)) (expt 2 (- h 57)))) (< (* n w) (* (1+ (* 2 z)) (expt 2 (- h 57)))) (< (* (1+ (* 2 z)) (expt 2 (- h 57))) (* (1+ n) w)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(root-cut =))
           :use (kinds root-range gg-facts n-size (:instance scale (e (- 54 (* 4 m)))) (:instance e-mono (a (+ 3 (* 4 m))) (b (1- (* 2 p)))) (:instance lt-tr (a (/ z (gg m))) (b (expt 2 (+ 3 (* 4 m)))) (c (expt 2 (1- (* 2 p)))))
                 (:instance qs-between (v (root-of x h)) (n (/ z (gg m))) (k (1- (* 2 p))) (i (+ (- 54 (* 4 m)) h -56)))
                 (:instance mul-iff (a (* z z)) (b (* (expt 2 60) x)) (c (expt 2 (- (* 2 h) 112)))) (:instance mul-iff (a (* (expt 2 60) x)) (b (* (+ z (gg m)) (+ z (gg m)))) (c (expt 2 (- (* 2 h) 112))))
                 (:instance expo-big (n (/ z (gg m))) (k (+ 2 (* 4 m)))) p-more
                 (:instance below (u (* (/ z (gg m)) (expt 2 (+ (- 54 (* 4 m)) h -56)))) (a (qsqrt (root-of x h) (* 2 p))))
                 (:instance qs-rat (v (root-of x h)) (n (* 2 p))) (:instance n-rat (n (/ z (gg m))) (w (expt 2 (+ (- 54 (* 4 m)) h -56))))
                 (:instance half-in (g (gg m)) (n (/ z (gg m))) (w (expt 2 (+ (- 54 (* 4 m)) h -56))))))))

; Rounding z with a sticky bit below it is rounding the root
(local (defthm md-common-16 (implies (and (natp md) (<= md 4)) (common-mode-p (rv-mode md))) :rule-classes nil
  :hints (("Goal" :cases ((= md 0) (= md 1) (= md 2) (= md 3) (= md 4)) :in-theory (enable common-mode-p ieee-rounding-mode-p rv-mode)))))
(local (defthm pw2-6 (and (equal (pw2 6) 64) (natp 6)) :rule-classes nil))
(local (defthm round-is-k
  (implies (and (stdfmt f) (<= (prec f) 53) (integerp (prec f)) (bitp s) (natp md) (<= md 4) (posp x) (< x (expt 2 64)) (integerp i))
           (equal (rv-round (* (sg s) (* x (expt 2 i))) (rv-mode md) f) (kround s x i md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (sg) (kround jround rv-round rv-mode stdfmt prec (pw2)))
           :use (pw2-6 (:instance rv-round-is (m x) (e i)) (:instance kround-is (m x) (e i) (n 6)))))))
(local (defthm same-cell
  (implies (and (stdfmt f) (bitp s) (natp md) (<= md 4) (posp n) (integerp j) (<= (prec f) (expo n)) (rationalp a) (< (* n (expt 2 j)) a) (< a (* (1+ n) (expt 2 j))) (rationalp b) (< (* n (expt 2 j)) b) (< b (* (1+ n) (expt 2 j))))
           (equal (rv-round (* (sg s) a) (rv-mode md) f) (rv-round (* (sg s) b) (rv-mode md) f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(sg)) :use (md-common-16 (:instance rv-round-interval (mode (rv-mode md))))))))
(local (defthm sg-0 (and (equal (sg 0) 1) (bitp 0)) :rule-classes nil :hints (("Goal" :in-theory (enable sg)))))
(local (defthm one-x (implies (rationalp a) (equal (* 1 a) a)) :rule-classes nil))
(local (defthm one-k (implies (and (integerp a) (integerp i)) (and (equal (* 1 (* a (expt 2 i))) (* a (expt 2 i))) (rationalp (* a (expt 2 i))))) :rule-classes nil))
(local (defthm z-sizes (implies (and (integerp z) (<= (expt 2 56) z) (< z (expt 2 57)) (integerp h))
  (and (posp (+ (* 2 z) 0)) (posp (1+ (* 2 z))) (< (+ (* 2 z) 0) (expt 2 64)) (< (1+ (* 2 z)) (expt 2 64)) (integerp (- h 57)) (equal (+ (* 2 z) 1) (1+ (* 2 z))))) :rule-classes nil))
(local (defthm cut-prec (implies (root-cut z x p m) (and (posp p) (integerp p) (<= p 53) (integerp z))) :rule-classes nil :hints (("Goal" :in-theory (enable root-cut)))))
(defthm root-round
  (implies (and (stdfmt f) (<= 11 (prec f)) (root-cut z x (prec f) m) (integerp h) (<= (+ 3 (* 4 m)) (1- (* 2 (prec f)))) (natp md) (<= md 4))
           (equal (rv-round (qsqrt (root-of x h) (* 2 (prec f))) (rv-mode md) f) (kround 0 (+ (* 2 z) (if (equal (* z z) (* (expt 2 60) x)) 0 1)) (- h 57) md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (sg-0 z-sizes root-range (:instance root-range (p (prec f))) (:instance cut-prec (p (prec f))) (:instance root-between (p (prec f))) (:instance qs-rat (v (root-of x h)) (n (* 2 (prec f)))) (:instance one-x (a (qsqrt (root-of x h) (* 2 (prec f)))))
                 (:instance one-k (a (1+ (* 2 z))) (i (- h 57))) (:instance one-k (a (+ (* 2 z) 0)) (i (- h 57)))
                 (:instance round-is-k (s 0) (x (+ (* 2 z) 0)) (i (- h 57))) (:instance round-is-k (s 0) (x (1+ (* 2 z))) (i (- h 57)))
                 (:instance same-cell (s 0) (n (/ z (gg m))) (j (+ (- 54 (* 4 m)) h -56)) (a (qsqrt (root-of x h) (* 2 (prec f)))) (b (* (1+ (* 2 z)) (expt 2 (- h 57)))))))))
