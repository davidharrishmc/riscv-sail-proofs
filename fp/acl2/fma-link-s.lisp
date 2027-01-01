; fma-link-s.lisp
;
; Purpose: fma_spec.sv gives the result and the flags of rv-fma
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-spec-rtl-sh")
(include-book "spec-join")
(include-book "ss0")
(include-book "ss1")
(local (fma-cover cover (sp) (0 (nil nil -1) (nil 0 26) (nil 27 nil) (t nil -26) (t -25 -1) (t 0 15) (t 16 21) (t 22 26) (t 27 50) (t 51 nil))))
(defund good (a b c p np nz md) (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 48 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (sp)) (unbox b (sp)) (sp))))
(defund right (a b c p np nz md) (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
    (mv-let (r fl) (k-fma9 (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) p np nz md (sp))
      (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl)))))
(local (defthm closed-0 (implies (and (good a b c p np nz md) (fma-case '0 np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-special))))
(local (defthm closed-1 (implies (and (good a b c p np nz md) (fma-case '(t -25 -1) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_m25_m1))))
(local (defthm closed-2 (implies (and (good a b c p np nz md) (fma-case '(t 16 21) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_16_21))))
(local (defthm closed-3 (implies (and (good a b c p np nz md) (fma-case '(t 27 50) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_27_50))))
(local (defthm closed-4 (implies (and (good a b c p np nz md) (fma-case '(nil nil -1) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-x_x_m1))))
(local (defthm closed-5 (implies (and (good a b c p np nz md) (fma-case '(nil 27 nil) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-x_27_x))))
(local (defthm closed-6 (implies (and (good a b c p np nz md) (fma-case '(t nil -26) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_x_m26))))
(local (defthm closed-7 (implies (and (good a b c p np nz md) (fma-case '(t 0 15) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_0_15))))
(local (defthm closed-8 (implies (and (good a b c p np nz md) (fma-case '(t 22 26) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_22_26))))
(local (defthm closed-9 (implies (and (good a b c p np nz md) (fma-case '(t 51 nil) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-t_51_x))))
(local (defthm closed-10 (implies (and (good a b c p np nz md) (fma-case '(nil 0 26) np nz a b c (sp))) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-s-x_0_26))))
(local (defthm all-cases (implies (good a b c p np nz md) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use ((:instance cover (neg-p np) (neg-z nz) (rd1 a) (rd2 b) (rd3 c)) closed-0 closed-1 closed-2 closed-3 closed-4 closed-5 closed-6 closed-7 closed-8 closed-9 closed-10)))))
(defthm fma-link-s
  (implies (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox a (sp)) (sp)) (isig (unbox b (sp)) (sp)))))
    (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
    (mv-let (r fl) (rv-fma (unbox a (sp)) (unbox b (sp)) (unbox c (sp)) np nz (rv-mode md) (sp))
      (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right prod-ok (:e stdfmt) (:e prec) (:e hp) (:e sp) (:e dp) (:e equal) (:e <) (:e not) (:e binary-*)))
    :use (all-cases (:instance bit-ok (b np)) (:instance bit-ok (b nz)) (:instance nat-ok (n 3) (b md))
      (:instance unbox-codep (x a) (f (sp))) (:instance unbox-codep (x b) (f (sp))) (:instance unbox-codep (x c) (f (sp)))
      (:instance prod-ok-product (x (unbox a (sp))) (y (unbox b (sp))) (f (sp)))
      (:instance k-fma9-rv (x (unbox a (sp))) (y (unbox b (sp))) (z (unbox c (sp))) (neg-p np) (neg-z nz) (f (sp)))))))
