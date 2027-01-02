; sqchain.lisp
;
; Purpose: A whole square root of CVFPU, from reset to the last round, step by step
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqrounds-a")
(include-book "sqrounds-b")
(include-book "sqstart")
(include-book "sqspecial")
(include-book "sqclose16")
(value-triple (acl2::tshell-ensure))

(defmacro inp (s) `(svex-env-lookup ',s env))
(defmacro the-run () '(svtv-run (div-run) env))
(defmacro sg (s k) `(svex-env-lookup ',(nm s k) (the-run)))
(defmacro the-f () '(fmtf fmt))
(defmacro the-x () '(rtl::unbox (inp a) (fmtf fmt)))
(defmacro radicand () '(sq-start (the-x) (the-f)))
; The operand, the rounding mode and the format are free, and so is the second operand, which a square root does not use.
; The last condition says that no cut is used, so this is the unit as it is.
(defund-nx sqrt-inputs-ok (fmt env)
  (and (equal (inp op) 5) (equal (inp fmt) fmt) (fmt-ok fmt) (unsigned-byte-p 64 (inp a)) (unsigned-byte-p 64 (inp b)) (unsigned-byte-p 3 (inp rm)) (<= (inp rm) 4)
       (svtv-override-triplemaplist-envs-match (div-run-triplemaplist) env nil)))
(defun eqs (s v i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(equal (sg ,s ,i) ,v) (eqs s v (1+ i) n))))
(defun root-at (j) (declare (xargs :mode :program))
  (if (= j 0) '(and (equal (sg "R" 0) (radicand)) (unsigned-byte-p 61 (sg "R" 0)) (<= (expt 2 52) (sg "R" 0)) (< (sg "R" 0) (expt 2 54)) (equal (sg "Q" 0) 0) (equal (sg "QM" 0) 0) (integerp (radicand)) (unsigned-byte-p 7 (sg "BS" 0)))
    `(and (rtl::sq-regs ,j (sg "R" ,j) (sg "Q" ,j) (sg "QM" ,j) (sg "BS" ,j) (radicand)) (unsigned-byte-p 58 (sg "QM" ,j)) (unsigned-byte-p 7 (sg "BS" ,j)) (integerp (radicand)))))
(defconst *sq-ground* '((:type-prescription last-of) (:type-prescription sq-start) (:e binary-+) (:e unary--) (:e binary-*) (:e expt) (:e =) (:e equal) (:e not) (:e natp) (:e posp) (:e integerp) (:e <) (:e unsigned-byte-p) (:e zp) (:e last-of) (:e fmt-ok) (:e ash) (:e loghead)))

; SQ-AT-j: the unit is about to do round j.  SQ-END-j: round j was the last one.
(defmacro def-sq-preds (j)
  `(progn
     (defund-nx ,(nm "SQ-AT-" j) (fmt env)
       (and (not (nodigits1 (the-x) (the-f))) (<= ,j (last-of fmt)) ,@(eqs "LAST" 0 0 (1- j)) ,@(eqs "VALID" 0 0 (+ 2 j)) ,(root-at j)))
     (defund-nx ,(nm "SQ-END-" j) (fmt env)
       (and (not (nodigits1 (the-x) (the-f))) (<= ,j (last-of fmt)) ,@(eqs "LAST" 0 0 (1- j)) (equal (sg "LAST" ,j) 1) ,@(eqs "VALID" 0 0 (+ 3 j)) ,(root-at (1+ j))
            (equal (sg "RS" ,(1+ j)) (if (logbitp 60 (sg "R" ,(1+ j))) 1 0)) (or (equal (sg "SK" ,j) 1) ,@(and (< 0 j) `((equal ,j (last-of fmt)) (equal (sg "R" ,(1+ j)) 0))))))))
(def-sq-preds 0) (def-sq-preds 1) (def-sq-preds 2) (def-sq-preds 3) (def-sq-preds 4) (def-sq-preds 5) (def-sq-preds 6) (def-sq-preds 7) (def-sq-preds 8) (def-sq-preds 9) (def-sq-preds 10) (def-sq-preds 11) (def-sq-preds 12) (def-sq-preds 13)

(defthm sq-open
  (implies (rtl::sq-regs j r s sm bs x) (and (unsigned-byte-p 61 r) (unsigned-byte-p 58 s) (rtl::sq-form j s sm bs) (rtl::sq-rule j (rtl::rval r) s x))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::sq-regs) (rtl::sq-form rtl::sq-near rtl::rval)))))
; The sum is written with the constant first, as in the theorems about the rounds
(defthm next-open
  (implies (rtl::next-regs j r1 s1 w x) (and (equal (loghead 58 s1) s1) (equal (loghead 58 (+ (- w) s1)) (+ (- w) s1)) (unsigned-byte-p 58 (+ (- w) s1)) (rtl::sq-regs (1+ j) r1 s1 (+ (- w) s1) (loghead 7 (ash s1 -50)) x))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::next-regs) (rtl::sq-regs loghead ash)))))
(defthm row-7 (unsigned-byte-p 7 (loghead 7 v)) :rule-classes nil)
(defthm sq-next-in (implies (and (natp j) (<= j (last-of fmt)) (not (equal j (last-of fmt)))) (<= (1+ j) (last-of fmt))) :rule-classes nil :hints (("Goal" :in-theory (enable last-of))))
(defthm sq-last (and (<= (last-of fmt) 13) (not (equal 0 (last-of fmt)))) :rule-classes nil :hints (("Goal" :in-theory (enable last-of))))
(defthm sq-fmt-3 (implies (fmt-ok fmt) (unsigned-byte-p 3 fmt)) :rule-classes nil :hints (("Goal" :in-theory (enable fmt-ok))))
(defthm bits-int (implies (unsigned-byte-p 61 r) (integerp r)) :rule-classes nil)
(defthm start-not-0 (implies (<= (expt 2 52) r) (not (equal r 0))) :rule-classes nil)
; A remainder of zero stays zero
(defmacro def-zero (j)
  `(fgl::def-fgl-thm ,(nm "SQ-ZERO-" j) :hyp (and (unsigned-byte-p 58 s) (unsigned-byte-p 7 bs) (rtl::sq-form ,j s sm bs)) :concl (equal (rtl::sq-rem1 ,j ,(expt 2 (- 54 (* 4 j))) 0 s bs) 0) :rule-classes nil))
(def-zero 1) (def-zero 2) (def-zero 3) (def-zero 4) (def-zero 5) (def-zero 6) (def-zero 7) (def-zero 8) (def-zero 9) (def-zero 10) (def-zero 11) (def-zero 12) (def-zero 13)
(defmacro def-sq-go (j)
  (let ((i (1+ j)) (w (expt 2 (- 54 (* 4 j)))) (regs `((rtl::r (sg "R" ,j)) (rtl::s (sg "Q" ,j)) (rtl::bs (sg "BS" ,j)))) (new `((r1 (rtl::sq-rem1 ,j ,(expt 2 (- 54 (* 4 j))) (sg "R" ,j) (sg "Q" ,j) (sg "BS" ,j))) (s1 (rtl::sq-s1 ,j ,(expt 2 (- 54 (* 4 j))) (sg "R" ,j) (sg "Q" ,j) (sg "BS" ,j))))))
    `(defthm ,(nm "SQ-GO-" j)
       (implies (and (sqrt-inputs-ok fmt env) (,(nm "SQ-AT-" j) fmt env)) (or ,@(and (< j 13) `((,(nm "SQ-AT-" i) fmt env))) (,(nm "SQ-END-" j) fmt env)))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(sqrt-inputs-ok ,(nm "SQ-AT-" j) ,@(and (< j 13) (list (nm "SQ-AT-" i))) ,(nm "SQ-END-" j)) *sq-ground*))
                :use (,(nm "SQRT-ROUND-" j) sq-fmt-3 sq-last (:instance sq-next-in (j ,j))
                      ,@(if (= j 0) `((:instance rtl::rule-start (rtl::r (sg "R" 0))) (:instance start-not-0 (r (sg "R" 0))) (:instance bits-int (r (sg "R" 0))))
                          `((:instance sq-open (j ,j) (r (sg "R" ,j)) (s (sg "Q" ,j)) (sm (sg "QM" ,j)) (bs (sg "BS" ,j)) (x (radicand))) (:instance ,(nm "SQ-ZERO-" j) (s (sg "Q" ,j)) (sm (sg "QM" ,j)) (bs (sg "BS" ,j)))))
                      (:instance ,(intern-in-package-of-symbol (symbol-name (nm "DOES-" j)) 'rtl::sq-dig) ,@regs ,@(and (< 0 j) `((rtl::sm (sg "QM" ,j)) (rtl::x (radicand)))))
                      (:instance rtl::step-common (rtl::j ,j) (rtl::w ,w) ,@regs (rtl::x (radicand)))
                      (:instance next-open (j ,j) (w ,w) ,@new (x (radicand))) (:instance row-7 (v (ash ,(cadr (cadr new)) -50)))))))))
(def-sq-go 0) (def-sq-go 1) (def-sq-go 2) (def-sq-go 3) (def-sq-go 4) (def-sq-go 5) (def-sq-go 6) (def-sq-go 7) (def-sq-go 8) (def-sq-go 9) (def-sq-go 10) (def-sq-go 11) (def-sq-go 12) (def-sq-go 13)
