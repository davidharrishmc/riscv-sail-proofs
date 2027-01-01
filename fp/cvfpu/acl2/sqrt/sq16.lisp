; sq16.lisp
;
; Purpose: Radix-16 square root on integers: one round keeps the invariant, and the last remainder gives the root, cut off
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "r16")
(local (include-book "arithmetic-5/top" :dir :system))

; s is the root so far, r the remainder, 2^60 x the operand.  The bound says that the root is within 0.6 of the last digit's unit from s.
(defund sq-rule (j r s x) (and (integerp r) (integerp s) (equal (* 64 (wt j) r) (- (* (expt 2 60) x) (* s s))) (integerp (/ s (* 16 (wt j))))))
(defund sq-bound (j r s) (and (<= (* 100 r) (+ (* 30 s) (* 144 (wt j)))) (<= (+ (* -30 s) (* 144 (wt j))) (* 100 r))))
; The round appends the digit q
(defund sq-rem (j r s q) (- (* 16 r) (/ (* q (+ (* 2 s) (* q (wt j)))) 4)))
(defund sq-root (j s q) (+ s (* q (wt j))))

(local (defthm wt-next (implies (natp j) (and (equal (* 16 (wt (1+ j))) (wt j)) (< 0 (wt j)) (rationalp (wt j)))) :rule-classes nil :hints (("Goal" :in-theory (enable wt)))))
(local (defthm step-algebra
  (implies (and (rationalp w) (rationalp r) (rationalp s) (rationalp x) (integerp q) (equal (* 64 w r) (- x (* s s))))
           (equal (* 4 w (- (* 16 r) (/ (* q (+ (* 2 s) (* q w))) 4))) (- x (* (+ s (* q w)) (+ s (* q w))))))
  :rule-classes nil))
(local (defthm grid (implies (and (rationalp w) (< 0 w) (integerp q) (integerp (/ s (* 16 w))) (rationalp s)) (integerp (/ (+ s (* q w)) w))) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (integerp k) (integerp q)) (integerp (+ (* 16 k) q)))) (k (/ s (* 16 w)))))))))
(defthm sq-step
  (implies (and (natp j) (integerp q) (integerp x) (sq-rule j r s x) (integerp (sq-rem j r s q)) (integerp (sq-root j s q))) (sq-rule (1+ j) (sq-rem j r s q) (sq-root j s q) x))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable sq-rule sq-rem sq-root)
           :use (wt-next (:instance step-algebra (w (wt j)) (x (* (expt 2 60) x))) (:instance grid (w (wt j)))))))

; The last remainder: the root cut off to steps of g
(defund sq-cut (r s g) (if (< r 0) (- s g) s))
(local (defthm end-pos (implies (and (rationalp r) (rationalp s) (rationalp g) (< 0 g) (< 0 s) (<= 0 r) (<= (* 100 r) (+ (* 30 s) (* 9 g))) (equal (* 4 g r) (- x (* s s))) (rationalp x))
                                (and (<= (* s s) x) (< x (* (+ s g) (+ s g))) (iff (equal (* s s) x) (equal r 0)))) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (rationalp a) (rationalp b) (rationalp g) (< 0 g) (< a b)) (< (* g a) (* g b)))) (a (* 4 r)) (b (+ (* 2 s) g))))))))
(local (defthm end-neg (implies (and (rationalp r) (rationalp s) (rationalp g) (< 0 g) (<= (* 2 g) s) (< r 0) (<= (+ (* -30 s) (* 9 g)) (* 100 r)) (equal (* 4 g r) (- x (* s s))) (rationalp x))
                                (and (< (* (- s g) (- s g)) x) (< x (* s s)))) :rule-classes nil
  :hints (("Goal" :use ((:instance (:theorem (implies (and (rationalp a) (rationalp b) (rationalp g) (< 0 g) (< a b)) (< (* g a) (* g b)))) (a (- g (* 2 s))) (b (* 4 r))))))))
(defthm sq-end
  (implies (and (natp j) (integerp x) (sq-rule j r s x) (sq-bound j r s) (< 0 s) (<= (* 32 (wt j)) s))
           (let* ((g (* 16 (wt j))) (z (sq-cut r s g)) (v (* (expt 2 60) x)))
             (and (integerp (/ z g)) (<= (* z z) v) (< v (* (+ z g) (+ z g))) (iff (equal (* z z) v) (equal r 0)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable sq-rule sq-bound sq-cut)
           :use (wt-next (:instance end-pos (g (* 16 (wt j))) (x (* (expt 2 60) x))) (:instance end-neg (g (* 16 (wt j))) (x (* (expt 2 60) x)))))))
