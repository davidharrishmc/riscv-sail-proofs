; sqend16.lisp
;
; Purpose: One round of a square root on the registers, for every round, and what the registers say when the rounds are over
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "sqjoin16")
(local (include-book "arithmetic-5/top" :dir :system))

(local (defthm count-range (implies (natp m) (and (natp (count-row row e m)) (<= (count-row row e m) m))) :rule-classes nil))
(local (defthm tab-range (implies (natp m) (and (natp (tab-from b e m)) (<= (tab-from b e m) m))) :rule-classes nil :hints (("Goal" :in-theory (disable col16)))))
(defthm sq-dig-range (and (natp (sq-dig j bs r)) (<= (sq-dig j bs r) 9)) :rule-classes nil
  :hints (("Goal" :in-theory (disable est16 col16 logbitp count-row tab-from)
           :use ((:instance count-range (row *first*) (e (est16 r)) (m 9)) (:instance count-range (row *row-128*) (e (est16 r)) (m 9)) (:instance tab-range (b bs) (e (est16 r)) (m 9))
                 (:instance count-range (row (cdr (assoc 64 *second-pos*))) (e (est16 r)) (m 9)) (:instance count-range (row (cdr (assoc 80 *second-pos*))) (e (est16 r)) (m 9)) (:instance count-range (row (cdr (assoc 96 *second-pos*))) (e (est16 r)) (m 9))
                 (:instance count-range (row (cdr (assoc 112 *second-pos*))) (e (est16 r)) (m 9)) (:instance count-range (row (cdr (assoc 0 *second-pos*))) (e (est16 r)) (m 9))
                 (:instance count-range (row (cdr (assoc 64 *second-neg*))) (e (est16 r)) (m 9)) (:instance count-range (row (cdr (assoc 80 *second-neg*))) (e (est16 r)) (m 9)) (:instance count-range (row (cdr (assoc 96 *second-neg*))) (e (est16 r)) (m 9))
                 (:instance count-range (row (cdr (assoc 112 *second-neg*))) (e (est16 r)) (m 9)) (:instance count-range (row (cdr (assoc 0 *second-neg*))) (e (est16 r)) (m 9))))))
(defthm sqm-is (implies (and (natp m) (<= m 9)) (equal (sqm m) (* m m))) :rule-classes nil
  :hints (("Goal" :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9)))))
(local (defthm dig-bits (implies (and (natp m) (<= m 9)) (unsigned-byte-p 4 m)) :rule-classes nil :hints (("Goal" :in-theory (enable unsigned-byte-p)))))
(local (defthm half-is (implies (and (integerp s) (equal (acl2::loghead 1 s) 0)) (and (equal (ash s -1) (/ s 2)) (integerp (/ s 2)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod ash)))))
(local (defthm quarter-is (implies (and (integerp n) (integerp k)) (equal (ash (* (* 4 k) n) -2) (* k n))) :rule-classes nil :hints (("Goal" :in-theory (enable ash)))))

; What a round does, in numbers: q is the digit with its sign
(defund round-does (j w r s bs)
  (let ((q (sq-q j bs r)) (r1 (sq-rem1 j w r s bs)) (s1 (sq-s1 j w r s bs)))
    (and (integerp q) (integerp (rval r1)) (unsigned-byte-p 61 r1) (integerp s1) (equal (rval r1) (sq-rem j (rval r) s q)) (equal s1 (sq-root j s q)) (sq-near (1+ j) (rval r1) s1) (<= (expt 2 56) s1) (<= s1 (expt 2 57)))))
