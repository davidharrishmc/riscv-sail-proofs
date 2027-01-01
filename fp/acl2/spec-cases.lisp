; spec-cases.lisp
;
; Purpose: The cases into which the proof is split: how far apart the operands are, and which is larger
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "sat")
(include-book "product")
(include-book "kfma9")
(defund in-case (c fin sub d nrm)
  (cond ((equal c t) t)
        ((atom c) (not fin))
        (t (and fin (iff sub (first c)) (or (null (second c)) (<= (second c) d)) (or (null (third c)) (<= d (third c)))
               (case (fourth c) (1 nrm) (2 (not nrm)) (otherwise t))))))
(defund fma-case (c neg-p neg-z rd1 rd2 rd3 f)
  (let* ((x (unbox rd1 f)) (y (unbox rd2 f)) (z (unbox rd3 f)))
    (in-case c (and (finp x f) (finp y f) (finp z f)) (not (equal (logxor neg-p (logxor (sgnf x f) (sgnf y f))) (logxor neg-z (sgnf z f))))
             (- (iex z f) (+ (iex x f) (iex y f))) (and (not (equal (expf x f) 0)) (not (equal (expf y f) 0))))))
