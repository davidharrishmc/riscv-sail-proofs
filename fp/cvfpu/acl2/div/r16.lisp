; r16.lisp
;
; Purpose: Radix-16 division on integers: one round keeps the invariant, and the last remainder gives the quotient rounded down
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(local (include-book "arithmetic-5/top" :dir :system))

; The weight of digit j, in units of the last bit of the 58-bit quotient register
(defund wt (j) (expt 2 (- 54 (* 4 j))))

; Before round j: R is the remainder, Q the quotient so far, X the dividend and D the divisor.
; The equation is exact, and digits up to 9 can still make up 9/15 of the divisor.
(defund r16-inv (j r q x d)
  (and (integerp r) (integerp q)
       (equal (* 16 (wt j) r) (- (* (expt 2 58) x) (* q d)))
       (<= (* 5 r) (* 3 d)) (<= (* -3 d) (* 5 r))
       (integerp (/ q (* 16 (wt j))))))

(defthm wt-step (implies (natp j) (equal (wt j) (* 16 (wt (1+ j))))) :rule-classes nil :hints (("Goal" :in-theory (enable wt))))
(defthm wt-pos (and (rationalp (wt j)) (< 0 (wt j))) :rule-classes nil :hints (("Goal" :in-theory (enable wt))))
(defthm wt-int (implies (and (natp j) (<= j 13)) (posp (wt j))) :rule-classes nil :hints (("Goal" :in-theory (enable wt))))

(defthm r16-start
  (implies (and (natp x) (posp d) (<= (* 5 x) (* 3 d))) (r16-inv 0 x 0 x d))
  :rule-classes nil :hints (("Goal" :in-theory (enable r16-inv wt))))

(local (defthm eq-step
  (implies (and (rationalp w) (rationalp r) (rationalp q) (rationalp n) (rationalp d) (rationalp m) (equal (* 16 w r) (- n (* q d))))
           (equal (* w (- (* 16 r) (* m d))) (- n (* (+ q (* m w)) d))))
  :rule-classes nil))
(local (defthm grid-step
  (implies (and (rationalp w) (< 0 w) (rationalp q) (integerp m) (integerp (/ q (* 16 w)))) (integerp (/ (+ q (* m w)) w)))
  :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (integerp a) (integerp m)) (integerp (+ (* 16 a) m)))) (a (/ q (* 16 w)))))))))

; One round with any digit that keeps the bound.  That the digit table does so is proved from the RTL.
(defthm r16-step
  (implies (and (natp j) (<= j 13) (integerp x) (posp d) (integerp m) (r16-inv j r q x d)
                (<= (* 5 (- (* 16 r) (* m d))) (* 3 d)) (<= (* -3 d) (* 5 (- (* 16 r) (* m d)))))
           (r16-inv (1+ j) (- (* 16 r) (* m d)) (+ q (* m (wt j))) x d))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable r16-inv)
           :use (wt-step wt-pos wt-int (:instance eq-step (w (wt j)) (n (* (expt 2 58) x))) (:instance grid-step (w (wt j)))))))

; After n rounds the unit takes Q, or Q less one unit of the last digit if the remainder is negative.
(defund r16-quo (j r q) (if (< r 0) (- q (* 16 (wt j))) q))
(local (defthm last-neg (implies (and (rationalp g) (< 0 g) (posp d) (integerp r) (< r 0) (<= (* -3 d) (* 5 r))) (and (< 0 (+ (* g r) (* g d))) (< (* g r) 0)))
  :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm last-pos (implies (and (rationalp g) (< 0 g) (posp d) (integerp r) (<= 0 r) (<= (* 5 r) (* 3 d))) (and (<= 0 (* g r)) (< (* g r) (* g d)) (iff (equal (* g r) 0) (equal r 0))))
  :rule-classes nil :hints (("Goal" :nonlinearp t))))
(defthm r16-end
  (implies (and (natp j) (integerp x) (posp d) (r16-inv j r q x d))
           (let ((g (* 16 (wt j))) (z (r16-quo j r q)))
             (and (integerp (/ z g))
                  (<= (* z d) (* (expt 2 58) x)) (< (* (expt 2 58) x) (* (+ z g) d))
                  (iff (equal (* z d) (* (expt 2 58) x)) (equal r 0)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable r16-inv r16-quo)
           :use (wt-pos (:instance last-neg (g (* 16 (wt j)))) (:instance last-pos (g (* 16 (wt j))))))))