(local (defthm rem1-bits (unsigned-byte-p 61 (sq-rem1 j w r s bs)) :rule-classes nil :hints (("Goal" :in-theory (disable tm sqm sq-dig logbitp ash)))))
(local (defthm wt-vals (and (equal (wt 0) (expt 2 54)) (equal (wt 1) (expt 2 50)) (equal (wt 2) (expt 2 46))) :rule-classes nil :hints (("Goal" :in-theory (enable wt)))))
(defmacro early-does (j)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(defthm ,(intern-in-package-of-symbol (concatenate 'string "DOES-" (coerce (explode-atom j 10) 'string)) 'sq-dig)
       (implies ,(if (= j 0) '(and (unsigned-byte-p 61 r) (<= (expt 2 52) r) (< r (expt 2 54)) (equal s 0) (unsigned-byte-p 7 bs)) `(and (sq-regs ,j r s sm bs x) (unsigned-byte-p 7 bs)))
                (round-does ,j ,w r s bs))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :in-theory (e/d (round-does sq-regs sq-q sq-rem sq-root unsigned-byte-p) (sq-dig sq-rem1 logbitp tm rval acl2::loghead ash sq-near))
                :use (wt-vals (:instance rem1-bits (j ,j) (w ,w)) (:instance ,(intern-in-package-of-symbol (concatenate 'string "SQ-EARLY-" (coerce (explode-atom j 10) 'string)) 'sq-dig) (rem r))
                      (:instance sq-dig-range (j ,j)) (:instance tm-is (m (sq-dig ,j bs r)) (d ,w))
                      (:instance tm-is (m (sq-dig ,j bs r)) (d (+ (* 2 s) (if (logbitp 60 r) (- (tm (sq-dig ,j bs r) ,w)) (tm (sq-dig ,j bs r) ,w)))))))))))
(early-does 0) (early-does 1) (early-does 2)

(local (defthm near-link
  (implies (and (natp j) (<= j 13) (equal w (expt 2 (- 54 (* 4 j)))) (integerp r) (integerp s))
           (and (implies (and (<= 1 j) (sq-near j r s) (<= (expt 2 56) s) (<= s (expt 2 57))) (near r s (* 16 w)))
                (implies (and (<= 2 j) (near r s w)) (and (sq-near (1+ j) r s) (<= (expt 2 56) s) (<= s (expt 2 57))))))
  :rule-classes nil
  :hints (("Goal" :in-theory (enable near) :cases ((= j 0) (= j 1) (= j 2) (= j 3) (= j 4) (= j 5) (= j 6) (= j 7) (= j 8) (= j 9) (= j 10) (= j 11) (= j 12) (= j 13))))))
(local (defthm near-small (implies (and (near r s w) (posp w) (<= w (expt 2 54))) (and (< r (expt 2 57)) (< (- (expt 2 57)) r))) :rule-classes nil :hints (("Goal" :in-theory (enable near)))))
(local (defthm grid-of (implies (and (equal (acl2::loghead n s) 0) (integerp s) (natp n)) (integerp (/ s (expt 2 n)))) :rule-classes nil :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod)))))
(local (defthm half-grid (implies (and (integerp (/ s g)) (integerp (/ g 2)) (posp g) (integerp s)) (equal (acl2::loghead 1 s) 0)) :rule-classes nil
  :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod) :use ((:instance (:theorem (implies (and (integerp a) (integerp b)) (integerp (* a b)))) (a (/ s g)) (b (/ g 2))))))))
; The two sides of the formula: new-rem is the remainder of sq16.lisp, and the circuit forms it from half the root and a quarter of the square of the digit
(local (defthm forms
  (implies (and (integerp r) (integerp s) (integerp (/ s 2)) (equal (ash s -1) (/ s 2)) (natp m) (<= m 9) (posp w) (integerp (/ w 4)) (equal (sqm m) (* m m)) (equal (tm m (ash s -1)) (* m (ash s -1))) (equal (ash (* w (sqm m)) -2) (* (/ w 4) (* m m))))
           (and (equal (- (* 16 r) (+ (tm m (ash s -1)) (ash (* w (sqm m)) -2))) (new-rem r s m w))
                (equal (- (+ (* 16 r) (tm m (ash s -1))) (ash (* w (sqm m)) -2)) (new-rem r s (- m) w))
                (integerp (new-rem r s m w)) (integerp (new-rem r s (- m) w))))
  :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (e/d (new-rem) (sqm tm ash))))))
