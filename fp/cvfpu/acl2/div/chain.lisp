; chain.lisp
;
; Purpose: A whole division of CVFPU, from reset to the result, step by step
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "rounds-a")
(include-book "rounds-b")
(include-book "start")
(include-book "special")
(include-book "close16")
(value-triple (acl2::tshell-ensure))

(defmacro inp (s) `(svex-env-lookup ',s env))
(defmacro the-run () '(svtv-run (div-run) env))
(defmacro sg (s k) `(svex-env-lookup ',(nm s k) (the-run)))
(defmacro the-f () '(fmtf fmt))
(defmacro the-x () '(rtl::unbox (inp a) (fmtf fmt)))
(defmacro the-y () '(rtl::unbox (inp b) (fmtf fmt)))
; The operands, the rounding mode and the format are free.  The last condition says that no cut is used, so this is the unit as it is.
(defund-nx inputs-ok (fmt env)
  (and (equal (inp op) 4) (equal (inp fmt) fmt) (fmt-ok fmt) (unsigned-byte-p 64 (inp a)) (unsigned-byte-p 64 (inp b)) (unsigned-byte-p 3 (inp rm)) (<= (inp rm) 4)
       (svtv-override-triplemaplist-envs-match (div-run-triplemaplist) env nil)))
(defun eqs (s v i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(equal (sg ,s ,i) ,v) (eqs s v (1+ i) n))))
(defun regs-at (j) (declare (xargs :mode :program)) `(rtl::regs-ok ,j (sg "R" ,j) (sg "Q" ,j) (sg "QM" ,j) (sg "D" ,j) (sg "BS" ,j) (dvd (the-x))))
(defconst *ground* '((:type-prescription last-of) (:e binary-+) (:e unary--) (:e binary-*) (:e expt) (:e =) (:e equal) (:e not) (:e natp) (:e posp) (:e integerp) (:e <) (:e unsigned-byte-p) (:e zp) (:e rtl::wt) (:e last-of) (:e fmt-ok) (:e ash) (:e loghead)))

; AT-j: the unit is about to do round j.  END-j: round j was the last one.
(defmacro def-preds (j)
  `(progn
     (defund-nx ,(nm "AT-" j) (fmt env)
       (and (not (nodigits (the-x) (the-y) (the-f))) (<= ,j (last-of fmt)) ,@(eqs "LAST" 0 0 (1- j)) ,@(eqs "VALID" 0 0 (+ 2 j)) ,(regs-at j) (equal (sg "D" ,j) (dvs (the-y)))))
     (defund-nx ,(nm "END-" j) (fmt env)
       (and (not (nodigits (the-x) (the-y) (the-f))) (<= ,j (last-of fmt)) ,@(eqs "LAST" 0 0 (1- j)) (equal (sg "LAST" ,j) 1) ,@(eqs "VALID" 0 0 (+ 3 j)) ,(regs-at (1+ j)) (equal (sg "D" ,(1+ j)) (dvs (the-y)))
            (equal (sg "RS" ,(1+ j)) (if (logbitp 60 (sg "R" ,(1+ j))) 1 0)) (or (equal (sg "SK" ,j) 1) (equal ,j (last-of fmt)) (equal (sg "R" ,(1+ j)) 0))))))
(def-preds 0) (def-preds 1) (def-preds 2) (def-preds 3) (def-preds 4) (def-preds 5) (def-preds 6) (def-preds 7) (def-preds 8) (def-preds 9) (def-preds 10) (def-preds 11) (def-preds 12) (def-preds 13)

; A remainder of zero stays zero
(fgl::def-fgl-thm zero-stays :hyp (and (unsigned-byte-p 56 d) (<= (expt 2 55) d)) :concl (equal (rtl::rem-next 0 d) 0) :rule-classes nil)
(defthm regs-open
  (implies (rtl::regs-ok j r q qm d bs x) (and (unsigned-byte-p 61 r) (unsigned-byte-p 58 q) (unsigned-byte-p 58 qm) (unsigned-byte-p 56 d) (unsigned-byte-p 7 bs) (<= (expt 2 55) d) (div-regs j q qm d bs)))
  :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::regs-ok div-regs rtl::quo-ok) (logtail)))))
(defthm next-in (implies (and (natp j) (<= j (last-of fmt)) (not (equal j (last-of fmt)))) (<= (1+ j) (last-of fmt))) :rule-classes nil :hints (("Goal" :in-theory (enable last-of))))
(defthm no-14 (<= (last-of fmt) 13) :rule-classes nil :hints (("Goal" :in-theory (enable last-of))))
(defthm fmt-3 (implies (fmt-ok fmt) (unsigned-byte-p 3 fmt)) :rule-classes nil :hints (("Goal" :in-theory (enable fmt-ok))))
(defthmd plus-order (equal (+ (+ a b) c) (+ c a b)))
(defmacro def-go (j)
  (let ((i (1+ j)))
    `(defthm ,(nm "GO-" j)
       (implies (and (inputs-ok fmt env) (,(nm "AT-" j) fmt env)) (or ,@(and (< j 13) `((,(nm "AT-" i) fmt env))) (,(nm "END-" j) fmt env)))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(inputs-ok ,(nm "AT-" j) ,@(and (< j 13) (list (nm "AT-" i))) ,(nm "END-" j) rtl::quo-next plus-order) *ground*))
                :use (,(nm "DIV-ROUND-" j) fmt-3 (:instance next-in (j ,j)) ,@(and (= j 13) '(no-14)) (:instance zero-stays (d (sg "D" ,j)))
                      (:instance regs-open (j ,j) (r (sg "R" ,j)) (q (sg "Q" ,j)) (qm (sg "QM" ,j)) (d (sg "D" ,j)) (bs (sg "BS" ,j)) (x (dvd (the-x))))
                      (:instance rtl::regs-step (rtl::j ,j) (rtl::r (sg "R" ,j)) (rtl::q (sg "Q" ,j)) (rtl::qm (sg "QM" ,j)) (rtl::d (sg "D" ,j)) (rtl::bs (sg "BS" ,j)) (rtl::x (dvd (the-x))))))))))
(def-go 0) (def-go 1) (def-go 2) (def-go 3) (def-go 4) (def-go 5) (def-go 6) (def-go 7) (def-go 8) (def-go 9) (def-go 10) (def-go 11) (def-go 12) (def-go 13)
