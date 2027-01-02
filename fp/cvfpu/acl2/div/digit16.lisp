; digit16.lisp
;
; Purpose: The digit that the radix-16 table gives keeps the remainder within 0.6 of the divisor
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "table16")
(include-book "r16")
(local (include-book "arithmetic-5/top" :dir :system))

(local (defthm row-entry (implies (and (row-ok b n) (natp n) (posp m) (<= m n)) (entry-ok b m)) :rule-classes nil
  :hints (("Goal" :induct (row-ok b n) :in-theory (enable row-ok)))))
(local (defthm rows-row (implies (and (rows-ok n) (natp n) (natp b) (<= 64 b) (<= b n)) (row-ok b 9)) :rule-classes nil
  :hints (("Goal" :induct (rows-ok n) :in-theory (enable rows-ok)))))
(defthm entry-in-range
  (implies (and (natp b) (<= 64 b) (<= b 127) (posp m) (<= m 9)) (entry-ok b m))
  :rule-classes nil
  :hints (("Goal" :use (table-ok (:instance rows-row (n 127)) (:instance row-entry (n 9))) :in-theory (disable (rows-ok) (row-ok)))))

(defthm digit-from-range (implies (natp m) (and (natp (digit-from b e m)) (<= (digit-from b e m) m))) :rule-classes nil
  :hints (("Goal" :in-theory (enable digit-from))))
(local (defthm digit-from-low (implies (and (natp m) (< 0 (digit-from b e m))) (<= (bnd b (digit-from b e m)) e)) :rule-classes nil
  :hints (("Goal" :in-theory (enable digit-from)))))
(local (defthm digit-from-high (implies (and (natp m) (< (digit-from b e m) m)) (< e (bnd b (1+ (digit-from b e m))))) :rule-classes nil
  :hints (("Goal" :in-theory (enable digit-from)))))

; In units of 2^45: e is the remainder without its low bits, and 16 b the divisor without its low bits.
(local (defthm scaled-low
  (implies (and (natp b) (integerp e) (natp m) (<= 1 m) (integerp n) (<= n e) (<= (* (- (* 5 m) 3) (1+ b)) (* 5 n))
                (rationalp u) (< 0 u) (rationalp r) (rationalp d) (<= (* u e) r) (< d (* 16 u (1+ b))))
           (<= (* (- (* 5 m) 3) d) (* 80 r)))
  :rule-classes nil
  :hints (("Goal" :nonlinearp t :use ((:instance (:theorem (implies (and (rationalp c) (<= 0 c) (rationalp x) (rationalp y) (<= x y)) (<= (* c x) (* c y)))) (c (- (* 5 m) 3)) (x d) (y (* 16 u (1+ b))))
     (:instance (:theorem (implies (and (rationalp c) (<= 0 c) (rationalp x) (rationalp y) (<= x y)) (<= (* c x) (* c y)))) (c (* 16 u)) (x (* (- (* 5 m) 3) (1+ b))) (y (* 5 e))))))))
(local (defthm scaled-high
  (implies (and (natp b) (integerp e) (natp m) (integerp n) (< e n) (<= (* 5 n) (* (+ (* 5 m) 3) b))
                (rationalp u) (< 0 u) (rationalp r) (rationalp d) (<= r (* u (1+ e))) (<= (* 16 u b) d))
           (<= (* 80 r) (* (+ (* 5 m) 3) d)))
  :rule-classes nil
  :hints (("Goal" :nonlinearp t :use ((:instance (:theorem (implies (and (rationalp c) (<= 0 c) (rationalp x) (rationalp y) (<= x y)) (<= (* c x) (* c y)))) (c (+ (* 5 m) 3)) (x (* 16 u b)) (y d))
     (:instance (:theorem (implies (and (rationalp c) (<= 0 c) (rationalp x) (rationalp y) (<= x y)) (<= (* c x) (* c y)))) (c (* 16 u)) (x (* 5 (1+ e))) (y (* (+ (* 5 m) 3) b))))))))

; r is the size of the remainder.  The estimate may be exact or too low by up to one unit.
(defthm digit-contains
  (implies (and (natp b) (<= 64 b) (<= b 127) (natp e) (rationalp r) (rationalp d) (<= 0 r) (<= (* 5 r) (* 3 d))
                (<= (* (expt 2 45) e) r) (<= r (* (expt 2 45) (1+ e)))
                (<= (* (expt 2 49) b) d) (< d (* (expt 2 49) (1+ b))))
           (let ((m (digit b e)))
             (and (natp m) (<= m 9) (<= (* 5 (- (* 16 r) (* m d))) (* 3 d)) (<= (* -3 d) (* 5 (- (* 16 r) (* m d)))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable digit entry-ok)
           :use ((:instance digit-from-range (m 9)) (:instance digit-from-low (m 9)) (:instance digit-from-high (m 9))
                 (:instance entry-in-range (m (digit-from b e 9))) (:instance entry-in-range (m (1+ (digit-from b e 9))))
                 (:instance scaled-low (u (expt 2 45)) (m (digit-from b e 9)) (n (bnd b (digit-from b e 9))))
                 (:instance scaled-high (u (expt 2 45)) (m (digit-from b e 9)) (n (bnd b (1+ (digit-from b e 9)))))))))
