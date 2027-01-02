; addmul-link-h.lisp
;
; Purpose: fma_spec.sv with a constant operand gives the result and the flags of rv-add and rv-mul, in half precision
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-link-h")
(include-book "addmul")
(local (defthm bitp-is (implies (unsigned-byte-p 1 x) (bitp x))))
(defthm add-link-h
  (implies (and (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox (box (one (hp)) (hp)) (hp)) (hp)) (isig (unbox b (hp)) (hp)))))
    (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a (box (one (hp)) (hp))) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::ps 0) (cons 'sv::ph p) (cons 'sv::np 0) (cons 'sv::nz nz) (cons 'sv::md md)))))
      (mv-let (r fl) (rv-add (unbox b (hp)) (unbox c (hp)) nz (rv-mode md) (hp))
        (and (equal (cdr (assoc 'sv::wdh outs)) (box r (hp))) (equal (cdr (assoc 'sv::flh outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(bitp-is fmt3 (:e bitp) (:e unsigned-byte-p) (:e equal) (:e hp) (:e stdfmt)))
    :use ((:instance constants-ok (f (hp))) (:instance fma-link-h (a (box (one (hp)) (hp))) (np 0)) (:instance rv-add-is-fma (x (unbox b (hp))) (y (unbox c (hp))) (neg-y nz) (mode (rv-mode md)) (f (hp)))
          (:instance unbox-codep (x b) (f (hp))) (:instance unbox-codep (x c) (f (hp)))))))
(defthm mul-link-h
  (implies (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox a (hp)) (hp)) (isig (unbox b (hp)) (hp)))))
    (let ((outs (sv::svtv-run (sv::spec-run-sh) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c (box (mul-zero (rv-mode md) (hp)) (hp))) (cons 'sv::ps 0) (cons 'sv::ph p) (cons 'sv::np 0) (cons 'sv::nz 0) (cons 'sv::md md)))))
      (mv-let (r fl) (rv-mul (unbox a (hp)) (unbox b (hp)) (rv-mode md) (hp))
        (and (equal (cdr (assoc 'sv::wdh outs)) (box r (hp))) (equal (cdr (assoc 'sv::flh outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(bitp-is fmt3 (:e bitp) (:e unsigned-byte-p) (:e equal) (:e hp) (:e stdfmt)))
    :use ((:instance constants-ok (mode (rv-mode md)) (f (hp))) (:instance fma-link-h (c (box (mul-zero (rv-mode md) (hp)) (hp))) (np 0) (nz 0)) (:instance rv-mul-is-fma (x (unbox a (hp))) (y (unbox b (hp))) (mode (rv-mode md)) (f (hp)))
          (:instance unbox-codep (x a) (f (hp))) (:instance unbox-codep (x b) (f (hp)))))))