(local (defthm quarter-w (implies (and (integerp n) (integerp (/ w 4))) (equal (ash (* w n) -2) (* (/ w 4) n))) :rule-classes nil :hints (("Goal" :use ((:instance quarter-is (k (/ w 4))))))))
(local (defthm rem-same (implies (equal (wt j) w) (equal (sq-rem j r s q) (new-rem r s q w))) :rule-classes nil :hints (("Goal" :in-theory (enable sq-rem new-rem)))))
(local (defthm wt-is (implies (natp j) (equal (wt j) (expt 2 (- 54 (* 4 j))))) :rule-classes nil :hints (("Goal" :in-theory (enable wt)))))
(local (defthm rval-int-61 (implies (unsigned-byte-p 61 r) (integerp (rval r))) :rule-classes nil))
(defconst *numbers* '(natp posp (:e natp) (:e posp) (:e integerp) (:e rationalp) (:e <) (:e equal) (:e not) (:e binary-*) (:e binary-+) (:e unary--) (:e unary-/) (:e expt) (:e ash)))
(defun nth-name (s j) (declare (xargs :mode :program)) (intern-in-package-of-symbol (concatenate 'string s (coerce (explode-atom j 10) 'string)) 'sq-dig))
(local (defthm later-types (implies (sq-regs j r s sm bs x) (and (integerp s) (<= (expt 2 56) s) (<= s (expt 2 57)) (integerp (rval r)) (unsigned-byte-p 61 r) (unsigned-byte-p 58 s) (equal (acl2::loghead (- 58 (* 4 j)) s) 0) (sq-form j s sm bs) (sq-near j (rval r) s))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (sq-regs) (sq-near acl2::loghead ash rval))))))
(local (defthm abs-is (implies (integerp r) (equal (abs r) (if (< r 0) (- r) r))) :rule-classes nil))
; First the bound: the exact remainder after the round is near enough
(defmacro later-near (j)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(local (defthm ,(nth-name "LATER-NEAR-" j)
       (implies (sq-regs ,j r s sm bs x) (let ((q (sq-q ,j bs r))) (near (new-rem (rval r) s q ,w) (+ s (* q ,w)) ,w)))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(sq-q later-hyp) *numbers*))
                :use ((:instance later-types (j ,j)) (:instance abs-is (r (rval r))) ,(nth-name "LATER-FACTS-" j) (:instance digit-same (j ,j)) (:instance grid-of (n ,(- 58 (* 4 j)))) (:instance near-link (j ,j) (w ,w) (r (rval r)))
                      (:instance later-round (w ,w) (r (rval r)) (b (row-b bs)) (e (est16 r))))))))))
; Then the adder: the circuit forms exactly that remainder
(defmacro later-adds (j)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(local (defthm ,(nth-name "LATER-ADDS-" j)
       (implies (sq-regs ,j r s sm bs x) (let ((q (sq-q ,j bs r))) (and (equal (rval (sq-rem1 ,j ,w r s bs)) (new-rem (rval r) s q ,w)) (integerp (new-rem (rval r) s q ,w)))))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :cases ((logbitp 60 r)) :in-theory (union-theories (theory 'minimal-theory) (append '(sq-q sq-rem1) *numbers*))
                :use ((:instance later-types (j ,j)) ,(nth-name "LATER-NEAR-" j) (:instance sq-dig-range (j ,j)) (:instance sqm-is (m (sq-dig ,j bs r))) (:instance dig-bits (m (sq-dig ,j bs r)))
                      (:instance grid-of (n ,(- 58 (* 4 j)))) (:instance half-grid (g ,(* 16 w))) half-is (:instance quarter-w (w ,w) (n (sqm (sq-dig ,j bs r))))
                      (:instance tm-is (m (sq-dig ,j bs r)) (d (ash s -1))) (:instance (:theorem (implies (integerp a) (acl2-numberp a))) (a (ash s -1))) (:instance ,(nth-name "LATER-SUM-" j) (m (sq-dig ,j bs r)))
                      (:instance near-small (w ,w) (r (new-rem (rval r) s (sq-q ,j bs r) ,w)) (s (+ s (* (sq-q ,j bs r) ,w)))) (:instance forms (r (rval r)) (m (sq-dig ,j bs r)) (w ,w)))))))))
