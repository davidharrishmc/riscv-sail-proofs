; quot16.lisp
;
; Purpose: The digits of a radix-16 division give what the unit relies on, and rounding them gives the specified quotient
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "r16")
(include-book "karith")
(local (include-book "arithmetic-5/top" :dir :system))

; An exact quotient of two numbers has no more significant bits than the first one
(local (defun halve (k n) (if (zp k) n (halve (1- k) (/ n 2)))))
(local (defthm odd-half (implies (and (integerp a) (not (integerp (/ a 2)))) (integerp (/ (1- a) 2))) :rule-classes nil
  :hints (("Goal" :cases ((= (mod a 2) 0) (= (mod a 2) 1))))))
(local (defthm odd-times (implies (and (integerp z) (integerp n) (integerp c) (not (integerp (/ z 2))) (equal (* z n) (* 2 c))) (integerp (/ n 2))) :rule-classes nil
  :hints (("Goal" :use ((:instance odd-half (a z)) (:instance (:theorem (implies (and (integerp a) (integerp b) (integerp c)) (integerp (- c (* a b))))) (a (/ (1- z) 2)) (b n)))))))
(local (defthm odd-part
  (implies (and (natp k) (posp z) (not (integerp (/ z 2))) (posp n) (posp c) (equal (* z n) (* (expt 2 k) c))) (<= z c))
  :rule-classes nil
  :hints (("Goal" :induct (halve k n))
          ("Subgoal *1/2" :use ((:instance odd-times (c (* (expt 2 (1- k)) c)))))
          ("Subgoal *1/1" :nonlinearp t))))
