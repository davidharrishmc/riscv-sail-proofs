; conv-more.lisp
;
; Purpose: CVFPU: the conversions with every value of the format input that is not used, and in the unit without half precision
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "conv")
(value-triple (acl2::tshell-ensure))
(fgl::disable-definition rv-mode)
(fgl::add-fgl-rewrite rv-cvt-ff-k)
(fgl::add-fgl-rewrite rv-cvt-if-k)
(fgl::add-fgl-rewrite rv-cvt-fi-k)

; The same instructions with the other values of the format input that they do not use

(ff-thm cvfpu-fcvt-s-h-int64 s h :other 3) (ff-thm cvfpu-fcvt-d-h-int64 d h :other 3) (ff-thm cvfpu-fcvt-d-s-int64 d s :other 3)
(ff-thm cvfpu-fcvt-h-s-int64 h s :other 3) (ff-thm cvfpu-fcvt-h-d-int64 h d :other 3) (ff-thm cvfpu-fcvt-s-d-int64 s d :other 3)
(if-thm cvfpu-fcvt-h-w-other-s h 0 :other 0) (if-thm cvfpu-fcvt-h-wu-other-s h 1 :other 0)
(if-thm cvfpu-fcvt-h-l-other-s h 2 :other 0) (if-thm cvfpu-fcvt-h-lu-other-s h 3 :other 0)
(if-thm cvfpu-fcvt-h-w-other-d h 0 :other 1) (if-thm cvfpu-fcvt-h-wu-other-d h 1 :other 1)
(if-thm cvfpu-fcvt-h-l-other-d h 2 :other 1) (if-thm cvfpu-fcvt-h-lu-other-d h 3 :other 1)
(if-thm cvfpu-fcvt-s-w-other-h s 0 :other 2) (if-thm cvfpu-fcvt-s-wu-other-h s 1 :other 2)
(if-thm cvfpu-fcvt-s-l-other-h s 2 :other 2) (if-thm cvfpu-fcvt-s-lu-other-h s 3 :other 2)
(if-thm cvfpu-fcvt-s-w-other-d s 0 :other 1) (if-thm cvfpu-fcvt-s-wu-other-d s 1 :other 1)
(if-thm cvfpu-fcvt-s-l-other-d s 2 :other 1) (if-thm cvfpu-fcvt-s-lu-other-d s 3 :other 1)
(if-thm cvfpu-fcvt-d-w-other-h d 0 :other 2) (if-thm cvfpu-fcvt-d-wu-other-h d 1 :other 2)
(if-thm cvfpu-fcvt-d-l-other-h d 2 :other 2) (if-thm cvfpu-fcvt-d-lu-other-h d 3 :other 2)
(if-thm cvfpu-fcvt-d-w-other-s d 0 :other 0) (if-thm cvfpu-fcvt-d-wu-other-s d 1 :other 0)
(if-thm cvfpu-fcvt-d-l-other-s d 2 :other 0) (if-thm cvfpu-fcvt-d-lu-other-s d 3 :other 0)
(fi-thm cvfpu-fcvt-w-h-other-s h 0 :other 0) (fi-thm cvfpu-fcvt-wu-h-other-s h 1 :other 0)
(fi-thm cvfpu-fcvt-l-h-other-s h 2 :other 0) (fi-thm cvfpu-fcvt-lu-h-other-s h 3 :other 0)
(fi-thm cvfpu-fcvt-w-h-other-d h 0 :other 1) (fi-thm cvfpu-fcvt-wu-h-other-d h 1 :other 1)
(fi-thm cvfpu-fcvt-l-h-other-d h 2 :other 1) (fi-thm cvfpu-fcvt-lu-h-other-d h 3 :other 1)
(fi-thm cvfpu-fcvt-w-s-other-h s 0 :other 2) (fi-thm cvfpu-fcvt-wu-s-other-h s 1 :other 2)
(fi-thm cvfpu-fcvt-l-s-other-h s 2 :other 2) (fi-thm cvfpu-fcvt-lu-s-other-h s 3 :other 2)
(fi-thm cvfpu-fcvt-w-s-other-d s 0 :other 1) (fi-thm cvfpu-fcvt-wu-s-other-d s 1 :other 1)
(fi-thm cvfpu-fcvt-l-s-other-d s 2 :other 1) (fi-thm cvfpu-fcvt-lu-s-other-d s 3 :other 1)
(fi-thm cvfpu-fcvt-w-d-other-h d 0 :other 2) (fi-thm cvfpu-fcvt-wu-d-other-h d 1 :other 2)
(fi-thm cvfpu-fcvt-l-d-other-h d 2 :other 2) (fi-thm cvfpu-fcvt-lu-d-other-h d 3 :other 2)
(fi-thm cvfpu-fcvt-w-d-other-s d 0 :other 0) (fi-thm cvfpu-fcvt-wu-d-other-s d 1 :other 0)
(fi-thm cvfpu-fcvt-l-d-other-s d 2 :other 0) (fi-thm cvfpu-fcvt-lu-d-other-s d 3 :other 0)

; The unit without half precision, as in CVA6 (FpFmtConfig = 11000)

(ff-thm cvfpu-sd-fcvt-d-s d s :design sv::*conv-sd*) (ff-thm cvfpu-sd-fcvt-s-d s d :design sv::*conv-sd*)
(if-thm cvfpu-sd-fcvt-s-w s 0 :design sv::*conv-sd*) (if-thm cvfpu-sd-fcvt-s-wu s 1 :design sv::*conv-sd*)
(if-thm cvfpu-sd-fcvt-s-l s 2 :design sv::*conv-sd*) (if-thm cvfpu-sd-fcvt-s-lu s 3 :design sv::*conv-sd*)
(if-thm cvfpu-sd-fcvt-d-w d 0 :design sv::*conv-sd*) (if-thm cvfpu-sd-fcvt-d-wu d 1 :design sv::*conv-sd*)
(if-thm cvfpu-sd-fcvt-d-l d 2 :design sv::*conv-sd*) (if-thm cvfpu-sd-fcvt-d-lu d 3 :design sv::*conv-sd*)
(fi-thm cvfpu-sd-fcvt-w-s s 0 :design sv::*conv-sd*) (fi-thm cvfpu-sd-fcvt-wu-s s 1 :design sv::*conv-sd*)
(fi-thm cvfpu-sd-fcvt-l-s s 2 :design sv::*conv-sd*) (fi-thm cvfpu-sd-fcvt-lu-s s 3 :design sv::*conv-sd*)
(fi-thm cvfpu-sd-fcvt-w-d d 0 :design sv::*conv-sd*) (fi-thm cvfpu-sd-fcvt-wu-d d 1 :design sv::*conv-sd*)
(fi-thm cvfpu-sd-fcvt-l-d d 2 :design sv::*conv-sd*) (fi-thm cvfpu-sd-fcvt-lu-d d 3 :design sv::*conv-sd*)
