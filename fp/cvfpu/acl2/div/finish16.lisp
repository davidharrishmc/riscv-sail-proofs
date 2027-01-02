; finish16.lisp
;
; Purpose: The digits that the unit has when it stops, rounded the way the unit rounds, are the division that RISC-V specifies
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "join16")
(include-book "rvdiv")
(local (include-book "arithmetic-5/top" :dir :system))

(local (defthm zerp-isig (implies (and (stdfmt f) (codep x f)) (equal (zerp x f) (= (isig x f) 0))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (zerp isig) (prec bias expw sigw width stdfmt)) :use mag-facts))))
(defund plain (x f) (and (not (nanp x f)) (not (infp x f)) (not (zerp x f))))
(defund sxor (x y f) (logxor (sgnf x f) (sgnf y f)))
(local (defthm sg-xor (implies (and (bitp a) (bitp b)) (and (bitp (logxor a b)) (equal (* (sg a) (sg b)) (sg (logxor a b))) (or (equal (sg b) 1) (equal (sg b) -1)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable sg bitp) :cases ((and (= a 0) (= b 0)) (and (= a 0) (= b 1)) (and (= a 1) (= b 0)) (and (= a 1) (= b 1)))))))
(defthm decode-num
  (implies (and (stdfmt f) (<= (prec f) 53) (codep x f) (not (zerp x f)))
           (and (not (= (isig x f) 0)) (posp (num x f)) (integerp (nex x f)) (bitp (sgnf x f)) (equal (decode x f) (* (sg (sgnf x f)) (* (num x f) (expt 2 (+ (- 64 (prec f)) (nex x f))))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (sg) (stdfmt prec isig iex codep decode sgnf num nex)) :use (zerp-isig num-is decode-is-ival mag-facts))))
(local (defthm ratio (implies (and (posp n1) (posp n2) (integerp a) (integerp b) (integerp c) (or (equal t2 1) (equal t2 -1)) (or (equal t1 1) (equal t1 -1)))
   (equal (/ (* t1 (* n1 (expt 2 (+ c a)))) (* t2 (* n2 (expt 2 (+ c b))))) (* (* t1 t2) (* (/ n1 n2) (expt 2 (- a b)))))) :rule-classes nil))
(local (defthm prec-int-16 (implies (stdfmt f) (and (posp (prec f)) (integerp (prec f)) (integerp (- 64 (prec f))))) :rule-classes nil :hints (("Goal" :use mag-facts :in-theory (disable stdfmt prec)))))
(local (defthm int-sub-16 (implies (and (integerp a) (integerp b)) (integerp (- a b))) :rule-classes nil))
(defthm div-is-quot
  (implies (and (stdfmt f) (<= (prec f) 53) (codep x f) (codep y f) (not (zerp x f)) (not (zerp y f)))
           (equal (/ (decode x f) (decode y f)) (* (sg (sxor x y f)) (quot-e (num x f) (num y f) (- (nex x f) (nex y f))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(quot-e sxor))
           :use (decode-num (:instance decode-num (x y)) (:instance sg-xor (a (sgnf x f)) (b (sgnf y f))) (:instance sg-xor (a (sgnf y f)) (b (sgnf x f))) prec-int-16
                 (:instance ratio (t1 (sg (sgnf x f))) (t2 (sg (sgnf y f))) (n1 (num x f)) (n2 (num y f)) (a (nex x f)) (b (nex y f)) (c (- 64 (prec f))))))))
(defthm snan-nan-16 (implies (snanp x f) (nanp x f)) :rule-classes nil :hints (("Goal" :in-theory (enable snanp))))
(defthm rv-div-plain
  (implies (and (plain x f) (plain y f)) (equal (rv-div x y mode f) (rv-round (/ (decode x f) (decode y f)) mode f)))
  :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rv-div plain) (rv-round decode)) :use (snan-nan-16 (:instance snan-nan-16 (x y))))))
(local (defthm cut-top (implies (cut-ok z n1 n2 p m) (< z (expt 2 57))) :rule-classes nil
  :hints (("Goal" :use (z-high (:instance (:theorem (implies (integerp n) (< 0 (expt 2 n)))) (n (- 57 p)))) :in-theory (enable cut-ok)))))
(defthm div-rounds-as
  (implies (and (stdfmt f) (<= (prec f) 53) (codep x f) (codep y f) (plain x f) (plain y f) (natp md) (<= md 4) (cut-ok z (num x f) (num y f) (prec f) m))
           (equal (rv-div x y (rv-mode md) f)
                  (kround (sxor x y f) (+ (* 2 z) (if (equal (* z (num y f)) (* (expt 2 56) (num x f))) 0 1)) (- (- (nex x f) (nex y f)) 57) md f 6)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(plain sxor))
           :use (div-is-quot decode-num (:instance decode-num (x y)) (:instance rv-div-plain (mode (rv-mode md))) (:instance sg-xor (a (sgnf x f)) (b (sgnf y f))) (:instance int-sub-16 (a (nex x f)) (b (nex y f)))
                 (:instance cut-top (n1 (num x f)) (n2 (num y f)) (p (prec f)))
                 (:instance quot-round (n1 (num x f)) (n2 (num y f)) (e (- (nex x f) (nex y f))) (s (logxor (sgnf x f) (sgnf y f))))))))
; Two operands always have a quotient cut off after 14 digits, also if the unit does not calculate it
(defund z14 (x y f) (* 4 (fl (/ (* (expt 2 54) (num x f)) (num y f)))))
(local (defthm fl-cut (implies (and (posp n1) (posp n2)) (let ((z (* 4 (fl (/ (* (expt 2 54) n1) n2))))) (and (integerp z) (integerp (/ z 4)) (<= (* z n2) (* (expt 2 56) n1)) (< (* (expt 2 56) n1) (* (+ z 4) n2))))) :rule-classes nil
  :hints (("Goal" :use ((:instance fl-def (x (/ (* (expt 2 54) n1) n2)))) :nonlinearp t))))
(defthm z14-ok
  (implies (and (stdfmt f) (<= (prec f) 53) (codep x f) (codep y f) (not (zerp x f)) (not (zerp y f))) (cut-ok (z14 x y f) (num x f) (num y f) (prec f) 13))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(cut-ok z14 (:e gg) (:e natp) (:e <) (:e binary-*) (:e binary-+)))
           :use (decode-num (:instance decode-num (x y)) num-is (:instance num-is (x y)) prec-int-16 (:instance fl-cut (n1 (num x f)) (n2 (num y f)))))))
