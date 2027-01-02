; addmul-link-d.lisp
;
; Purpose: fma_spec.sv with a constant operand gives the result and the flags of rv-add and rv-mul, in double precision
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "fma-link-d")
(include-book "addmul")
(local (defthm bitp-is (implies (unsigned-byte-p 1 x) (bitp x))))
(defthm add-link-d
  (implies (and (unsigned-byte-p 64 b) (unsigned-byte-p 64 c) (unsigned-byte-p 1 nz) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox (box (one (dp)) (dp)) (dp)) (dp)) (isig (unbox b (dp)) (dp)))))
    (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a (box (one (dp)) (dp))) (cons 'sv::b b) (cons 'sv::c c) (cons 'sv::p p) (cons 'sv::np 0) (cons 'sv::nz nz) (cons 'sv::md md)))))
      (mv-let (r fl) (rv-add (unbox b (dp)) (unbox c (dp)) nz (rv-mode md) (dp))
        (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(bitp-is fmt3 (:e bitp) (:e unsigned-byte-p) (:e equal) (:e dp) (:e stdfmt)))
    :use ((:instance constants-ok (f (dp))) (:instance fma-link-d (a (box (one (dp)) (dp))) (np 0)) (:instance rv-add-is-fma (x (unbox b (dp))) (y (unbox c (dp))) (neg-y nz) (mode (rv-mode md)) (f (dp)))
          (:instance unbox-codep (x b) (f (dp))) (:instance unbox-codep (x c) (f (dp)))))))
(defthm mul-link-d
  (implies (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (unsigned-byte-p 3 md) (<= md 4)
                (equal p (* (isig (unbox a (dp)) (dp)) (isig (unbox b (dp)) (dp)))))
    (let ((outs (sv::svtv-run (sv::spec-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::c (box (mul-zero (rv-mode md) (dp)) (dp))) (cons 'sv::p p) (cons 'sv::np 0) (cons 'sv::nz 0) (cons 'sv::md md)))))
      (mv-let (r fl) (rv-mul (unbox a (dp)) (unbox b (dp)) (rv-mode md) (dp))
        (and (equal (cdr (assoc 'sv::wd outs)) (box r (dp))) (equal (cdr (assoc 'sv::fl outs)) fl)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(bitp-is fmt3 (:e bitp) (:e unsigned-byte-p) (:e equal) (:e dp) (:e stdfmt)))
    :use ((:instance constants-ok (mode (rv-mode md)) (f (dp))) (:instance fma-link-d (c (box (mul-zero (rv-mode md) (dp)) (dp))) (np 0) (nz 0)) (:instance rv-mul-is-fma (x (unbox a (dp))) (y (unbox b (dp))) (mode (rv-mode md)) (f (dp)))
          (:instance unbox-codep (x a) (f (dp))) (:instance unbox-codep (x b) (f (dp)))))))
