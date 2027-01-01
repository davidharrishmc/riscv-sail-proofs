; sqdigit16.lisp
;
; Purpose: From round 3 on, the digit that the radix-16 table gives keeps the remainder of a square root within its bound
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "digit16")
(local (include-book "arithmetic-5/top" :dir :system))

; The table of the division, and one more row for a root of exactly 2^57
(defconst *row-128* '(52 181 311 440 569 699 828 957 1086))
(defund sbnd (b m) (if (equal b 128) (nth (1- m) *row-128*) (bnd b m)))
(defund sdigit-from (b e m) (if (zp m) 0 (if (<= (sbnd b m) e) m (sdigit-from b e (1- m)))))
(defund sq-digit (b e) (sdigit-from b e 9))

; A root may move the remainder a little further than a divisor does, so every entry needs a margin at its upper side
(defund sentry-ok (b m)
  (and (integerp (sbnd b m)) (<= (* (- (* 5 m) 3) (if (equal b 128) b (1+ b))) (* 5 (sbnd b m))) (<= (1+ (* (- (* 5 m) 3) b)) (* 5 (sbnd b m)))
       (<= (+ 7 (* 5 (sbnd b m))) (* (- (* 5 m) 2) b))))
(defund srow-ok (b m) (if (zp m) t (and (sentry-ok b m) (srow-ok b (1- m)))))
(defund srows-ok (b) (if (or (not (natp b)) (< b 64)) t (and (srow-ok b 9) (srows-ok (1- b)))))
(defthm stable-ok (srows-ok 128) :rule-classes nil)
(local (defthm row-entry (implies (and (srow-ok b n) (natp n) (posp m) (<= m n)) (sentry-ok b m)) :rule-classes nil :hints (("Goal" :induct (srow-ok b n) :in-theory (enable srow-ok)))))
(local (defthm rows-row (implies (and (srows-ok n) (natp n) (natp b) (<= 64 b) (<= b n)) (srow-ok b 9)) :rule-classes nil :hints (("Goal" :induct (srows-ok n) :in-theory (enable srows-ok)))))
(defthm sentry-in-range (implies (and (natp b) (<= 64 b) (<= b 128) (posp m) (<= m 9)) (sentry-ok b m)) :rule-classes nil
  :hints (("Goal" :use (stable-ok (:instance rows-row (n 128)) (:instance row-entry (n 9))) :in-theory (disable (srows-ok) (srow-ok)))))
(defthm sdigit-range (implies (natp m) (and (natp (sdigit-from b e m)) (<= (sdigit-from b e m) m))) :rule-classes nil :hints (("Goal" :in-theory (enable sdigit-from))))
(local (defthm low (implies (and (natp m) (< 0 (sdigit-from b e m))) (<= (sbnd b (sdigit-from b e m)) e)) :rule-classes nil :hints (("Goal" :in-theory (enable sdigit-from)))))
(local (defthm high (implies (and (natp m) (< (sdigit-from b e m) m)) (< e (sbnd b (1+ (sdigit-from b e m))))) :rule-classes nil :hints (("Goal" :in-theory (enable sdigit-from)))))

; One digit m.  In units of 2^45: n is the entry of m and k the next one, b the table row, and r the size of the remainder.  w is the weight of the digit.
(defund cell-hyp (m b n k r s w)
  (and (integerp b) (<= 64 b) (<= b 128) (integerp n) (integerp k) (rationalp r) (rationalp s) (rationalp w) (< 0 w) (<= (* 8 w) (expt 2 45)) (<= 0 r)
       (<= (* (expt 2 50) b) s) (if (equal b 128) (equal s (expt 2 57)) (<= (+ s (* 16 w)) (* (expt 2 50) (1+ b))))
       (implies (< 0 m) (and (<= (* (expt 2 45) n) r) (<= (* (- (* 5 m) 3) (if (equal b 128) b (1+ b))) (* 5 n)) (<= (1+ (* (- (* 5 m) 3) b)) (* 5 n))))
       (implies (< m 9) (and (<= r (* (expt 2 45) k)) (<= (+ 7 (* 5 k)) (* (+ (* 5 m) 3) b))))))
(defund cell-pos (m r s w)
  (let ((v (- (* 16 r) (+ (* m (/ s 2)) (* m m (/ w 4)))))) (and (<= (* 100 v) (+ (* 30 (+ s (* m w))) (* 9 w))) (<= (+ (* -30 (+ s (* m w))) (* 9 w)) (* 100 v)))))
(defund cell-neg (m r s w)
  (let ((v (+ (* -16 r) (- (* m (/ s 2)) (* m m (/ w 4)))))) (and (<= (* 100 v) (+ (* 30 (- s (* m w))) (* 9 w))) (<= (+ (* -30 (- s (* m w))) (* 9 w)) (* 100 v)))))
(defund cell-ends (m r s w) (and (implies (<= (* 100 r) (+ (* 30 s) (* 144 w))) (cell-pos m r s w)) (implies (<= (* 100 r) (- (* 30 s) (* 144 w))) (cell-neg m r s w))))
(defmacro cell (m)
  `(local (defthm ,(intern-in-package-of-symbol (concatenate 'string "CELL-" (coerce (explode-atom m 10) 'string)) 'cell-hyp)
     (implies (cell-hyp ,m b n k r s w) (cell-ends ,m r s w))
     :rule-classes nil
     :hints (("Goal" :in-theory (enable cell-hyp cell-ends cell-pos cell-neg) :cases ((equal b 128)))))))
(cell 0) (cell 1) (cell 2) (cell 3) (cell 4) (cell 5) (cell 6) (cell 7) (cell 8) (cell 9)
(local (defthm ten (implies (and (natp m) (<= m 9)) (or (equal m 0) (equal m 1) (equal m 2) (equal m 3) (equal m 4) (equal m 5) (equal m 6) (equal m 7) (equal m 8) (equal m 9))) :rule-classes nil))
(local (defthm cells
  (implies (and (natp m) (<= m 9) (cell-hyp m b n k r s w)) (cell-ends m r s w))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :cases ((equal m 0) (equal m 1) (equal m 2) (equal m 3) (equal m 4) (equal m 5) (equal m 6) (equal m 7) (equal m 8) (equal m 9)) :use (ten cell-0 cell-1 cell-2 cell-3 cell-4 cell-5 cell-6 cell-7 cell-8 cell-9)))))
(local (defthm picks
  (implies (and (natp b) (<= 64 b) (<= b 128) (natp e) (rationalp r) (<= 0 r) (<= (* (expt 2 45) e) r) (<= r (* (expt 2 45) (1+ e)))
                (rationalp w) (< 0 w) (<= (* 8 w) (expt 2 45)) (rationalp s) (<= (* (expt 2 50) b) s) (if (equal b 128) (equal s (expt 2 57)) (<= (+ s (* 16 w)) (* (expt 2 50) (1+ b)))))
           (let ((m (sq-digit b e))) (cell-hyp m b (if (< 0 m) (sbnd b m) 0) (if (< m 9) (sbnd b (1+ m)) 0) r s w)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable sq-digit sentry-ok cell-hyp)
           :use ((:instance sdigit-range (m 9)) (:instance low (m 9)) (:instance high (m 9)) (:instance sentry-in-range (m (sdigit-from b e 9))) (:instance sentry-in-range (m (1+ (sdigit-from b e 9)))))))))

; r is the size of the remainder, e its estimate, s the root so far and w the weight of the next digit
(defthm sq-contains
  (implies (and (natp b) (<= 64 b) (<= b 128) (natp e) (rationalp r) (<= 0 r) (<= (* (expt 2 45) e) r) (<= r (* (expt 2 45) (1+ e)))
                (rationalp w) (< 0 w) (<= (* 8 w) (expt 2 45)) (rationalp s) (<= (* (expt 2 50) b) s) (if (equal b 128) (equal s (expt 2 57)) (<= (+ s (* 16 w)) (* (expt 2 50) (1+ b)))))
           (let ((m (sq-digit b e))) (and (natp m) (<= m 9) (cell-ends m r s w))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '((:e natp) sq-digit))
           :use ((:instance sdigit-range (m 9)) picks (:instance cells (m (sq-digit b e)) (n (if (< 0 (sq-digit b e)) (sbnd b (sq-digit b e)) 0)) (k (if (< (sq-digit b e) 9) (sbnd b (1+ (sq-digit b e))) 0)))))))