(local (defthm root1-is (implies (and (natp (sq-dig j bs r)) (<= (sq-dig j bs r) 9) (integerp s) (posp w)) (and (equal (sq-s1 j w r s bs) (+ s (* (sq-q j bs r) w))) (integerp (sq-q j bs r)) (integerp (+ s (* (sq-q j bs r) w))))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (sq-q) (sq-dig tm logbitp)) :use ((:instance tm-is (m (sq-dig j bs r)) (d w)))))))
(defmacro later-does (j)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(progn (later-near ,j) (later-adds ,j)
       (defthm ,(nth-name "DOES-" j)
         (implies (and (sq-regs ,j r s sm bs x) (unsigned-byte-p 7 bs)) (round-does ,j ,w r s bs))
         :rule-classes nil
         :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(round-does sq-root) *numbers*))
                  :use ((:instance later-types (j ,j)) ,(nth-name "LATER-NEAR-" j) ,(nth-name "LATER-ADDS-" j) (:instance sq-dig-range (j ,j)) (:instance wt-is (j ,j)) (:instance rem1-bits (j ,j) (w ,w)) (:instance root1-is (j ,j) (w ,w))
                        (:instance near-link (j ,j) (w ,w) (r (new-rem (rval r) s (sq-q ,j bs r) ,w)) (s (+ s (* (sq-q ,j bs r) ,w)))) (:instance rem-same (j ,j) (w ,w) (r (rval r)) (q (sq-q ,j bs r))))))))))
(later-does 3) (later-does 4) (later-does 5) (later-does 6) (later-does 7) (later-does 8) (later-does 9) (later-does 10) (later-does 11) (later-does 12) (later-does 13)

; The registers after the round are those of the next round
(local (defthm low-zero (implies (and (integerp v) (natp n) (integerp (/ v (expt 2 n)))) (equal (acl2::loghead n v) 0)) :rule-classes nil :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod)))))
(local (defthm keep-58 (implies (and (integerp v) (<= 0 v) (< v (expt 2 58))) (and (equal (acl2::loghead 58 v) v) (unsigned-byte-p 58 v))) :rule-classes nil :hints (("Goal" :in-theory (enable acl2::loghead acl2::imod)))))
(local (defthm w-small (implies (and (natp j) (<= j 13) (equal w (expt 2 (- 54 (* 4 j))))) (and (posp w) (<= w (expt 2 54)) (natp (- 54 (* 4 j))) (equal (- 58 (* 4 (1+ j))) (- 54 (* 4 j))) (equal (ash 1 (- 54 (* 4 j))) w) (equal (* 16 (wt (1+ j))) w) (equal (wt j) w))) :rule-classes nil
  :hints (("Goal" :in-theory (enable wt) :cases ((= j 0) (= j 1) (= j 2) (= j 3) (= j 4) (= j 5) (= j 6) (= j 7) (= j 8) (= j 9) (= j 10) (= j 11) (= j 12) (= j 13))))))
(local (defthm s-sizes (implies (and (integerp s1) (<= (expt 2 56) s1) (<= s1 (expt 2 57)) (posp w) (<= w (expt 2 54))) (and (<= 0 s1) (< s1 (expt 2 58)) (integerp (- s1 w)) (<= 0 (- s1 w)) (< (- s1 w) (expt 2 58)))) :rule-classes nil))
(local (defthm rule-grid (implies (sq-rule j r s x) (integerp (/ s (* 16 (wt j))))) :rule-classes nil :hints (("Goal" :in-theory (enable sq-rule)))))
(defund next-regs (j r1 s1 w x)
  (and (equal (acl2::loghead 58 s1) s1) (equal (acl2::loghead 58 (- s1 w)) (- s1 w)) (unsigned-byte-p 58 (- s1 w)) (sq-regs (1+ j) r1 s1 (- s1 w) (acl2::loghead 7 (ash s1 -50)) x)))
(local (defthm next-from
  (implies (and (natp j) (<= j 13) (equal w (expt 2 (- 54 (* 4 j)))) (unsigned-byte-p 61 r1) (integerp s1) (<= (expt 2 56) s1) (<= s1 (expt 2 57)) (sq-near (1+ j) (rval r1) s1) (sq-rule (1+ j) (rval r1) s1 x))
           (next-regs j r1 s1 w x))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(next-regs sq-regs sq-form))
           :use (w-small s-sizes (:instance keep-58 (v s1)) (:instance keep-58 (v (- s1 w))) (:instance rule-grid (j (1+ j)) (r (rval r1)) (s s1)) (:instance low-zero (v s1) (n (- 54 (* 4 j)))))))))
