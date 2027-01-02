; sqrt.lisp
;
; Purpose: The square root unit of CVFPU gives what RISC-V specifies, for all operands, rounding modes and formats, with the right flags
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqchain")
(include-book "sqpost-h")
(include-book "sqpost-s")
(include-book "sqpost-d-a")
(include-book "sqpost-d-b")

; The result appears in cycle k after the operand, not before, and it is right.  Flags: NV 16, DZ 8, OF 4, UF 2, NX 1.
(defmacro root-in (k)
  `(and ,@(eqs "VALID" 0 0 (1- k)) (equal (sg "VALID" ,k) 1)
        (equal (sg "RES" ,k) (rtl::box (mv-nth 0 (rtl::rv-sqrt (the-x) (rtl::rv-mode (inp rm)) (the-f))) (the-f)))
        (equal (sg "FL" ,k) (mv-nth 1 (rtl::rv-sqrt (the-x) (rtl::rv-mode (inp rm)) (the-f))))))
(defconst *sq-more* (append '(mv-nth car-cons cdr-cons (:e fmtf)) *sq-ground*))

; The start
(defthm special-root-is (implies (nodigits1 x f) (equal (rtl::rv-sqrt x mode f) (special-root x f))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::rv-sqrt special-root nodigits1) (rtl::rv-round rtl::decode rtl::qsqrt)) :use ((:instance rtl::snan-nan-16 (rtl::x x) (rtl::f f))))))
(defthm row-ok-0 (implies (equal b (loghead 7 v)) (unsigned-byte-p 7 b)) :rule-classes nil)
(defmacro def-sq-begin (fmt)
  `(defthm ,(nm "SQ-BEGIN-" fmt)
     (implies (sqrt-inputs-ok ,fmt env) (let ((fmt ,fmt)) (if (nodigits1 (the-x) (the-f)) (root-in 6) (sq-at-0 fmt env))))
     :rule-classes nil
     :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(sqrt-inputs-ok sq-at-0) *sq-more*))
              :use (,(nm "SQRT-START-" fmt) ,(nm "SQRT-SPECIAL-" fmt) sqrt-early (:instance special-root-is (x (rtl::unbox (inp a) (fmtf ,fmt))) (f (fmtf ,fmt)) (mode (rtl::rv-mode (inp rm)))))))))
(def-sq-begin 0) (def-sq-begin 1) (def-sq-begin 2)