(local (defun halve3 (s k z) (if (zp s) (list k z) (halve3 (1- s) (1- k) (/ z 2)))))
(local (defthm e-step (implies (integerp n) (equal (expt 2 n) (* 2 (expt 2 (1- n))))) :rule-classes nil))
(local (defthm e-pos (implies (integerp n) (and (rationalp (expt 2 n)) (< 0 (expt 2 n)))) :rule-classes nil))
(local (defthm e-mono (implies (and (integerp a) (integerp b) (<= a b)) (<= (expt 2 a) (expt 2 b))) :rule-classes nil))
(local (defthm lt-chain (implies (and (<= z c) (< c a) (<= a b) (<= b z)) nil) :rule-classes nil))
(local (defthm is-even
  (implies (and (posp s) (natp k) (posp p) (posp z) (posp n) (posp c) (< c (expt 2 p)) (<= (expt 2 (+ s p -1)) z) (equal (* z n) (* (expt 2 k) c))) (integerp (/ z 2)))
  :rule-classes nil
  :hints (("Goal" :in-theory (union-theories (theory 'minimal-theory) '(posp natp)) :cases ((integerp (/ z 2)))
           :use (odd-part (:instance e-mono (a p) (b (+ s p -1))) (:instance lt-chain (a (expt 2 p)) (b (expt 2 (+ s p -1)))) (:instance (:theorem (implies (and (posp s) (posp p)) (and (integerp p) (integerp (+ s p -1)) (<= p (+ s p -1)))))))))))
(local (defthm k-pos
  (implies (and (posp s) (natp k) (posp p) (posp z) (posp n) (posp c) (< c (expt 2 p)) (<= (expt 2 (+ s p -1)) z) (equal (* z n) (* (expt 2 k) c))) (posp k))
  :rule-classes nil
  :hints (("Goal" :cases ((= k 0)) :use ((:instance e-mono (a p) (b (+ s p -1))))) ("Subgoal 1" :nonlinearp t))))
(local (defthm half-step
  (implies (and (posp s) (posp k) (posp p) (integerp (/ z 2)) (posp z) (<= (expt 2 (+ s p -1)) z) (equal (* z n) (* (expt 2 k) c)) (acl2-numberp n) (acl2-numberp c))
           (and (natp (1- s)) (natp (1- k)) (posp (/ z 2)) (<= (expt 2 (+ (1- s) p -1)) (/ z 2)) (equal (* (/ z 2) n) (* (expt 2 (1- k)) c)) (equal (/ (/ z 2) (expt 2 (1- s))) (/ z (expt 2 s)))))
  :rule-classes nil
  :hints (("Goal" :use ((:instance e-step (n k)) (:instance e-step (n s)) (:instance e-step (n (+ s p -1))))))))
(defthm exact-bits
  (implies (and (natp s) (natp k) (posp p) (posp z) (posp n) (posp c) (< c (expt 2 p)) (<= (expt 2 (+ s p -1)) z) (equal (* z n) (* (expt 2 k) c)))
           (integerp (/ z (expt 2 s))))
  :rule-classes nil
  :hints (("Goal" :induct (halve3 s k z) :in-theory (union-theories (theory 'minimal-theory) '((:induction halve3) posp natp zp (:type-prescription expt) (:e expt))))
          ("Subgoal *1/2" :use (is-even k-pos half-step (:instance (:theorem (implies (posp n) (acl2-numberp n)))) (:instance (:theorem (implies (posp c) (acl2-numberp c))))))
          ("Subgoal *1/1" :use ((:instance (:theorem (implies (and (integerp z) (equal s 0)) (integerp (/ z (expt 2 s))))))))))

; The quotient of two numbers n1 and n2 of p bits with the top bit set, in units of 2^-56, cut off after the digits of rounds 0 to m: z <= 2^56 n1 / n2 < z + g
(defund gg (m) (expt 2 (- 54 (* 4 m))))
(defund cut-ok (z n1 n2 p m)
  (and (posp p) (<= p 53) (natp m) (<= m 13) (posp n1) (posp n2) (<= (expt 2 (1- p)) n1) (< n1 (expt 2 p)) (<= (expt 2 (1- p)) n2) (< n2 (expt 2 p))
       (integerp z) (integerp (/ z (gg m))) (<= (* z n2) (* (expt 2 56) n1)) (< (* (expt 2 56) n1) (* (+ z (gg m)) n2))
       (or (equal (* z n2) (* (expt 2 56) n1)) (<= p (+ 1 (* 4 m))))))
(local (defthm tr-lt (implies (and (rationalp a) (rationalp b) (rationalp u) (posp n) (<= (* a n) u) (< u (* b n))) (< a b)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm tr-lt2 (implies (and (rationalp a) (rationalp b) (rationalp u) (posp n) (< (* a n) u) (<= u (* b n))) (< a b)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm tr-le (implies (and (rationalp a) (rationalp b) (rationalp u) (posp n) (<= (* a n) u) (<= u (* b n))) (<= a b)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm grid-1 (implies (and (integerp a) (integerp z) (posp g) (< (* a g) (+ (* z g) g))) (<= a z)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm grid (implies (and (posp g) (rationalp a) (rationalp z) (integerp (/ a g)) (integerp (/ z g)) (< a (+ z g))) (<= a z)) :rule-classes nil
  :hints (("Goal" :use ((:instance grid-1 (a (/ a g)) (z (/ z g))) (:instance (:theorem (implies (and (posp g) (rationalp a)) (equal (* (/ a g) g) a)))))))))
(local (defthm gg-facts
  (implies (and (natp m) (<= m 13)) (and (posp (gg m)) (integerp (/ (expt 2 55) (gg m))) (integerp (/ (expt 2 56) (gg m)))))
  :rule-classes nil :hints (("Goal" :in-theory (enable gg) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm gg-p
  (implies (and (natp m) (<= m 13) (posp p) (<= p (+ 1 (* 4 m)))) (integerp (/ (+ (expt 2 56) (expt 2 (- 56 p))) (gg m))))
  :rule-classes nil :hints (("Goal" :in-theory (enable gg) :use (gg-facts (:instance (:theorem (implies (natp n) (integerp (expt 2 n)))) (n (- (+ 2 (* 4 m)) p))))))))
; With k = e * p2, where p2 is 2^p
(local (defthm u-low (implies (and (rationalp k) (< 0 k) (posp n1) (posp n2) (< n2 (* 2 n1))) (<= (* (/ k 2) n2) (* k n1))) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm mul-le (implies (and (rationalp c) (<= 0 c) (rationalp a) (rationalp b) (<= a b)) (<= (* c a) (* c b))) :rule-classes nil))
(local (defthm mul-lt (implies (and (rationalp c) (< 0 c) (rationalp a) (rationalp b) (< a b)) (< (* c a) (* c b))) :rule-classes nil))
(local (defthm v-1 (implies (and (integerp p2) (<= 2 p2) (posp n1) (<= (1+ n1) p2)) (<= (* p2 n1) (* (1- p2) p2))) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm v-2 (implies (and (integerp p2) (<= 2 p2) (posp n2) (<= p2 (* 2 n2))) (<= (* (1- p2) p2) (* (1- p2) (* 2 n2)))) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm v-high (implies (and (integerp p2) (<= 2 p2) (posp n1) (posp n2) (<= (1+ n1) p2) (<= p2 (* 2 n2))) (<= (* p2 n1) (* (1- p2) (* 2 n2)))) :rule-classes nil
  :hints (("Goal" :in-theory (theory 'minimal-theory) :use (v-1 v-2 (:instance (:theorem (implies (and (<= a b) (<= b c)) (<= a c))) (a (* p2 n1)) (b (* (1- p2) p2)) (c (* (1- p2) (* 2 n2)))))))))
(local (defthm v-above (implies (and (posp p2) (posp n1) (posp n2) (< n2 p2) (<= (1+ n2) n1)) (<= (+ (* p2 n2) n2) (* p2 n1))) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm v-below (implies (and (posp p2) (posp n1) (posp n2) (< n2 p2) (<= (1+ n1) n2)) (< (* p2 n1) (- (* p2 n2) n2))) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm u-high (implies (and (rationalp e) (< 0 e) (integerp p2) (<= 2 p2) (posp n1) (posp n2) (<= (1+ n1) p2) (<= p2 (* 2 n2))) (<= (* (* e p2) n1) (* (- (* 2 (* e p2)) (* 2 e)) n2))) :rule-classes nil
  :hints (("Goal" :use (v-high (:instance mul-le (c e) (a (* p2 n1)) (b (* (1- p2) (* 2 n2)))))))))
(local (defthm u-above (implies (and (rationalp e) (< 0 e) (posp p2) (posp n1) (posp n2) (< n2 p2) (<= (1+ n2) n1)) (<= (* (+ (* e p2) e) n2) (* (* e p2) n1))) :rule-classes nil
  :hints (("Goal" :use (v-above (:instance mul-le (c e) (a (+ (* p2 n2) n2)) (b (* p2 n1))))))))
(local (defthm u-below (implies (and (rationalp e) (< 0 e) (posp p2) (posp n1) (posp n2) (< n2 p2) (<= (1+ n1) n2)) (< (* (* e p2) n1) (* (- (* e p2) e) n2))) :rule-classes nil
  :hints (("Goal" :use (v-below (:instance mul-lt (c e) (a (* p2 n1)) (b (- (* p2 n2) n2))))))))
(local (defthm pows (implies (posp p) (and (posp (expt 2 p)) (<= 2 (expt 2 p)) (equal (expt 2 p) (* 2 (expt 2 (1- p)))) (rationalp (expt 2 (- 56 p))) (< 0 (expt 2 (- 56 p))) (equal (* (expt 2 (- 56 p)) (expt 2 p)) (expt 2 56)) (equal (expt 2 (- 57 p)) (* 2 (expt 2 (- 56 p))))))
  :rule-classes nil :hints (("Goal" :use ((:instance (:theorem (implies (natp n) (posp (expt 2 n)))) (n p)) (:instance (:theorem (implies (natp n) (posp (expt 2 n)))) (n (1- p))))))))
(local (defthm types (implies (and (posp n1) (posp n2) (integerp z) (posp g) (rationalp e))
  (and (rationalp z) (rationalp n1) (rationalp (* (expt 2 56) n1)) (rationalp (+ z g)) (rationalp (expt 2 55)) (rationalp (expt 2 56)) (rationalp (+ (expt 2 56) e)) (rationalp (- (expt 2 56) e)) (rationalp (- (expt 2 57) (* 2 e)))
       (equal (expt 2 57) (* 2 (expt 2 56))) (equal (expt 2 55) (/ (expt 2 56) 2)) (< 0 (expt 2 56)))) :rule-classes nil))
(local (defthm ints-lt (implies (and (integerp a) (integerp b)) (iff (< a b) (<= (1+ a) b))) :rule-classes nil))
(local (defthm two-n (implies (and (rationalp h) (<= h n1) (< n2 (* 2 h)) (rationalp n1) (rationalp n2)) (< n2 (* 2 n1))) :rule-classes nil))
(defthm z-low (implies (cut-ok z n1 n2 p m) (<= (expt 2 55) z)) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok))
           :use (gg-facts pows (:instance types (g (gg m)) (e (expt 2 (- 56 p)))) (:instance two-n (h (expt 2 (1- p)))) (:instance u-low (k (expt 2 56)))
                 (:instance tr-lt (a (expt 2 55)) (b (+ z (gg m))) (u (* (expt 2 56) n1)) (n n2)) (:instance grid (a (expt 2 55)) (g (gg m)))))))

(defthm z-high
  (implies (cut-ok z n1 n2 p m)
           (and (<= z (- (expt 2 57) (expt 2 (- 57 p)))) (implies (not (equal (* z n2) (* (expt 2 56) n1))) (< z (- (expt 2 57) (expt 2 (- 57 p)))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok posp))
           :use (gg-facts pows (:instance types (g (gg m)) (e (expt 2 (- 56 p)))) (:instance u-high (e (expt 2 (- 56 p))) (p2 (expt 2 p))) (:instance ints-lt (a n1) (b (expt 2 p)))
                 (:instance (:theorem (implies (and (<= h n2) (equal p2 (* 2 h)) (rationalp n2) (rationalp h)) (<= p2 (* 2 n2)))) (h (expt 2 (1- p))) (p2 (expt 2 p)))
                 (:instance (:theorem (implies (and (rationalp a) (rationalp b) (<= a b) (not (equal a b))) (< a b))) (a (* z n2)) (b (* (expt 2 56) n1))) (:instance (:theorem (implies (and (integerp z) (integerp n)) (rationalp (* z n)))) (n n2))
                 (:instance tr-le (a z) (b (- (expt 2 57) (* 2 (expt 2 (- 56 p))))) (u (* (expt 2 56) n1)) (n n2)) (:instance tr-lt2 (a z) (b (- (expt 2 57) (* 2 (expt 2 (- 56 p))))) (u (* (expt 2 56) n1)) (n n2))))))
; What cut-ok says, and the numbers that go with it, as facts without conditions
(local (defthm cut-facts (implies (cut-ok z n1 n2 p m)
    (and (posp n1) (posp n2) (posp (gg m)) (rationalp z) (rationalp (+ z (gg m))) (rationalp (expt 2 56)) (rationalp (* (expt 2 56) n1)) (rationalp (+ (expt 2 56) (expt 2 (- 56 p)))) (rationalp (- (expt 2 56) (expt 2 (- 56 p)))) (<= (* z n2) (* (expt 2 56) n1)) (< (* (expt 2 56) n1) (* (+ z (gg m)) n2)) (integerp (/ z (gg m))) (integerp (/ (expt 2 56) (gg m)))))
  :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (enable cut-ok) :use (gg-facts pows)))))
(local (defthm cut-grid (implies (and (cut-ok z n1 n2 p m) (not (equal (* z n2) (* (expt 2 56) n1)))) (integerp (/ (+ (expt 2 56) (expt 2 (- 56 p))) (gg m)))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok)) :use gg-p))))
(local (defthm cut-above (implies (and (cut-ok z n1 n2 p m) (< n2 n1)) (<= (* (+ (expt 2 56) (expt 2 (- 56 p))) n2) (* (expt 2 56) n1))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok posp)) :use (pows (:instance ints-lt (a n2) (b n1)) (:instance u-above (e (expt 2 (- 56 p))) (p2 (expt 2 p))))))))
(local (defthm cut-below (implies (and (cut-ok z n1 n2 p m) (< n1 n2)) (< (* (expt 2 56) n1) (* (- (expt 2 56) (expt 2 (- 56 p))) n2))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok posp)) :use (pows (:instance ints-lt (a n1) (b n2)) (:instance u-below (e (expt 2 (- 56 p))) (p2 (expt 2 p))))))))
(local (defthm z-eq-1 (implies (and (cut-ok z n1 n2 p m) (equal n1 n2)) (<= z (expt 2 56))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (cut-facts (:instance tr-le (a z) (b (expt 2 56)) (u (* (expt 2 56) n1)) (n n2)) (:instance (:theorem (<= x x)) (x (* (expt 2 56) n2))))))))
(local (defthm z-eq-2 (implies (and (cut-ok z n1 n2 p m) (equal n1 n2)) (<= (expt 2 56) z)) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (cut-facts (:instance tr-lt (a (expt 2 56)) (b (+ z (gg m))) (u (* (expt 2 56) n1)) (n n2)) (:instance grid (a (expt 2 56)) (g (gg m))) (:instance (:theorem (<= x x)) (x (* (expt 2 56) n2))))))))
(local (defthm z-equal (implies (and (cut-ok z n1 n2 p m) (equal n1 n2)) (and (equal z (expt 2 56)) (equal (* z n2) (* (expt 2 56) n1)))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (cut-facts z-eq-1 z-eq-2 (:instance (:theorem (implies (and (<= a b) (<= b a) (rationalp a) (rationalp b)) (equal a b))) (a z) (b (expt 2 56))))))))
(local (defthm z-ab-1 (implies (and (cut-ok z n1 n2 p m) (< n2 n1) (equal (* z n2) (* (expt 2 56) n1))) (<= (+ (expt 2 56) (expt 2 (- 56 p))) z)) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (cut-facts cut-above (:instance tr-le (a (+ (expt 2 56) (expt 2 (- 56 p)))) (b z) (u (* (expt 2 56) n1)) (n n2)) (:instance (:theorem (<= x x)) (x (* (expt 2 56) n1))))))))
(local (defthm z-ab-2 (implies (and (cut-ok z n1 n2 p m) (< n2 n1) (not (equal (* z n2) (* (expt 2 56) n1)))) (<= (+ (expt 2 56) (expt 2 (- 56 p))) z)) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (cut-facts cut-above cut-grid (:instance tr-lt (a (+ (expt 2 56) (expt 2 (- 56 p)))) (b (+ z (gg m))) (u (* (expt 2 56) n1)) (n n2)) (:instance grid (a (+ (expt 2 56) (expt 2 (- 56 p)))) (g (gg m))))))))
(local (defthm z-above (implies (and (cut-ok z n1 n2 p m) (< n2 n1)) (<= (+ (expt 2 56) (expt 2 (- 56 p))) z)) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (z-ab-1 z-ab-2)))))
(local (defthm z-below (implies (and (cut-ok z n1 n2 p m) (< n1 n2)) (< z (- (expt 2 56) (expt 2 (- 56 p))))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (cut-facts cut-below (:instance tr-lt (a z) (b (- (expt 2 56) (expt 2 (- 56 p)))) (u (* (expt 2 56) n1)) (n n2)))))))
(local (defthm three-ways (implies (and (posp a) (posp b)) (or (equal a b) (< a b) (< b a))) :rule-classes nil))
(local (defthm cut-posp (implies (cut-ok z n1 n2 p m) (and (posp n1) (posp n2))) :rule-classes nil :hints (("Goal" :in-theory (enable cut-ok)))))
(defthm z-near-1
  (implies (cut-ok z n1 n2 p m)
           (or (and (equal z (expt 2 56)) (equal (* z n2) (* (expt 2 56) n1))) (<= (+ (expt 2 56) (expt 2 (- 56 p))) z) (< z (- (expt 2 56) (expt 2 (- 56 p))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (z-equal z-above z-below (:instance three-ways (a n1) (b n2)) cut-posp))
          ))
(defthm z-exact
  (implies (and (cut-ok z n1 n2 p m) (equal (* z n2) (* (expt 2 56) n1))) (integerp (/ z (expt 2 (- (if (<= (expt 2 56) z) 57 56) p)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable cut-ok) :use (z-low (:instance exact-bits (k 56) (n n2) (c n1) (s (- 57 p))) (:instance exact-bits (k 56) (n n2) (c n1) (s (- 56 p)))))))

; Rounding z with a sticky bit below it is rounding the quotient n1 / n2
(local (defthm md-common-16 (implies (and (natp md) (<= md 4)) (common-mode-p (rv-mode md))) :rule-classes nil
  :hints (("Goal" :cases ((= md 0) (= md 1) (= md 2) (= md 3) (= md 4)) :in-theory (enable common-mode-p ieee-rounding-mode-p rv-mode)))))
(local (defthm n-big (implies (and (natp m) (<= m 13) (integerp z) (integerp (/ z (gg m))) (<= (expt 2 55) z)) (and (posp (/ z (gg m))) (<= (expt 2 (+ 1 (* 4 m))) (/ z (gg m))))) :rule-classes nil
  :hints (("Goal" :in-theory (enable gg) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm expo-big (implies (and (posp n) (natp k) (<= (expt 2 k) n) (<= p k)) (<= p (expo n))) :rule-classes nil :hints (("Goal" :use ((:instance expo>= (x n) (n k)))))))
(defund quot-e (n1 n2 e) (* (/ n1 n2) (expt 2 e)))
(local (defthm scale-eq (implies (and (posp n1) (posp n2) (integerp z) (integerp e) (equal (* z n2) (* (expt 2 56) n1))) (equal (quot-e n1 n2 e) (* (+ (* 2 z) 0) (expt 2 (- e 57))))) :rule-classes nil
  :hints (("Goal" :in-theory (enable quot-e) :use ((:instance (:theorem (implies (and (posp n2) (rationalp z) (rationalp u) (equal (* z n2) u)) (equal (/ u n2) z))) (u (* (expt 2 56) n1))))))))
(local (defthm scale-lt-1 (implies (and (posp n1) (posp n2) (integerp z) (integerp h) (< (* z n2) (* (expt 2 56) n1)) (< (* (expt 2 56) n1) (* h n2))) (and (< z (* (expt 2 56) (/ n1 n2))) (< (* (expt 2 56) (/ n1 n2)) h))) :rule-classes nil
  :hints (("Goal" :use ((:instance tr-lt2 (a z) (b (* (expt 2 56) (/ n1 n2))) (u (* (expt 2 56) n1)) (n n2)) (:instance tr-lt (a (* (expt 2 56) (/ n1 n2))) (b h) (u (* (expt 2 56) n1)) (n n2)))))))
(local (defthm in-w
  (implies (and (integerp e) (natp m) (posp n1) (posp n2) (integerp z))
           (let ((w (expt 2 (- e 56))) (n (/ z (gg m))) (j (- (- e 2) (* 4 m))))
             (and (rationalp w) (< 0 w) (equal (* n (expt 2 j)) (* w z)) (equal (* (1+ n) (expt 2 j)) (* w (+ z (gg m)))) (equal (quot-e n1 n2 e) (* w (* (expt 2 56) (/ n1 n2))))
                  (equal (* (1+ (* 2 z)) (expt 2 (- e 57))) (* w (+ z 1/2))))))
  :rule-classes nil :hints (("Goal" :in-theory (enable gg quot-e)))))
(local (defthm half-types (implies (and (integerp z) (posp g) (posp n1) (posp n2) (rationalp w))
  (and (rationalp z) (rationalp (+ z g)) (integerp (+ z g)) (rationalp (+ z 1/2)) (< z (+ z 1/2)) (< (+ z 1/2) (+ z g)) (rationalp (* (expt 2 56) (/ n1 n2))) (rationalp (* w (+ z 1/2))) (rationalp (* w (* (expt 2 56) (/ n1 n2)))))) :rule-classes nil))
(local (defthm scale-lt (implies (and (posp n1) (posp n2) (integerp z) (integerp e) (natp m) (<= m 13) (< (* z n2) (* (expt 2 56) n1)) (< (* (expt 2 56) n1) (* (+ z (gg m)) n2)))
     (let ((n (/ z (gg m))) (j (- (- e 2) (* 4 m))))
       (and (rationalp (quot-e n1 n2 e)) (< (* n (expt 2 j)) (quot-e n1 n2 e)) (< (quot-e n1 n2 e) (* (1+ n) (expt 2 j)))
            (rationalp (* (1+ (* 2 z)) (expt 2 (- e 57)))) (< (* n (expt 2 j)) (* (1+ (* 2 z)) (expt 2 (- e 57)))) (< (* (1+ (* 2 z)) (expt 2 (- e 57))) (* (1+ n) (expt 2 j)))))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (gg-facts in-w (:instance half-types (g (gg m)) (w (expt 2 (- e 56)))) (:instance scale-lt-1 (h (+ z (gg m))))
                 (:instance mul-lt (c (expt 2 (- e 56))) (a z) (b (* (expt 2 56) (/ n1 n2)))) (:instance mul-lt (c (expt 2 (- e 56))) (b (+ z (gg m))) (a (* (expt 2 56) (/ n1 n2))))
                 (:instance mul-lt (c (expt 2 (- e 56))) (a z) (b (+ z 1/2))) (:instance mul-lt (c (expt 2 (- e 56))) (b (+ z (gg m))) (a (+ z 1/2))))))))
(defund sg (s) (if (= s 1) -1 1))
(local (defthm pw2-6 (and (equal (pw2 6) 64) (natp 6)) :rule-classes nil))
(local (defthm round-is-k
  (implies (and (stdfmt f) (<= (prec f) 53) (integerp (prec f)) (bitp s) (natp md) (<= md 4) (posp x) (< x (expt 2 64)) (integerp i))
           (equal (rv-round (* (sg s) (* x (expt 2 i))) (rv-mode md) f) (kround s x i md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (sg) (kround jround rv-round rv-mode stdfmt prec (pw2)))
           :use (pw2-6 (:instance rv-round-is (m x) (e i)) (:instance kround-is (m x) (e i) (n 6)))))))
(local (defthm cut-prec (implies (cut-ok z n1 n2 p m) (and (posp p) (integerp p) (<= p 53) (natp m) (<= m 13) (integerp z) (posp n1) (posp n2) (integerp (/ z (gg m))) (<= (* z n2) (* (expt 2 56) n1)) (< (* (expt 2 56) n1) (* (+ z (gg m)) n2)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable cut-ok)))))
(local (defthm cut-long (implies (and (cut-ok z n1 n2 p m) (not (equal (* z n2) (* (expt 2 56) n1)))) (and (<= p (+ 1 (* 4 m))) (natp (+ 1 (* 4 m))) (< (* z n2) (* (expt 2 56) n1)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable cut-ok)))))
(local (defthm z-sizes (implies (and (integerp z) (<= (expt 2 55) z) (< z (expt 2 57)) (integerp e))
  (and (posp (+ (* 2 z) 0)) (posp (1+ (* 2 z))) (< (+ (* 2 z) 0) (expt 2 64)) (< (1+ (* 2 z)) (expt 2 64)) (integerp (- e 57)) (equal (+ (* 2 z) 1) (1+ (* 2 z))))) :rule-classes nil))
(local (defthm quot-round-0
  (implies (and (stdfmt f) (cut-ok z n1 n2 (prec f) m) (integerp e) (bitp s) (natp md) (<= md 4) (< z (expt 2 57)) (equal (* z n2) (* (expt 2 56) n1)))
           (equal (rv-round (* (sg s) (quot-e n1 n2 e)) (rv-mode md) f) (kround s (+ (* 2 z) 0) (- e 57) md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (scale-eq z-sizes (:instance z-low (p (prec f))) (:instance cut-prec (p (prec f))) (:instance round-is-k (x (+ (* 2 z) 0)) (i (- e 57))))))))
(local (defthm e-types (implies (and (integerp e) (natp m)) (integerp (- (- e 2) (* 4 m)))) :rule-classes nil))
(local (defthm same-cell
  (implies (and (stdfmt f) (bitp s) (natp md) (<= md 4) (posp n) (integerp j) (<= (prec f) (expo n)) (rationalp a) (< (* n (expt 2 j)) a) (< a (* (1+ n) (expt 2 j))) (rationalp b) (< (* n (expt 2 j)) b) (< b (* (1+ n) (expt 2 j))))
           (equal (rv-round (* (sg s) a) (rv-mode md) f) (rv-round (* (sg s) b) (rv-mode md) f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(sg)) :use (md-common-16 (:instance rv-round-interval (mode (rv-mode md))))))))
(local (defthm quot-round-1
  (implies (and (stdfmt f) (cut-ok z n1 n2 (prec f) m) (integerp e) (bitp s) (natp md) (<= md 4) (< z (expt 2 57)) (not (equal (* z n2) (* (expt 2 56) n1))))
           (equal (rv-round (* (sg s) (quot-e n1 n2 e)) (rv-mode md) f) (kround s (+ (* 2 z) 1) (- e 57) md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (scale-lt z-sizes n-big e-types (:instance z-low (p (prec f))) (:instance cut-prec (p (prec f))) (:instance cut-long (p (prec f)))
                 (:instance expo-big (n (/ z (gg m))) (k (+ 1 (* 4 m))) (p (prec f))) (:instance round-is-k (x (1+ (* 2 z))) (i (- e 57)))
                 (:instance same-cell (n (/ z (gg m))) (j (- (- e 2) (* 4 m))) (a (quot-e n1 n2 e)) (b (* (1+ (* 2 z)) (expt 2 (- e 57))))))))))
(defthm quot-round
  (implies (and (stdfmt f) (cut-ok z n1 n2 (prec f) m) (integerp e) (bitp s) (natp md) (<= md 4) (< z (expt 2 57)))
           (equal (rv-round (* (sg s) (quot-e n1 n2 e)) (rv-mode md) f) (kround s (+ (* 2 z) (if (equal (* z n2) (* (expt 2 56) n1)) 0 1)) (- e 57) md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (quot-round-0 quot-round-1))))
