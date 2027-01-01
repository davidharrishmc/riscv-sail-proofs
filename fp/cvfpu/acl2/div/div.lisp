; div.lisp
;
; Purpose: The divide unit of CVFPU gives what RISC-V specifies, for all operands, rounding modes and formats, with the right flags
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "chain")
(include-book "expo")
(include-book "post-h")
(include-book "post-s")
(include-book "post-d-a")
(include-book "post-d-b")

; The result appears in cycle k after the operands, not before, and it is right.  Flags: NV 16, DZ 8, OF 4, UF 2, NX 1.
(defun valids (k) (declare (xargs :mode :program)) (eqs "VALID" 0 0 (1- k)))
(defmacro done-in (k)
  `(and ,@(valids k) (equal (sg "VALID" ,k) 1)
        (equal (sg "RES" ,k) (rtl::box (mv-nth 0 (rtl::rv-div (the-x) (the-y) (rtl::rv-mode (inp rm)) (the-f))) (the-f)))
        (equal (sg "FL" ,k) (mv-nth 1 (rtl::rv-div (the-x) (the-y) (rtl::rv-mode (inp rm)) (the-f))))))
(defconst *more* (append '(mv-nth car-cons cdr-cons (:e fmtf)) *ground*))

; The start
(local (defthm start-shift
  (implies (and (rtl::stdfmt f) (<= (rtl::prec f) 53) (rtl::codep x f) (not (rtl::zerp x f)))
           (let ((n (rtl::nman x f))) (and (integerp n) (unsigned-byte-p 64 n) (<= (expt 2 63) n) (equal (ash n -10) (/ n (expt 2 10))) (equal (ash n -8) (/ n (expt 2 8))))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (disable rtl::stdfmt rtl::prec rtl::codep rtl::zerp ash)
           :use ((:instance rtl::decode-num (rtl::x x) (rtl::f f)) (:instance rtl::num-is (rtl::x x) (rtl::f f)) (:instance rtl::opnd-is (rtl::x x) (rtl::f f)) (:instance rtl::mag-facts (rtl::x x) (rtl::f f)))))))
(defthm start-is
  (implies (and (fmt-ok fmt) (equal f (fmtf fmt)) (equal x (rtl::unbox a f)) (equal y (rtl::unbox b f)) (not (nodigits x y f)))
           (and (equal (nman x f) (rtl::nman x f)) (equal (nman y f) (rtl::nman y f))
                (rtl::regs-ok 0 (ash (rtl::nman x f) -10) 0 0 (ash (rtl::nman y f) -8) (ash (rtl::nman y f) -57) (ash (rtl::nman x f) -10))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
           :use (fmt-facts plain-ok same-man (:instance same-man (x y)) (:instance codes-ok (v a)) (:instance codes-ok (v b)) (:instance start-shift (x x)) (:instance start-shift (x y))
                 (:instance rtl::regs-start (rtl::nx (rtl::nman x f)) (rtl::ny (rtl::nman y f)))))))
(defthm special-is (implies (nodigits x y f) (equal (rtl::rv-div x y mode f) (special-out x y f))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::rv-div special-out nodigits) (rtl::rv-round rtl::decode)) :use ((:instance rtl::snan-nan-16 (rtl::x x) (rtl::f f)) (:instance rtl::snan-nan-16 (rtl::x y) (rtl::f f))))))
(defmacro def-begin (fmt)
  `(defthm ,(nm "BEGIN-" fmt)
     (implies (inputs-ok ,fmt env) (let ((fmt ,fmt)) (if (nodigits (the-x) (the-y) (the-f)) (done-in 6) (at-0 fmt env))))
     :rule-classes nil
     :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(inputs-ok at-0) *more*))
              :use (,(nm "DIV-START-" fmt) ,(nm "DIV-SPECIAL-" fmt) div-early (:instance start-is (fmt ,fmt) (f (fmtf ,fmt)) (a (inp a)) (b (inp b)) (x (rtl::unbox (inp a) (fmtf ,fmt))) (y (rtl::unbox (inp b) (fmtf ,fmt))))
                    (:instance special-is (x (rtl::unbox (inp a) (fmtf ,fmt))) (y (rtl::unbox (inp b) (fmtf ,fmt))) (f (fmtf ,fmt)) (mode (rtl::rv-mode (inp rm)))))))))
