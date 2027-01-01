; kfma9-rv.lisp
;
; Purpose: k-fma9 is the specification of a fused multiply-add, rv-fma of rvfp.lisp
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "kfma9")
(local (include-book "arithmetic-5/top" :dir :system))
(local (defthm x-nat (implies (and (natp x) (natp h)) (natp (* x (expt 2 h)))) :rule-classes nil))
(local (defthm ash-pos (implies (and (integerp x) (integerp k) (<= 0 k)) (equal (ash x k) (* x (expt 2 k)))) :rule-classes nil :hints (("Goal" :in-theory (enable ash fl)))))
(local (defthm exp-sum (implies (and (integerp a) (integerp b)) (equal (* (expt 2 a) (expt 2 b)) (expt 2 (+ a b)))) :rule-classes nil))
(local (defthm ksum-types
  (implies (and (natp mx) (natp my) (bitp sx) (bitp sy) (integerp ex) (integerp ey) (natp k) (natp lim) (< lim 256))
           (mv-let (s m e) (ksum sx mx ex sy my ey k lim) (and (natp m) (bitp s) (integerp e))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (ksum) (logand)) :use ((:instance x-nat (x mx) (h k)) (:instance x-nat (x my) (h k)))))))
(local (defthm sig-facts (implies (stdfmt f) (and (natp (isig x f)) (< (isig x f) (expt 2 (prec f))) (integerp (iex x f)) (bitp (sgnf x f)) (posp (prec f)) (< 1 (prec f)))) :rule-classes nil
  :hints (("Goal" :use mag-facts))))
(local (defthm prod-lt (implies (and (natp a) (natp b) (natp c) (< a c) (< b c)) (and (natp (* a b)) (< (* a b) (* c c)))) :rule-classes nil
  :hints (("Goal" :nonlinearp t))))
(local (defthm prod-w
  (implies (and (stdfmt f) (<= (prec f) 53))
           (let ((p (prec f)) (m (* (isig x f) (isig y f))))
             (and (natp m) (< m (expt 2 (* 2 p))) (natp (* 2 p)) (<= (* 2 p) 512) (< p (* 2 p)) (integerp (+ (iex x f) (iex y f))))))
  :rule-classes nil
  :hints (("Goal" :in-theory (disable stdfmt prec isig iex) :do-not-induct t
     :use (sig-facts (:instance sig-facts (x y)) (:instance prod-lt (a (isig x f)) (b (isig y f)) (c (expt 2 (prec f)))) (:instance exp-sum (a (prec f)) (b (prec f))))))))
