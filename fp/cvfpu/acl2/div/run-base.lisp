; run-base.lisp
;
; Purpose: What the registers of the divide unit must hold in each round, and what the operands look like to the unit
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "div-run")
(include-book "round-rtl")
(include-book "karith")

(defun names (s l) (declare (xargs :mode :program)) (if (atom l) nil (cons (nm s (car l)) (names s (cdr l)))))
(defun upto0 (n) (declare (xargs :mode :program)) (if (< n 0) nil (append (upto0 (1- n)) (list n))))
(defun zeros (l) (declare (xargs :mode :program)) (if (atom l) nil (cons (list 'equal (car l) 0) (zeros (cdr l)))))
(defund fmt-ok (fmt) (or (equal fmt 0) (equal fmt 1) (equal fmt 2)))
(defund last-of (fmt) (case fmt (0 6) (1 13) (otherwise 3)))
; The registers of round j hold a divisor of the right size, the table row that belongs to it, and a quotient pair that fits
(defund div-regs (j q qm d bs) (and (<= (expt 2 55) d) (equal bs (loghead 7 (ash d -49))) (rtl::quo-ok j q qm)))

; An operand as a number with its top bit at place 63, and the exponent that goes with it: |x| = nman * 2^nex
(defund nman (x f) (mv-let (m j) (rtl::nrm (rtl::isig x f) 6 64) (declare (ignore j)) m))
(defund nex (x f) (mv-let (m j) (rtl::nrm (rtl::isig x f) 6 64) (declare (ignore m)) (- (rtl::iex x f) j)))
(defund fmtf (fmt) (case fmt (0 (rtl::sp)) (1 (rtl::dp)) (otherwise (rtl::hp))))
; The cases that need no digits
(defund nodigits (x y f) (or (rtl::nanp x f) (rtl::infp x f) (rtl::zerp x f) (rtl::nanp y f) (rtl::infp y f) (rtl::zerp y f)))
(defund expn (x y f) (- (nex x f) (nex y f)))
; The exponent is so large or so small that the unit does not divide: certainly an overflow, or certainly less than half of the smallest number
(defund far (e fmt) (case fmt (0 (or (< 128 e) (< e -150))) (1 (or (< 1024 e) (< e -1075))) (otherwise (or (< 16 e) (< e -25)))))
