; fma-link-h.lisp
;
; Purpose: fma_spec.sv gives the result and the flags of rv-fma
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-spec-rtl-sh")
(include-book "spec-join")
(include-book "fma-spec-h")
(defund good (a b c p np nz md) (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 22 p) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4) (prod-ok p (unbox a (hp)) (unbox b (hp)) (hp))))
(defund right (a b c p np nz md) (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps 0) (cons 'sv::ph p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
    (mv-let (r fl) (k-fma9 (unbox a (hp)) (unbox b (hp)) (unbox c (hp)) p np nz md (hp))
      (and (equal (cdr (assoc 'sv::wdh outs)) (box r (hp))) (equal (cdr (assoc 'sv::flh outs)) fl)))))
(local (defthm closed-0 (implies (good a b c p np nz md) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right)) :use fma-spec-h))))
(local (defthm all-cases (implies (good a b c p np nz md) (right a b c p np nz md)) :rule-classes nil :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (closed-0)))))
(defthm fma-link-h
  (implies (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 1 np) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox a (hp)) (hp)) (isig (unbox b (hp)) (hp)))))
    (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps 0) (cons 'sv::ph p) (cons 'sv::np np) (cons 'sv::nz nz) (cons 'sv::md md)))))
    (mv-let (r fl) (rv-fma (unbox a (hp)) (unbox b (hp)) (unbox c (hp)) np nz (rv-mode md) (hp))
      (and (equal (cdr (assoc 'sv::wdh outs)) (box r (hp))) (equal (cdr (assoc 'sv::flh outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(good right prod-ok (:e stdfmt) (:e prec) (:e hp) (:e sp) (:e dp) (:e equal) (:e <) (:e not) (:e binary-*)))
    :use (all-cases (:instance bit-ok (b np)) (:instance bit-ok (b nz)) (:instance nat-ok (n 3) (b md))
      (:instance unbox-codep (x a) (f (hp))) (:instance unbox-codep (x b) (f (hp))) (:instance unbox-codep (x c) (f (hp)))
      (:instance prod-ok-product (x (unbox a (hp))) (y (unbox b (hp))) (f (hp)))
      (:instance k-fma9-rv (x (unbox a (hp))) (y (unbox b (hp))) (z (unbox c (hp))) (neg-p np) (neg-z nz) (f (hp)))))))
