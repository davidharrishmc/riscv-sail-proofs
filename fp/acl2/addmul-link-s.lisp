; addmul-link-s.lisp
;
; Purpose: fma_spec.sv with a constant operand gives the result and the flags of rv-add and rv-mul, in single precision
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-link-s")
(include-book "addmul")
(local (defthm bitp-is (implies (unsigned-byte-p 1 x) (bitp x))))
(defthm add-link-s
  (implies (and (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox (box (one (sp)) (sp)) (sp)) (sp)) (isig (unbox b (sp)) (sp)))))
    (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a (box (one (sp)) (sp))) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np 0) (cons 'sv::nz nz) (cons 'sv::md md)))))
      (mv-let (r fl) (rv-add (unbox b (sp)) (unbox c (sp)) nz (rv-mode md) (sp))
        (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(bitp-is fmt3 (:e bitp) (:e unsigned-byte-p) (:e equal) (:e sp) (:e stdfmt)))
    :use ((:instance constants-ok (f (sp))) (:instance fma-link-s (a (box (one (sp)) (sp))) (np 0)) (:instance rv-add-is-fma (x (unbox b (sp))) (y (unbox c (sp))) (neg-y nz) (mode (rv-mode md)) (f (sp)))
          (:instance unbox-codep (x b) (f (sp))) (:instance unbox-codep (x c) (f (sp)))))))
(defthm mul-link-s
  (implies (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox a (sp)) (sp)) (isig (unbox b (sp)) (sp)))))
    (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c (box (mul-zero (rv-mode md) (sp)) (sp))) (cons 'sv::ps p) (cons 'sv::ph 0) (cons 'sv::np 0) (cons 'sv::nz 0) (cons 'sv::md md)))))
      (mv-let (r fl) (rv-mul (unbox a (sp)) (unbox b (sp)) (rv-mode md) (sp))
        (and (equal (cdr (assoc 'sv::wds outs)) (box r (sp))) (equal (cdr (assoc 'sv::fls outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(bitp-is fmt3 (:e bitp) (:e unsigned-byte-p) (:e equal) (:e sp) (:e stdfmt)))
    :use ((:instance constants-ok (mode (rv-mode md)) (f (sp))) (:instance fma-link-s (c (box (mul-zero (rv-mode md) (sp)) (sp))) (np 0) (nz 0)) (:instance rv-mul-is-fma (x (unbox a (sp))) (y (unbox b (sp))) (mode (rv-mode md)) (f (sp)))
          (:instance unbox-codep (x a) (f (sp))) (:instance unbox-codep (x b) (f (sp)))))))
