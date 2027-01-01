; sqjoin16.lisp
;
; Purpose: The registers of a square root keep the rule and the bound from round to round, and after the last round they hold the root, cut off
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "sqmodel16")
(include-book "sqlater16")
(include-book "sqquot16")
(include-book "join16")
(value-triple (acl2::tshell-ensure))
(local (include-book "arithmetic-5/top" :dir :system))

; The registers before round j (from 1 on) of the root of x
(defund sq-regs (j r s sm bs x)
  (and (unsigned-byte-p 61 r) (unsigned-byte-p 58 s) (sq-form j s sm bs) (sq-near j (rval r) s) (sq-rule j (rval r) s x)))
(defund sq-q (j bs r) (let ((m (sq-dig j bs r))) (if (logbitp 60 r) (- m) m)))

; The digit of the tables with one number for each column is that of the tables with rows
(defund row-b (bs) (if (equal bs 0) 128 bs))
(local (defthm tab-same
  (implies (and (integerp b) (<= 64 b) (<= b 127) (natp m) (<= m 9)) (equal (tab-from b e m) (sdigit-from b e m))) :rule-classes nil
  :hints (("Goal" :induct (tab-from b e m) :expand ((sdigit-from b e m) (tab-from b e m)) :in-theory (e/d (sbnd sdigit-from) (col16 bnd))) ("Subgoal *1/3" :use bnd-is-col16) ("Subgoal *1/2" :use bnd-is-col16))))
(local (defthm row-same (implies (and (natp m) (<= m 9)) (equal (count-row *row-128* e m) (sdigit-from 128 e m))) :rule-classes nil
  :hints (("Goal" :induct (count-row *row-128* e m) :expand ((sdigit-from 128 e m)) :in-theory (enable sbnd sdigit-from)))))
(defthm digit-same (implies (and (natp j) (<= 2 j) (or (equal bs 0) (and (integerp bs) (<= 64 bs) (<= bs 127)))) (equal (sq-dig j bs r) (sq-digit (row-b bs) (est16 r)))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (sq-digit row-b) (est16)) :use ((:instance tab-same (b bs) (m 9) (e (est16 r))) (:instance row-same (m 9) (e (est16 r)))))))

; The registers as numbers, in one round from 3 on
(defmacro later-facts (j)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(fgl::def-fgl-thm ,(intern-in-package-of-symbol (concatenate 'string "LATER-FACTS-" (coerce (explode-atom j 10) 'string)) 'sq-dig)
       :hyp (and (unsigned-byte-p 58 s) (unsigned-byte-p 61 r) (sq-form ,j s sm bs) (sq-near ,j (rval r) s))
       :concl (let ((b (row-b bs)) (e (est16 r)) (a (if (< (rval r) 0) (- (rval r)) (rval r))))
                (and (or (equal bs 0) (and (integerp bs) (<= 64 bs) (<= bs 127))) (natp b) (<= 64 b) (<= b 128) (natp e) (<= (* (expt 2 45) e) a) (<= a (* (expt 2 45) (1+ e))) (iff (logbitp 60 r) (< (rval r) 0))
                     (<= (* (expt 2 50) b) s) (if (equal b 128) (equal s (expt 2 57)) (<= (+ s ,(* 16 w)) (* (expt 2 50) (1+ b))))))
       :rule-classes nil)))
(later-facts 3) (later-facts 4) (later-facts 5) (later-facts 6) (later-facts 7) (later-facts 8) (later-facts 9) (later-facts 10) (later-facts 11) (later-facts 12) (later-facts 13)
; The adder of the remainder does not overflow
(defmacro later-sum (j)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(fgl::def-fgl-thm ,(intern-in-package-of-symbol (concatenate 'string "LATER-SUM-" (coerce (explode-atom j 10) 'string)) 'sq-dig)
       :hyp (and (unsigned-byte-p 58 s) (<= s (expt 2 57)) (equal (acl2::loghead 1 s) 0) (unsigned-byte-p 61 r) (unsigned-byte-p 4 m) (<= m 9))
       :concl (let* ((half (tm m (ash s -1))) (mmw (ash (* ,w (sqm m)) -2)) (v (if (logbitp 60 r) (- (+ (* 16 (rval r)) half) mmw) (- (* 16 (rval r)) (+ half mmw)))))
                (implies (and (< v (expt 2 57)) (< (- (expt 2 57)) v))
                         (equal (rval (acl2::loghead 61 (if (logbitp 60 r) (- (+ (* 16 r) half) mmw) (- (* 16 r) (+ half mmw))))) v)))
       :rule-classes nil)))
(later-sum 3) (later-sum 4) (later-sum 5) (later-sum 6) (later-sum 7) (later-sum 8) (later-sum 9) (later-sum 10) (later-sum 11) (later-sum 12) (later-sum 13)
