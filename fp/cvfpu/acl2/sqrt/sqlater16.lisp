; sqlater16.lisp
;
; Purpose: From round 3 on, a round of the square root keeps the bound, for every format: the general step on the numbers in the registers
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "sqdigit16")
(local (include-book "arithmetic-5/top" :dir :system))

; r is the remainder with its sign, e the estimate of its size, b the table row, s the root so far, w the weight of the digit
(defund near (r s g) (and (<= (* 100 r) (+ (* 30 s) (* 9 g))) (<= (+ (* -30 s) (* 9 g)) (* 100 r)) (<= (expt 2 56) s) (<= s (expt 2 57)) (implies (equal s (expt 2 56)) (<= 0 r)) (implies (equal s (expt 2 57)) (< r 0))))
(defund new-rem (r s q w) (- (* 16 r) (/ (* q (+ (* 2 s) (* q w))) 4)))

(local (defthm end-low (implies (and (integerp s) (posp w) (integerp (/ s (* 16 w))) (integerp (/ (expt 2 56) (* 16 w))) (< (expt 2 56) s)) (<= (+ (expt 2 56) (* 16 w)) s)) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (integerp a) (integerp b) (posp g) (< (* a g) (* b g))) (<= (+ (* a g) g) (* b g)))) (a (/ (expt 2 56) (* 16 w))) (b (/ s (* 16 w))) (g (* 16 w))))))))
(local (defthm end-high (implies (and (integerp s) (posp w) (integerp (/ s (* 16 w))) (integerp (/ (expt 2 57) (* 16 w))) (< s (expt 2 57))) (<= (+ s (* 16 w)) (expt 2 57))) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (integerp a) (integerp b) (posp g) (< (* a g) (* b g))) (<= (+ (* a g) g) (* b g)))) (b (/ (expt 2 57) (* 16 w))) (a (/ s (* 16 w))) (g (* 16 w))))))))
(local (defthm m-range (implies (and (natp m) (<= m 9) (posp w)) (and (<= 0 (* m w)) (<= (* m w) (* 9 w)) (integerp (* m w)) (implies (< 0 m) (< 0 (* m w))))) :rule-classes nil
  :hints (("Goal" :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9))))))
; The ends of the range: the new root stays between 2^56 and 2^57, and at an end the remainder has the right sign
(local (defthm lin-pos
  (implies (and (near r s g) (<= 0 r) (rationalp s) (rationalp r) (rationalp mw) (rationalp w) (< 0 w) (equal g (* 16 w)) (<= 0 mw) (<= mw (* 9 w)) (implies (< s (expt 2 57)) (<= (+ s g) (expt 2 57))))
           (and (<= (expt 2 56) (+ s mw)) (< (+ s mw) (expt 2 57)) (implies (equal (+ s mw) (expt 2 56)) (equal mw 0))))
  :rule-classes nil :hints (("Goal" :in-theory (enable near)))))
(local (defthm lin-neg
  (implies (and (near r s g) (< r 0) (rationalp s) (rationalp r) (rationalp mw) (rationalp w) (< 0 w) (equal g (* 16 w)) (<= 0 mw) (<= mw (* 9 w)) (implies (< (expt 2 56) s) (<= (+ (expt 2 56) g) s)))
           (and (< (expt 2 56) (- s mw)) (<= (- s mw) (expt 2 57)) (implies (equal (- s mw) (expt 2 57)) (equal mw 0))))
  :rule-classes nil :hints (("Goal" :in-theory (enable near)))))
(local (defthm types (implies (and (integerp s) (integerp r) (posp w) (integerp (* m w))) (and (rationalp s) (rationalp r) (rationalp w) (< 0 w) (rationalp (* m w)))) :rule-classes nil))
(local (defthm new-range-pos
  (implies (and (near r s (* 16 w)) (<= 0 r) (integerp s) (posp w) (integerp (/ s (* 16 w))) (integerp (/ (expt 2 57) (* 16 w))) (natp m) (<= m 9) (integerp r))
           (let ((t1 (+ s (* m w)))) (and (<= (expt 2 56) t1) (< t1 (expt 2 57)) (implies (equal t1 (expt 2 56)) (equal (* m w) 0)))))
  :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (types end-high m-range (:instance lin-pos (g (* 16 w)) (mw (* m w))))))))
