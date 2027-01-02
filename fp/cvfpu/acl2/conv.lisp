; conv.lisp
;
; Purpose: CVFPU: conversions between formats and between integer and floating point give what IEEE 754 and RISC-V say
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "conv-rtl")
(include-book "sat")
(include-book "rvfp")
(include-book "karith")
(value-triple (acl2::tshell-ensure))
; Keep the rounding mode closed so that the rules below replace the specification by the integer models.
(fgl::disable-definition rv-mode)
(fgl::add-fgl-rewrite rv-cvt-ff-k)
(fgl::add-fgl-rewrite rv-cvt-if-k)
(fgl::add-fgl-rewrite rv-cvt-fi-k)

; The formats of fpnew_pkg.  Its operations are F2F = 10, F2I = 11, I2F = 12
(defun fmt-no (f) (case f (s 0) (d 1) (otherwise 2)))
(defmacro fmt-of (f) (case f (h '(hp)) (s '(sp)) (otherwise '(dp))))

; For all contents a of a 64-bit register and the five rounding modes: r is the 64-bit result, flags the fflags bits.
; The operation and the formats are constants already when the RTL is made into a function (run-<name>).  With an input signal as the
; format, 2**exp_bits(dst_fmt) in the RTL becomes too large for ACL2.
(defmacro conv-thm (name op uns src dst ifmt design concl)
  (let ((run (intern-in-package-of-symbol (concatenate 'string "RUN-" (symbol-name name)) name)))
    `(progn
       (sv::defsvtv$ ,run
         :design ,design
         :phases ((:label p :inputs (("a" a) ("op" ,op) ("uns" ,uns) ("rm" rm) ("src" ,src) ("dst" ,dst) ("ifmt" ,ifmt)) :outputs (("r" r) ("fl" fl)))))
       (fgl::def-fgl-thm ,name
         :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 3 rm) (<= rm 4))
         :concl (let* ((outs (sv::svtv-run (,run) (list (cons 'a a) (cons 'rm rm)))) (r (cdr (assoc 'r outs))) (flags (cdr (assoc 'fl outs))))
                  ,concl)
         :rule-classes nil))))

; Every instruction leaves one format input without a use: other is its value.  It is INT32 (2) for a conversion between formats, and otherwise
; the other floating-point format, here the same as the one in use.  conv-more.lisp has the other values, and the unit without half precision.

; Format to format
(defmacro ff-thm (name dst src &key (other '2) (design 'sv::*conv*))
  `(conv-thm ,name 10 0 ,(fmt-no src) ,(fmt-no dst) ,other ,design
     (mv-let (v fl) (rv-cvt-ff (unbox a (fmt-of ,src)) (rv-mode rm) (fmt-of ,src) (fmt-of ,dst))
       (and (equal r (box v (fmt-of ,dst))) (equal flags fl)))))
(ff-thm cvfpu-fcvt-s-h s h) (ff-thm cvfpu-fcvt-d-h d h) (ff-thm cvfpu-fcvt-d-s d s)
(ff-thm cvfpu-fcvt-h-s h s) (ff-thm cvfpu-fcvt-h-d h d) (ff-thm cvfpu-fcvt-s-d s d)

; Integer to floating point.  ty: 0 w, 1 wu, 2 l, 3 lu
(defund int-src (ty a) (case ty (0 (acl2::logext 32 a)) (1 (acl2::loghead 32 a)) (2 (acl2::logext 64 a)) (otherwise (acl2::loghead 64 a))))
(defmacro if-thm (name dst ty &key other (design 'sv::*conv*))
  `(conv-thm ,name 12 ,(mod ty 2) ,(or other (fmt-no dst)) ,(fmt-no dst) ,(if (< ty 2) 2 3) ,design
     (mv-let (v fl) (rv-cvt-if (int-src ,ty a) (rv-mode rm) (fmt-of ,dst))
       (and (equal r (box v (fmt-of ,dst))) (equal flags fl)))))
(if-thm cvfpu-fcvt-h-w h 0) (if-thm cvfpu-fcvt-h-wu h 1) (if-thm cvfpu-fcvt-h-l h 2) (if-thm cvfpu-fcvt-h-lu h 3)
(if-thm cvfpu-fcvt-s-w s 0) (if-thm cvfpu-fcvt-s-wu s 1) (if-thm cvfpu-fcvt-s-l s 2) (if-thm cvfpu-fcvt-s-lu s 3)
(if-thm cvfpu-fcvt-d-w d 0) (if-thm cvfpu-fcvt-d-wu d 1) (if-thm cvfpu-fcvt-d-l d 2) (if-thm cvfpu-fcvt-d-lu d 3)

; Floating point to integer.  The 32-bit results are sign-extended, those of wu too
(defund int-lo (ty) (case ty (0 (- (expt 2 31))) (2 (- (expt 2 63))) (otherwise 0)))
(defund int-hi (ty) (1- (expt 2 (case ty (0 31) (1 32) (2 63) (otherwise 64)))))
(defund int-reg (ty r) (acl2::loghead 64 (if (< ty 2) (acl2::logext 32 r) r)))
(defmacro fi-thm (name src ty &key other (design 'sv::*conv*))
  `(conv-thm ,name 11 ,(mod ty 2) ,(fmt-no src) ,(or other (fmt-no src)) ,(if (< ty 2) 2 3) ,design
     (mv-let (v fl) (rv-cvt-fi (unbox a (fmt-of ,src)) (rv-mode rm) (fmt-of ,src) (int-lo ,ty) (int-hi ,ty))
       (and (equal r (int-reg ,ty v)) (equal flags fl)))))
(fi-thm cvfpu-fcvt-w-h h 0) (fi-thm cvfpu-fcvt-wu-h h 1) (fi-thm cvfpu-fcvt-l-h h 2) (fi-thm cvfpu-fcvt-lu-h h 3)
(fi-thm cvfpu-fcvt-w-s s 0) (fi-thm cvfpu-fcvt-wu-s s 1) (fi-thm cvfpu-fcvt-l-s s 2) (fi-thm cvfpu-fcvt-lu-s s 3)
(fi-thm cvfpu-fcvt-w-d d 0) (fi-thm cvfpu-fcvt-wu-d d 1) (fi-thm cvfpu-fcvt-l-d d 2) (fi-thm cvfpu-fcvt-lu-d d 3)