(def-begin 0) (def-begin 1) (def-begin 2)

; The one digit of a unit that skips the other rounds
(local (defthm mono (implies (and (rationalp a) (rationalp b) (posp d) (< (* a d) (* b d))) (< a b)) :rule-classes nil :hints (("Goal" :nonlinearp t))))
(local (defthm first-lin
  (implies (and (integerp x) (posp d) (< d (* 8 x)) (< (* 2 x) d) (rationalp p) (<= p (* (expt 2 58) x)) (< (* (expt 2 58) x) (+ p (* (expt 2 54) d))))
           (and (< p (* (expt 2 57) d)) (< (* (expt 2 55) d) (+ p (* (expt 2 54) d)))))
  :rule-classes nil))
(local (defthm first-sum (implies (and (rationalp z) (posp d)) (and (rationalp (* z d)) (rationalp (+ z (expt 2 54))) (rationalp (expt 2 57)) (rationalp (expt 2 55)) (equal (* (+ z (expt 2 54)) d) (+ (* z d) (* (expt 2 54) d))))) :rule-classes nil))
(local (defthm first-range
  (implies (and (integerp x) (posp d) (< d (* 8 x)) (< (* 2 x) d) (rationalp z) (<= (* z d) (* (expt 2 58) x)) (< (* (expt 2 58) x) (* (+ z (expt 2 54)) d)))
           (and (< z (expt 2 57)) (< (expt 2 55) (+ z (expt 2 54)))))
  :rule-classes nil
  :hints (("Goal" :in-theory (theory 'minimal-theory) :use (first-sum (:instance first-lin (p (* z d))) (:instance mono (a z) (b (expt 2 57))) (:instance mono (a (expt 2 55)) (b (+ z (expt 2 54)))))))))
(local (defthm first-grid (implies (and (integerp (/ z (expt 2 54))) (rationalp z) (< (expt 2 55) (+ z (expt 2 54)))) (<= (expt 2 55) z)) :rule-classes nil
  :hints (("Goal" :cases ((<= (/ z (expt 2 54)) 1) (<= 2 (/ z (expt 2 54))))))))
(defthm first-digit
  (implies (rtl::regs-ok 1 r q qm d bs x) (and (<= (expt 2 55) (zval r q qm)) (< (zval r q qm) (expt 2 57)) (rtl::quo-ok 1 q qm)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (rtl::regs-ok rtl::x-ok) (rtl::r16-quo rtl::r16-inv rtl::rval rtl::quo-ok loghead logtail ash))
           :use (zval-zend (:instance first-range (z (zval r q qm))) (:instance first-grid (z (zval r q qm))) (:instance rtl::zend-is (rtl::m 0) (rtl::r r) (rtl::q q) (rtl::qm qm) (rtl::d d) (rtl::bs bs) (rtl::x x))
                 (:instance rtl::r16-end (rtl::j 1) (rtl::r (rtl::rval r)) (rtl::q q) (rtl::x x) (rtl::d d))))))
(local (defthm none-below (implies (and (natp q) (< q (expt 2 58)) (integerp (/ q (expt 2 58)))) (equal q 0)) :rule-classes nil
  :hints (("Goal" :cases ((<= 1 (/ q (expt 2 58))) (<= (/ q (expt 2 58)) 0))))))
(local (defthm first-rem
  (implies (rtl::regs-ok 0 r q qm d bs x) (not (equal r 0)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (rtl::regs-ok rtl::x-ok rtl::quo-ok rtl::r16-inv) (logtail ash)) :use none-below))))
; The unit stops in round 0 if it skips the rounds, and only then
(defthm goes-on
  (implies (and (inputs-ok fmt env) (at-0 fmt env)) (equal (sg "LAST" 0) (if (equal (sg "SK" 0) 1) 1 0)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(inputs-ok at-0 (:type-prescription last-of)) *ground*))
           :use (div-round-0 fmt-3 fmt-facts (:instance first-rem (r (sg "R" 0)) (q (sg "Q" 0)) (qm (sg "QM" 0)) (d (sg "D" 0)) (bs (sg "BS" 0)) (x (dvd (the-x))))
                 (:instance regs-open (j 0) (r (sg "R" 0)) (q (sg "Q" 0)) (qm (sg "QM" 0)) (d (sg "D" 0)) (bs (sg "BS" 0)) (x (dvd (the-x))))))))
(defthm md-nat (implies (unsigned-byte-p 3 (svex-env-lookup 'rm env)) (natp (svex-env-lookup 'rm env))) :rule-classes nil)
(defmacro def-finish (fmt m)
  (let* ((i (1+ m)) (e `(sg "E" ,m)) (x `(rtl::unbox (inp a) (fmtf ,fmt))) (y `(rtl::unbox (inp b) (fmtf ,fmt))))
    `(defthm ,(div-name "FINISH-" fmt m)
       (implies (and (inputs-ok ,fmt env) (,(nm "END-" m) ,fmt env) ,(if (= m 0) `(at-0 ,fmt env) `(not (far (expn ,x ,y (fmtf ,fmt)) ,fmt))))
                (let ((fmt ,fmt)) (done-in ,(+ 6 m))))
       :rule-classes nil
       :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(inputs-ok ,(nm "END-" m)) *more*))
                :use (,(div-name "DIV-EXPO-" fmt m)
                      ,@(if (= m 0)
                            `((:instance goes-on (fmt ,fmt)) ,(nm "DIV-FAR-" fmt) (:instance first-digit (r (sg "R" 1)) (q (sg "Q" 1)) (qm (sg "QM" 1)) (d (sg "D" 1)) (bs (sg "BS" 1)) (x (ash (rtl::nman ,x (fmtf ,fmt)) -10)))
                              (:instance close-far (fmt ,fmt) (f (fmtf ,fmt)) (a (inp a)) (b (inp b)) (x ,x) (y ,y) (md (inp rm)) (e ,e)))
                          `(,(div-name "DIV-POST-" fmt m)
                            (:instance close-normal (fmt ,fmt) (f (fmtf ,fmt)) (a (inp a)) (b (inp b)) (x ,x) (y ,y) (md (inp rm)) (e ,e) (m ,m)
                                       (r (sg "R" ,i)) (q (sg "Q" ,i)) (qm (sg "QM" ,i)) (bs (sg "BS" ,i)))))
                      md-nat (:instance expn-ok (fmt ,fmt) (a (inp a)) (b (inp b)))
                      (:instance regs-open (j ,i) (r (sg "R" ,i)) (q (sg "Q" ,i)) (qm (sg "QM" ,i)) (d (sg "D" ,i)) (bs (sg "BS" ,i)) (x (ash (rtl::nman ,x (fmtf ,fmt)) -10)))))))))
