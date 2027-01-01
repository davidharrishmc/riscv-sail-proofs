; noncomp.lisp
;
; Purpose: CVFPU: compare, minimum, maximum, sign injection and classify give what IEEE 754 and RISC-V say
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "noncomp-rtl")
(include-book "sat")
(include-book "rvfp")
(include-book "order")
(value-triple (acl2::tshell-ensure))
(fgl::add-fgl-rewrite rv-feq-is)
(fgl::add-fgl-rewrite rv-flt-is)
(fgl::add-fgl-rewrite rv-minmax-is)

; For all contents a and b of two 64-bit registers: x and y are the operands, r the 64-bit result, flags the fflags bits.
; op is the operation of fpnew_pkg, rm the field of the instruction.
(defmacro noncomp-thm (name fmt op rm concl)
  (let ((f (case fmt (h '(hp)) (s '(sp)) (otherwise '(dp)))) (res (case fmt (h 'sv::rh) (s 'sv::rs) (otherwise 'sv::rd)))
        (fl (case fmt (h 'sv::flh) (s 'sv::fls) (otherwise 'sv::fld))))
    `(fgl::def-fgl-thm ,name
       :hyp (and (unsigned-byte-p 64 a) (unsigned-byte-p 64 b))
       :concl (let* ((outs (sv::svtv-run (sv::noncomp-run) (list (cons 'sv::a a) (cons 'sv::b b) (cons 'sv::op ,op) (cons 'sv::rm ,rm))))
                     (r (cdr (assoc ',res outs)))
                     (flags (cdr (assoc ',fl outs)))
                     (f ,f) (x (unbox a f)) (y (unbox b f)))
                (declare (ignorable x y))
                ,concl)
       :rule-classes nil)))

; The operations of fpnew_pkg
(defconst *sgnj* 6) (defconst *minmax* 7) (defconst *cmp* 8) (defconst *classify* 9)

(defmacro cmp-thm (name fmt rm spec) `(noncomp-thm ,name ,fmt *cmp* ,rm (mv-let (v fl) ,spec (and (equal r v) (equal flags fl)))))
(cmp-thm cvfpu-fle-h h 0 (rv-flt x y t nil f)) (cmp-thm cvfpu-flt-h h 1 (rv-flt x y nil nil f)) (cmp-thm cvfpu-feq-h h 2 (rv-feq x y f))
(cmp-thm cvfpu-fle-s s 0 (rv-flt x y t nil f)) (cmp-thm cvfpu-flt-s s 1 (rv-flt x y nil nil f)) (cmp-thm cvfpu-feq-s s 2 (rv-feq x y f))
(cmp-thm cvfpu-fle-d d 0 (rv-flt x y t nil f)) (cmp-thm cvfpu-flt-d d 1 (rv-flt x y nil nil f)) (cmp-thm cvfpu-feq-d d 2 (rv-feq x y f))

(defmacro minmax-thm (name fmt rm max) `(noncomp-thm ,name ,fmt *minmax* ,rm (mv-let (v fl) (rv-minmax x y ,max nil f) (and (equal r (box v f)) (equal flags fl)))))
(minmax-thm cvfpu-fmin-h h 0 nil) (minmax-thm cvfpu-fmax-h h 1 t)
(minmax-thm cvfpu-fmin-s s 0 nil) (minmax-thm cvfpu-fmax-s s 1 t)
(minmax-thm cvfpu-fmin-d d 0 nil) (minmax-thm cvfpu-fmax-d d 1 t)

(defmacro sgnj-thm (name fmt rm) `(noncomp-thm ,name ,fmt *sgnj* ,rm (and (equal r (box (rv-sgnj x y ,rm f) f)) (equal flags 0))))
(sgnj-thm cvfpu-fsgnj-h h 0) (sgnj-thm cvfpu-fsgnjn-h h 1) (sgnj-thm cvfpu-fsgnjx-h h 2)
(sgnj-thm cvfpu-fsgnj-s s 0) (sgnj-thm cvfpu-fsgnjn-s s 1) (sgnj-thm cvfpu-fsgnjx-s s 2)
(sgnj-thm cvfpu-fsgnj-d d 0) (sgnj-thm cvfpu-fsgnjn-d d 1) (sgnj-thm cvfpu-fsgnjx-d d 2)

(defmacro class-thm (name fmt) `(noncomp-thm ,name ,fmt *classify* 1 (and (equal r (rv-class x f)) (equal flags 0))))
(class-thm cvfpu-fclass-h h) (class-thm cvfpu-fclass-s s) (class-thm cvfpu-fclass-d d)
