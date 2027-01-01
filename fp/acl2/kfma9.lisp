; kfma9.lisp
;
; Purpose: k-fma with one word size, 512 bits, for every format
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "karith")
; k-fma of karith.lisp, but the last argument of kround is 9
(defund k-fma9 (x y z p neg-p neg-z md f)
  (let ((ps (logxor neg-p (logxor (sgnf x f) (sgnf y f)))) (zs (logxor neg-z (sgnf z f)))
        (bad (or (and (infp x f) (zerp y f)) (and (zerp x f) (infp y f)))))
    (cond ((or bad (snanp x f) (snanp y f) (snanp z f)) (mv (qnan f) 16))
          ((or (nanp x f) (nanp y f) (nanp z f)) (mv (qnan f) 0))
          ((or (infp x f) (infp y f)) (if (and (infp z f) (not (= ps zs))) (mv (qnan f) 16) (mv (iencode ps f) 0)))
          ((infp z f) (mv (iencode zs f) 0))
          (t (mv-let (s m e) (ksum ps p (+ (iex x f) (iex y f)) zs (isig z f) (iex z f) (1+ (prec f)) (1+ (* 3 (prec f))))
               (if (= m 0) (mv (zencode (if (= ps zs) ps (if (= md 2) 1 0)) f) 0) (kround s m e md f 9)))))))
(local (defthm pw2-cases
  (implies (and (natp n) (<= 5 n) (<= n 9)) (and (<= 32 (pw2 n)) (<= (expt 2 (pw2 n)) (expt 2 (pw2 9)))))
  :rule-classes nil :hints (("Goal" :cases ((equal n 5) (equal n 6) (equal n 7) (equal n 8) (equal n 9)) :in-theory (disable expt pw2 (:t expt))))))
(local (defthm lt-le (implies (and (< a b) (<= b c)) (< a c)) :rule-classes nil))
(defthm kround-9
  (implies (and (posp m) (integerp e) (bitp s) (natp md) (<= md 4) (or (equal f (sp)) (equal f (hp))) (natp n) (<= 5 n) (<= n 9) (< m (expt 2 (pw2 n))))
           (equal (kround s m e md f n) (kround s m e md f 9)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '((:e natp) (:e prec) (:e sp) (:e hp) (:e pw2) (:e stdfmt) (:e <) (:e not)))
           :use (kround-is (:instance kround-is (n 9)) pw2-cases (:instance lt-le (a m) (b (expt 2 (pw2 n))) (c (expt 2 (pw2 9))))
             (:instance lt-le (a 24) (b 32) (c (pw2 n))) (:instance lt-le (a 11) (b 32) (c (pw2 n)))))))