(local (defthm does-parts
  (implies (round-does j w r s bs)
           (let ((q (sq-q j bs r)) (r1 (sq-rem1 j w r s bs)) (s1 (sq-s1 j w r s bs)))
             (and (integerp q) (unsigned-byte-p 61 r1) (integerp s1) (integerp (sq-rem j (rval r) s q)) (integerp (sq-root j s q)) (equal (rval r1) (sq-rem j (rval r) s q)) (equal s1 (sq-root j s q)) (sq-near (1+ j) (rval r1) s1) (<= (expt 2 56) s1) (<= s1 (expt 2 57)))))
  :rule-classes nil
  :hints (("Goal" :in-theory (e/d (round-does) (sq-near sq-rem1 sq-s1 sq-q sq-rem sq-root rval))))))
(local (defthm rule-moves (implies (and (equal a b) (equal c d) (sq-rule j b d x)) (sq-rule j a c x)) :rule-classes nil))
(defthm step-common
  (implies (and (natp j) (<= j 13) (integerp x) (sq-rule j (rval r) s x) (equal w (expt 2 (- 54 (* 4 j)))) (round-does j w r s bs))
           (next-regs j (sq-rem1 j w r s bs) (sq-s1 j w r s bs) w x))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (does-parts (:instance sq-step (r (rval r)) (q (sq-q j bs r))) (:instance next-from (r1 (sq-rem1 j w r s bs)) (s1 (sq-s1 j w r s bs)))
                 (:instance rule-moves (j (1+ j)) (a (rval (sq-rem1 j w r s bs))) (b (sq-rem j (rval r) s (sq-q j bs r))) (c (sq-s1 j w r s bs)) (d (sq-root j s (sq-q j bs r)))))))) 
(defthm rule-start (implies (and (unsigned-byte-p 61 r) (< r (expt 2 54))) (and (equal (rval r) r) (sq-rule 0 (rval r) 0 r))) :rule-classes nil
  :hints (("Goal" :in-theory (enable rval sq-rule wt acl2::logext acl2::loghead acl2::imod acl2::logbitp))))

; The end
(local (defthm regs-bound (implies (and (natp m) (<= m 13) (sq-regs (1+ m) r q qm bs x)) (and (sq-bound (1+ m) (rval r) q) (sq-rule (1+ m) (rval r) q x) (< 0 q) (<= (* 32 (wt (1+ m))) q) (equal (* 16 (wt (1+ m))) (gg m)) (posp (gg m)) (integerp q) (unsigned-byte-p 61 r) (equal qm (- q (gg m))))) :rule-classes nil
  :hints (("Goal" :in-theory (enable sq-regs sq-near sq-form sq-bound gg wt) :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9) (= m 10) (= m 11) (= m 12) (= m 13))))))
(local (defthm z-pos (implies (and (integerp q) (posp g) (<= (* 2 g) q)) (and (posp q) (posp (- q g)))) :rule-classes nil))
(local (defthm two-g (implies (equal (* 16 w) g) (equal (* 32 w) (* 2 g))) :rule-classes nil))
(defthm sq-regs-end
  (implies (and (natp m) (<= m 13) (sq-regs (1+ m) r q qm bs x) (integerp x) (<= (expt 2 52) x) (< x (expt 2 54)) (posp p) (<= p 53) (or (equal r 0) (<= p (+ 1 (* 4 m)))))
           (and (root-cut (zend r q qm) x p m) (iff (equal (* (zend r q qm) (zend r q qm)) (* (expt 2 60) x)) (equal r 0))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(root-cut zend sq-cut natp (:e natp)))
           :use (regs-bound (:instance two-g (w (wt (1+ m))) (g (gg m))) (:instance z-pos (g (gg m))) sign-is (:instance (:theorem (implies (natp m) (natp (1+ m))))) (:instance sq-end (j (1+ m)) (r (rval r)) (s q))))))