(local (defthm new-range-neg
  (implies (and (near r s (* 16 w)) (< r 0) (integerp s) (posp w) (integerp (/ s (* 16 w))) (integerp (/ (expt 2 56) (* 16 w))) (natp m) (<= m 9) (integerp r))
           (let ((t1 (- s (* m w)))) (and (< (expt 2 56) t1) (<= t1 (expt 2 57)) (implies (equal t1 (expt 2 57)) (equal (* m w) 0)))))
  :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (types end-low m-range (:instance lin-neg (g (* 16 w)) (mw (* m w))))))))
(local (defthm m-zero (implies (and (natp m) (posp w) (equal (* m w) 0)) (equal m 0)) :rule-classes nil))
(local (defthm pos-form (implies (and (acl2-numberp r) (acl2-numberp s) (acl2-numberp m) (acl2-numberp w)) (equal (- (* 16 r) (+ (* m (/ s 2)) (* m m (/ w 4)))) (new-rem r s m w))) :rule-classes nil :hints (("Goal" :in-theory (enable new-rem)))))
(local (defthm neg-form (implies (and (acl2-numberp r) (acl2-numberp s) (acl2-numberp m) (acl2-numberp w)) (equal (+ (* -16 (- r)) (- (* m (/ s 2)) (* m m (/ w 4)))) (new-rem r s (- m) w))) :rule-classes nil :hints (("Goal" :in-theory (enable new-rem)))))
(local (defthm zero-rem (equal (new-rem r s 0 w) (* 16 r)) :rule-classes nil :hints (("Goal" :in-theory (enable new-rem)))))
(defund later-hyp (r s b e w)
  (and (integerp r) (integerp s) (posp w) (<= (* 8 w) (expt 2 45)) (integerp (/ s (* 16 w))) (integerp (/ (expt 2 56) (* 16 w))) (integerp (/ (expt 2 57) (* 16 w)))
       (natp b) (<= 64 b) (<= b 128) (natp e) (<= (* (expt 2 45) e) (abs r)) (<= (abs r) (* (expt 2 45) (1+ e)))
       (<= (* (expt 2 50) b) s) (if (equal b 128) (equal s (expt 2 57)) (<= (+ s (* 16 w)) (* (expt 2 50) (1+ b))))))
(local (defthm later-pos
  (implies (and (later-hyp r s b e w) (<= 0 r) (near r s (* 16 w))) (let ((m (sq-digit b e))) (and (natp m) (<= m 9) (near (new-rem r s m w) (+ s (* m w)) w))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (later-hyp near cell-ends cell-pos) (new-rem))
           :use (sq-contains (:instance new-range-pos (m (sq-digit b e))) (:instance m-zero (m (sq-digit b e))) (:instance pos-form (m (sq-digit b e))) zero-rem)))))
(local (defthm later-neg
  (implies (and (later-hyp r s b e w) (< r 0) (near r s (* 16 w))) (let ((m (sq-digit b e))) (and (natp m) (<= m 9) (near (new-rem r s (- m) w) (- s (* m w)) w))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (later-hyp near cell-ends cell-neg) (new-rem))
           :use ((:instance sq-contains (r (- r))) (:instance new-range-neg (m (sq-digit b e))) (:instance m-zero (m (sq-digit b e))) (:instance neg-form (m (sq-digit b e))) zero-rem)))))
(defthm later-round
  (implies (and (later-hyp r s b e w) (near r s (* 16 w)))
           (let* ((m (sq-digit b e)) (q (if (< r 0) (- m) m))) (and (natp m) (<= m 9) (near (new-rem r s q w) (+ s (* q w)) w))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :cases ((< r 0)) :in-theory (disable near new-rem later-hyp) :use (later-pos later-neg))))