(defthm sq-md-nat (implies (unsigned-byte-p 3 (svex-env-lookup 'rm env)) (natp (svex-env-lookup 'rm env))) :rule-classes nil)
(defthm exp-int (implies (root-e-ok (sq-exp x f) fmt) (integerp (sq-exp x f))) :rule-classes nil :hints (("Goal" :in-theory (enable sq-exp))))
(defthm regs-bits (implies (rtl::sq-regs j r s sm bs x) (and (unsigned-byte-p 61 r) (unsigned-byte-p 58 s))) :rule-classes nil :hints (("Goal" :use sq-open)))
(defmacro def-sq-finish (fmt m)
  (let* ((i (1+ m)) (e `(sg "E" ,m)) (x `(rtl::unbox (inp a) (fmtf ,fmt))))
    `(defthm ,(div-name "SQ-FINISH-" fmt m)
       (implies (and (sqrt-inputs-ok ,fmt env) (,(nm "SQ-END-" m) ,fmt env)) ,(if (= m 0) nil `(let ((fmt ,fmt)) (root-in ,(+ 6 m)))))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(sqrt-inputs-ok ,(nm "SQ-END-" m)) *sq-more*))
                :use (,(div-name "SQRT-EXPO-" fmt m)
                      ,@(and (< 0 m)
                          `(,(div-name "SQRT-POST-" fmt m) ,(nm "SQRT-START-" fmt) sq-md-nat (:instance exp-int (fmt ,fmt) (x ,x) (f (fmtf ,fmt))) (:instance exp-fits (fmt ,fmt) (e (sq-exp ,x (fmtf ,fmt))))
                            (:instance regs-bits (j ,i) (r (sg "R" ,i)) (s (sg "Q" ,i)) (sm (sg "QM" ,i)) (bs (sg "BS" ,i)) (x (sq-start ,x (fmtf ,fmt))))
                            (:instance close-root (fmt ,fmt) (f (fmtf ,fmt)) (a (inp a)) (x ,x) (md (inp rm)) (e ,e) (m ,m) (r (sg "R" ,i)) (q (sg "Q" ,i)) (qm (sg "QM" ,i)) (bs (sg "BS" ,i)))))))))))
(def-sq-finish 2 0) (def-sq-finish 2 1) (def-sq-finish 2 2) (def-sq-finish 2 3)
(def-sq-finish 0 0) (def-sq-finish 0 1) (def-sq-finish 0 2) (def-sq-finish 0 3) (def-sq-finish 0 4) (def-sq-finish 0 5) (def-sq-finish 0 6)
(def-sq-finish 1 0) (def-sq-finish 1 1) (def-sq-finish 1 2) (def-sq-finish 1 3) (def-sq-finish 1 4) (def-sq-finish 1 5) (def-sq-finish 1 6) (def-sq-finish 1 7) (def-sq-finish 1 8) (def-sq-finish 1 9) (def-sq-finish 1 10) (def-sq-finish 1 11) (def-sq-finish 1 12) (def-sq-finish 1 13)

; ROOT-IN-k: the result appears in cycle k after the operand
(defmacro def-sq-done (k) `(defund-nx ,(nm "ROOT-IN-" k) (fmt env) (root-in ,k)))
(def-sq-done 6) (def-sq-done 7) (def-sq-done 8) (def-sq-done 9) (def-sq-done 10) (def-sq-done 11) (def-sq-done 12) (def-sq-done 13) (def-sq-done 14) (def-sq-done 15) (def-sq-done 16) (def-sq-done 17) (def-sq-done 18) (def-sq-done 19)
(defun sq-calls (s i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(,(nm s i) fmt env) (sq-calls s (1+ i) n))))
(defun sq-ends (fmt i n) (declare (xargs :mode :program)) (if (< n i) nil (cons (div-name "SQ-ENDS-" fmt i) (sq-ends fmt (1+ i) n))))
(defun sq-gos (fmt i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(:instance ,(nm "SQ-GO-" i) (fmt ,fmt)) (sq-gos fmt (1+ i) n))))
(defun sq-finishes (fmt m n) (declare (xargs :mode :program))
  (if (< n m) nil
    (cons `(defthm ,(div-name "SQ-ENDS-" fmt m)
             (implies (and (sqrt-inputs-ok ,fmt env) (,(nm "SQ-END-" m) ,fmt env)) ,(if (= m 0) nil `(,(nm "ROOT-IN-" (+ 6 m)) ,fmt env)))
             :rule-classes nil
             :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(,(nm "ROOT-IN-" (+ 6 m)) (:e equal))) :use ,(div-name "SQ-FINISH-" fmt m))))
          (sq-finishes fmt (1+ m) n))))
; The whole square root.  sqrt-inputs-ok: any operand, format and rounding mode.  The result appears in one of the cycles 6 to 6 + (last-of fmt), and not before.
(defmacro def-root (name fmt)
  (let ((n (last-of fmt)))
    `(progn
       ,@(sq-finishes fmt 0 n)
       ,@(and (< n 13) `((defthm ,(nm "SQ-OVER-" fmt) (not (,(nm "SQ-AT-" (1+ n)) ,fmt env)) :rule-classes nil :hints (("Goal" :in-theory (union-theories (theory 'minimal-theory) (append '(,(nm "SQ-AT-" (1+ n))) *sq-ground*)))))))
       (defthm ,(nm "SQ-STARTS-" fmt) (implies (sqrt-inputs-ok ,fmt env) (or (root-in-6 ,fmt env) (sq-at-0 ,fmt env))) :rule-classes nil
         :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(root-in-6)) :use ,(nm "SQ-BEGIN-" fmt))))
       (defthm ,name
         (let ((fmt ,fmt)) (implies (sqrt-inputs-ok fmt env) (or ,@(sq-calls "ROOT-IN-" 6 (+ 6 n)))))
         :rule-classes nil
         :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory) :use (,(nm "SQ-STARTS-" fmt) ,@(and (< n 13) (list (nm "SQ-OVER-" fmt))) ,@(sq-ends fmt 0 n) ,@(sq-gos fmt 0 n))))))))
(def-root cvfpu-fsqrt-h 2)
(def-root cvfpu-fsqrt-s 0)
(def-root cvfpu-fsqrt-d 1)