(local (defthm bitp-xor (implies (and (bitp a) (bitp b)) (bitp (logxor a b))) :rule-classes nil))
(local (in-theory (disable ash logand ash-rewrite)))
(local (defthm lt-trans (implies (and (< a b) (<= b c)) (< a c)) :rule-classes nil))
(local (defthm small-z (implies (or (equal f (sp)) (equal f (hp))) (< (isig z f) (expt 2 (* 2 (prec f))))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '((:e prec) (:e sp) (:e hp) (:e stdfmt) (:e expt) (:e binary-*) (:e <) natp)) :use ((:instance sig-facts (x z)) (:instance lt-trans (a (isig z f)) (b (expt 2 (prec f))) (c (expt 2 (* 2 (prec f))))))))))
(local (defthm sums t :rule-classes nil))
(local (defthm bigger (implies (and (or (equal f (sp)) (equal f (hp))) (< m (expt 2 (+ 1 (* 2 (prec f)) (1+ (* 3 (prec f))))))) (< m (expt 2 (pw2 (kn (+ 2 (* 5 (prec f))))))))
  :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '((:e prec) (:e sp) (:e hp) (:e kn) (:e pw2) (:e expt) (:e binary-*) (:e binary-+) (:e <)))
    :use ((:instance lt-trans (a m) (b (expt 2 (+ 1 (* 2 (prec f)) (1+ (* 3 (prec f)))))) (c (expt 2 (pw2 (kn (+ 2 (* 5 (prec f)))))))))))))
; what the sum is like: the instance of ksum in k-fma, for the product p
(local (defthm sum-facts
  (implies (and (or (equal f (sp)) (equal f (hp))) (bitp neg-p) (bitp neg-z) (equal p (* (isig x f) (isig y f))))
           (mv-let (s m e) (ksum (logxor neg-p (logxor (sgnf x f) (sgnf y f))) p (+ (iex x f) (iex y f)) (logxor neg-z (sgnf z f)) (isig z f) (iex z f) (1+ (prec f)) (1+ (* 3 (prec f))))
             (and (natp m) (bitp s) (integerp e) (< m (expt 2 (pw2 (kn (+ 2 (* 5 (prec f)))))))
                  (natp (kn (+ 2 (* 5 (prec f))))) (<= 5 (kn (+ 2 (* 5 (prec f))))) (<= (kn (+ 2 (* 5 (prec f)))) 9))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '((:e prec) (:e sp) (:e hp) (:e stdfmt) (:e kn) (:e pw2) (:e natp) (:e binary-+) (:e binary-*) (:e <) (:e not) (:e expt) (:e integerp)))
    :use (prod-w sig-facts (:instance sig-facts (x y)) (:instance sig-facts (x z)) small-z sums
      (:instance bitp-xor (a (sgnf x f)) (b (sgnf y f))) (:instance bitp-xor (a neg-p) (b (logxor (sgnf x f) (sgnf y f)))) (:instance bitp-xor (a neg-z) (b (sgnf z f)))
      (:instance ksum-types (sx (logxor neg-p (logxor (sgnf x f) (sgnf y f)))) (mx p) (ex (+ (iex x f) (iex y f))) (sy (logxor neg-z (sgnf z f))) (my (isig z f)) (ey (iex z f)) (k (1+ (prec f))) (lim (1+ (* 3 (prec f)))))
      (:instance ksum-bound (sx (logxor neg-p (logxor (sgnf x f) (sgnf y f)))) (mx p) (ex (+ (iex x f) (iex y f))) (sy (logxor neg-z (sgnf z f))) (my (isig z f)) (ey (iex z f)) (w (* 2 (prec f))) (k (1+ (prec f))) (lim (1+ (* 3 (prec f)))))
      (:instance bigger (m (mv-nth 1 (ksum (logxor neg-p (logxor (sgnf x f) (sgnf y f))) p (+ (iex x f) (iex y f)) (logxor neg-z (sgnf z f)) (isig z f) (iex z f) (1+ (prec f)) (1+ (* 3 (prec f))))))))))))
(defthm k-fma9-is
  (implies (and (or (equal f (sp)) (equal f (hp)) (equal f (dp))) (bitp neg-p) (bitp neg-z) (natp md) (<= md 4) (equal p (* (isig x f) (isig y f))))
           (equal (k-fma x y z p neg-p neg-z md f) (k-fma9 x y z p neg-p neg-z md f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(k-fma k-fma9 posp natp (:e prec) (:e dp) (:e kn) (:e binary-+) (:e binary-*) (:e equal)))
    :use (sum-facts (:instance kround-9 (n (kn (+ 2 (* 5 (prec f)))))
       (s (mv-nth 0 (ksum (logxor neg-p (logxor (sgnf x f) (sgnf y f))) p (+ (iex x f) (iex y f)) (logxor neg-z (sgnf z f)) (isig z f) (iex z f) (1+ (prec f)) (1+ (* 3 (prec f))))))
       (m (mv-nth 1 (ksum (logxor neg-p (logxor (sgnf x f) (sgnf y f))) p (+ (iex x f) (iex y f)) (logxor neg-z (sgnf z f)) (isig z f) (iex z f) (1+ (prec f)) (1+ (* 3 (prec f))))))
       (e (mv-nth 2 (ksum (logxor neg-p (logxor (sgnf x f) (sgnf y f))) p (+ (iex x f) (iex y f)) (logxor neg-z (sgnf z f)) (isig z f) (iex z f) (1+ (prec f)) (1+ (* 3 (prec f)))))))))))
(defthm k-fma9-rv
  (implies (and (or (equal f (sp)) (equal f (hp)) (equal f (dp))) (codep x f) (codep y f) (codep z f) (bitp neg-p) (bitp neg-z) (natp md) (<= md 4) (equal p (* (isig x f) (isig y f))))
           (equal (k-fma9 x y z p neg-p neg-z md f) (rv-fma x y z neg-p neg-z (rv-mode md) f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '((:e prec) (:e sp) (:e hp) (:e dp) (:e stdfmt) (:e <) (:e not))) :use (k-fma9-is rv-fma-k))))