(def-finish 2 0) (def-finish 2 1) (def-finish 2 2) (def-finish 2 3)
(def-finish 0 0) (def-finish 0 1) (def-finish 0 2) (def-finish 0 3) (def-finish 0 4) (def-finish 0 5) (def-finish 0 6)
(def-finish 1 0) (def-finish 1 1) (def-finish 1 2) (def-finish 1 3) (def-finish 1 4) (def-finish 1 5) (def-finish 1 6) (def-finish 1 7) (def-finish 1 8) (def-finish 1 9) (def-finish 1 10) (def-finish 1 11) (def-finish 1 12) (def-finish 1 13)

; DONE-k: the result appears in cycle k after the operands
(defmacro def-done (k) `(defund-nx ,(nm "DONE-" k) (fmt env) (done-in ,k)))
(def-done 6) (def-done 7) (def-done 8) (def-done 9) (def-done 10) (def-done 11) (def-done 12) (def-done 13) (def-done 14) (def-done 15) (def-done 16) (def-done 17) (def-done 18) (def-done 19)
(defun calls (s i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(,(nm s i) fmt env) (calls s (1+ i) n))))
(defun last0s (i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(defthm ,(nm "LAST0-" i) (implies (,(nm "END-" i) fmt env) (equal (sg "LAST" 0) 0)) :rule-classes nil :hints (("Goal" :in-theory (union-theories (theory 'minimal-theory) '(,(nm "END-" i)))))) (last0s (1+ i) n))))
(defmacro def-last0 () `(progn ,@(last0s 1 13)))
(def-last0)
(defun ends (fmt i n) (declare (xargs :mode :program)) (if (< n i) nil (cons (div-name "ENDS-" fmt i) (ends fmt (1+ i) n))))
(defun go-insts (fmt i n) (declare (xargs :mode :program)) (if (< n i) nil (cons `(:instance ,(nm "GO-" i) (fmt ,fmt)) (go-insts fmt (1+ i) n))))
(defun finishes (fmt m n) (declare (xargs :mode :program))
  (if (< n m) nil
    (cons `(defthm ,(div-name "ENDS-" fmt m)
             (implies (and (inputs-ok ,fmt env) (at-0 ,fmt env) (,(nm "END-" m) ,fmt env)) (,(nm "DONE-" (+ 6 m)) ,fmt env))
             :rule-classes nil
             :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(,(nm "DONE-" (+ 6 m)) (:e equal)))
                      :use (,(div-name "FINISH-" fmt m) ,@(and (< 0 m) `(,(nm "NEAR-" fmt) (:instance ,(nm "LAST0-" m) (fmt ,fmt))))))))
          (finishes fmt (1+ m) n))))
; The whole division.  inputs-ok: any operands, format and rounding mode.  The result appears in one of the cycles 6 to 6 + (last-of fmt), and not before.
(defmacro def-divide (name fmt)
  (let ((n (last-of fmt)))
    `(progn
       (defthm ,(nm "NEAR-" fmt)
         (implies (and (inputs-ok ,fmt env) (at-0 ,fmt env) (equal (sg "LAST" 0) 0)) (not (far (expn (rtl::unbox (inp a) (fmtf ,fmt)) (rtl::unbox (inp b) (fmtf ,fmt)) (fmtf ,fmt)) ,fmt)))
         :rule-classes nil
         :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (append '(inputs-ok at-0) *more*)) :use (,(div-name "DIV-EXPO-" fmt 0) (:instance goes-on (fmt ,fmt))))))
       ,@(finishes fmt 0 n)
       ,@(and (< n 13) `((defthm ,(nm "OVER-" fmt) (not (,(nm "AT-" (1+ n)) ,fmt env)) :rule-classes nil :hints (("Goal" :in-theory (union-theories (theory 'minimal-theory) (append '(,(nm "AT-" (1+ n))) *ground*)))))))
       (defthm ,(nm "STARTS-" fmt) (implies (inputs-ok ,fmt env) (or (done-6 ,fmt env) (at-0 ,fmt env))) :rule-classes nil
         :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(done-6)) :use ,(nm "BEGIN-" fmt))))
       (defthm ,name
         (let ((fmt ,fmt)) (implies (inputs-ok fmt env) (or ,@(calls "DONE-" 6 (+ 6 n)))))
         :rule-classes nil
         :hints (("Goal" :do-not-induct t :in-theory (theory 'minimal-theory)
                  :use (,(nm "STARTS-" fmt) ,@(and (< n 13) (list (nm "OVER-" fmt))) ,@(ends fmt 0 n) ,@(go-insts fmt 0 n))))))))
(def-divide cvfpu-fdiv-h 2)
(def-divide cvfpu-fdiv-s 0)
(def-divide cvfpu-fdiv-d 1)
