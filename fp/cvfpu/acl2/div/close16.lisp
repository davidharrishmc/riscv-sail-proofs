; close16.lisp
;
; Purpose: When the digits have ended, the registers meet every condition of the rounding theorems, and the result is the specified one
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "post-base")
(include-book "finish16")
(value-triple (acl2::tshell-ensure))
(local (include-book "arithmetic-5/top" :dir :system))

(defthm same-man (and (equal (nman x f) (rtl::nman x f)) (equal (nex x f) (rtl::nex x f))) :rule-classes nil :hints (("Goal" :in-theory (enable nman nex rtl::nman rtl::nex))))
(defthm fmt-facts
  (implies (fmt-ok fmt)
           (let ((f (fmtf fmt))) (and (rtl::stdfmt f) (<= (rtl::prec f) 53) (integerp (rtl::prec f)) (equal (rtl::prec f) (case fmt (0 24) (1 53) (otherwise 11))) (natp (last-of fmt)) (<= 3 (last-of fmt)) (<= (last-of fmt) 13) (<= (rtl::prec f) (+ 1 (* 4 (last-of fmt)))))))
  :rule-classes nil
  :hints (("Goal" :in-theory (enable fmt-ok fmtf last-of rtl::hp rtl::sp rtl::dp (rtl::hp) (rtl::sp) (rtl::dp)) :cases ((equal fmt 0) (equal fmt 1) (equal fmt 2)))))
(defthm codes-ok (implies (fmt-ok fmt) (rtl::codep (rtl::unbox v (fmtf fmt)) (fmtf fmt))) :rule-classes nil
  :hints (("Goal" :in-theory (enable fmt-ok fmtf rtl::codep rtl::unbox rtl::width rtl::qnan rtl::hp rtl::sp rtl::dp) :cases ((equal fmt 0) (equal fmt 1) (equal fmt 2))
           :use ((:instance rtl::bits-bounds (rtl::x v) (rtl::i 63) (rtl::j 0)) (:instance rtl::bits-bounds (rtl::x v) (rtl::i 31) (rtl::j 0)) (:instance rtl::bits-bounds (rtl::x v) (rtl::i 15) (rtl::j 0))))))
(defthm plain-ok (implies (not (nodigits x y f)) (and (rtl::plain x f) (rtl::plain y f) (not (rtl::zerp x f)) (not (rtl::zerp y f)))) :rule-classes nil :hints (("Goal" :in-theory (enable nodigits rtl::plain))))
(def-range 0) (def-range 1) (def-range 2)
(fgl::def-fgl-thm log13 :hyp (signed-byte-p 13 e) :concl (equal (logext 13 (loghead 13 e)) e) :rule-classes nil)
(defthm expn-ok
  (implies (and (fmt-ok fmt) (unsigned-byte-p 64 a) (unsigned-byte-p 64 b) (not (nodigits (rtl::unbox a (fmtf fmt)) (rtl::unbox b (fmtf fmt)) (fmtf fmt))))
           (let ((e (expn (rtl::unbox a (fmtf fmt)) (rtl::unbox b (fmtf fmt)) (fmtf fmt)))) (and (integerp e) (e-ok e fmt) (equal (logext 13 (loghead 13 e)) e) (unsigned-byte-p 13 (loghead 13 e)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (fmt-ok e-ok signed-byte-p (e-lim)) (expn nodigits rtl::unbox fmtf loghead logext)) :cases ((equal fmt 0) (equal fmt 1) (equal fmt 2))
           :use (expn-range-0 expn-range-1 expn-range-2 (:instance log13 (e (expn (rtl::unbox a (fmtf fmt)) (rtl::unbox b (fmtf fmt)) (fmtf fmt))))))))
; The conditions of the rounding theorems
(defthm zval-zend (equal (zval r q qm) (rtl::zend r q qm)) :rule-classes nil :hints (("Goal" :in-theory (enable zval rtl::zend))))
(local (defthm low-0 (implies (and (natp v) (natp n) (integerp (/ v (expt 2 n)))) (equal (loghead n v) 0)) :rule-classes nil :hints (("Goal" :in-theory (enable loghead acl2::imod)))))
(local (defthm z-strict (implies (and (integerp z) (integerp b) (<= z b) (implies (not (equal r 0)) (< z b))) (<= (+ (* 2 z) (stk r)) (* 2 b))) :rule-classes nil :hints (("Goal" :in-theory (enable stk)))))
(local (defthm p-pows (implies (and (integerp p) (<= 1 p) (<= p 53)) (and (natp (- 57 p)) (natp (- 56 p)) (integerp (- (expt 2 57) (expt 2 (- 57 p)))))) :rule-classes nil))
(local (defthm gg-is (implies (natp m) (equal (rtl::gg m) (expt 2 (- 54 (* 4 m))))) :rule-classes nil :hints (("Goal" :in-theory (enable rtl::gg)))))
(local (defthm cut-parts (implies (rtl::cut-ok z n1 n2 p m) (and (integerp z) (integerp p) (<= 1 p) (<= p 53) (natp m) (<= m 13) (natp (- 54 (* 4 m))) (integerp (/ z (rtl::gg m))))) :rule-classes nil :hints (("Goal" :in-theory (enable rtl::cut-ok)))))
(local (defthm z-nat (implies (and (integerp z) (<= (expt 2 55) z)) (natp z)) :rule-classes nil))
(local (defthm z-top (implies (natp n) (< (- (expt 2 57) (expt 2 n)) (expt 2 57))) :rule-classes nil))
(defthm quot-ok-holds
  (implies (and (fmt-ok fmt) (equal p (case fmt (0 24) (1 53) (otherwise 11))) (rtl::quo-ok (1+ m) q qm) (rtl::cut-ok (zval r q qm) n1 n2 p m)
                (iff (equal (* (zval r q qm) n2) (* (expt 2 56) n1)) (equal r 0)) (or (equal r 0) (equal m (last-of fmt))))
           (quot-ok m r q qm fmt))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(quot-ok))
           :use (p-pows gg-is (:instance cut-parts (z (zval r q qm))) (:instance z-nat (z (zval r q qm))) (:instance rtl::z-low (rtl::z (zval r q qm)) (rtl::n1 n1) (rtl::n2 n2) (rtl::p p) (rtl::m m))
                 (:instance rtl::z-high (rtl::z (zval r q qm)) (rtl::n1 n1) (rtl::n2 n2) (rtl::p p) (rtl::m m)) (:instance rtl::z-near-1 (rtl::z (zval r q qm)) (rtl::n1 n1) (rtl::n2 n2) (rtl::p p) (rtl::m m))
                 (:instance rtl::z-exact (rtl::z (zval r q qm)) (rtl::n1 n1) (rtl::n2 n2) (rtl::p p) (rtl::m m))
                 (:instance z-strict (z (zval r q qm)) (b (- (expt 2 57) (expt 2 (- 57 p))))) (:instance low-0 (v (zval r q qm)) (n (- 54 (* 4 m))))
                 (:instance low-0 (v (zval r q qm)) (n (- 57 p))) (:instance low-0 (v (zval r q qm)) (n (- 56 p)))))))

(defthm sign-same (equal (sign-of x y f) (rtl::sxor x y f)) :rule-classes nil :hints (("Goal" :in-theory (enable sign-of rtl::sxor))))
(local (defthm last-p (implies (and (fmt-ok fmt) (or (equal r 0) (equal m (last-of fmt)))) (or (equal r 0) (<= (rtl::prec (fmtf fmt)) (+ 1 (* 4 m))))) :rule-classes nil :hints (("Goal" :use fmt-facts))))
(local (defthm expn-same (equal (expn x y f) (- (rtl::nex x f) (rtl::nex y f))) :rule-classes nil :hints (("Goal" :in-theory (e/d (expn) (nex rtl::nex)) :use ((:instance same-man) (:instance same-man (x y)))))))
(local (defthm not-zero-sig (implies (and (rtl::stdfmt f) (<= (rtl::prec f) 53) (rtl::codep x f) (not (rtl::zerp x f))) (not (equal (rtl::isig x f) 0))) :rule-classes nil
  :hints (("Goal" :in-theory (disable rtl::stdfmt rtl::prec rtl::codep rtl::zerp rtl::isig) :use ((:instance rtl::decode-num (rtl::x x) (rtl::f f)))))))
(defmacro dvd (x) `(ash (rtl::nman ,x (fmtf fmt)) -10))
(defmacro dvs (y) `(ash (rtl::nman ,y (fmtf fmt)) -8))
; The normal end, after round m
(defthm close-normal
  (implies (and (fmt-ok fmt) (equal f (fmtf fmt)) (equal x (rtl::unbox a f)) (equal y (rtl::unbox b f)) (not (nodigits x y f)) (natp md) (<= md 4) (equal (logext 13 e) (expn x y f))
                (natp m) (<= m 13) (rtl::regs-ok (1+ m) r q qm (dvs y) bs (dvd x)) (or (equal r 0) (equal m (last-of fmt))))
           (and (quot-ok m r q qm fmt) (equal (k-out (sign-of x y f) (zval r q qm) (stk r) e md f) (rtl::rv-div x y (rtl::rv-mode md) f))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(k-out stk rtl::regs-ok))
           :use (fmt-facts plain-ok zval-zend sign-same last-p expn-same (:instance codes-ok (v a)) (:instance codes-ok (v b)) (:instance not-zero-sig (x x)) (:instance not-zero-sig (x y))
                 (:instance quot-ok-holds (p (rtl::prec f)) (n1 (rtl::num x f)) (n2 (rtl::num y f)))
                 (:instance rtl::regs-end (rtl::a x) (rtl::b y) (rtl::f f) (rtl::m m) (rtl::r r) (rtl::q q) (rtl::qm qm) (rtl::bs bs))
                 (:instance rtl::div-rounds-as (rtl::x x) (rtl::y y) (rtl::f f) (rtl::md md) (rtl::m m) (rtl::z (zval r q qm)))))))
; The end without digits: every quotient gives the same result, also the one that the unit never finished
(local (defthm cut-range (implies (and (rtl::cut-ok z n1 n2 p m) (integerp p) (<= 1 p) (<= p 53)) (and (<= (expt 2 55) z) (unsigned-byte-p 57 z) (integerp z))) :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable unsigned-byte-p) :use (p-pows cut-parts (:instance z-top (n (- 57 p))) (:instance rtl::z-low (rtl::z z) (rtl::n1 n1) (rtl::n2 n2) (rtl::p p) (rtl::m m)) (:instance rtl::z-high (rtl::z z) (rtl::n1 n1) (rtl::n2 n2) (rtl::p p) (rtl::m m)))))))
(local (defthm sx-bit (implies (and (rtl::stdfmt f) (<= (rtl::prec f) 53) (rtl::codep x f) (rtl::codep y f) (not (rtl::zerp x f)) (not (rtl::zerp y f))) (unsigned-byte-p 1 (rtl::sxor x y f))) :rule-classes nil
  :hints (("Goal" :in-theory (e/d (rtl::sxor bitp) (rtl::stdfmt rtl::prec rtl::codep rtl::zerp rtl::sgnf)) :use ((:instance rtl::decode-num (rtl::x x) (rtl::f f)) (:instance rtl::decode-num (rtl::x y) (rtl::f f))) :cases ((and (equal (rtl::sgnf x f) 0) (equal (rtl::sgnf y f) 0)) (and (equal (rtl::sgnf x f) 0) (equal (rtl::sgnf y f) 1)) (and (equal (rtl::sgnf x f) 1) (equal (rtl::sgnf y f) 0)) (and (equal (rtl::sgnf x f) 1) (equal (rtl::sgnf y f) 1)))))))
(local (defthm md-3 (implies (and (natp md) (<= md 4)) (unsigned-byte-p 3 md)) :rule-classes nil :hints (("Goal" :in-theory (enable unsigned-byte-p)))))
(defmacro def-same (fmt)
  `(fgl::def-fgl-thm ,(nm "FAR-SAME-" fmt)
     :hyp (and (unsigned-byte-p 1 s) (unsigned-byte-p 57 z) (<= (expt 2 55) z) (unsigned-byte-p 1 stk) (unsigned-byte-p 13 e) (far (logext 13 e) ,fmt) (unsigned-byte-p 3 md) (<= md 4))
       :concl (equal (k-out s z stk e md (fmtf ,fmt)) (k-out s (expt 2 56) 1 e md (fmtf ,fmt)))
     :rule-classes nil))
(def-same 0) (def-same 1) (def-same 2)
(defthm far-same
  (implies (and (fmt-ok fmt) (unsigned-byte-p 1 s) (unsigned-byte-p 57 z) (<= (expt 2 55) z) (unsigned-byte-p 1 stk) (unsigned-byte-p 13 e) (far (logext 13 e) fmt) (unsigned-byte-p 3 md) (<= md 4))
           (equal (k-out s z stk e md (fmtf fmt)) (k-out s (expt 2 56) 1 e md (fmtf fmt))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(fmt-ok)) :use (far-same-0 far-same-1 far-same-2))))
(defthm close-far
  (implies (and (fmt-ok fmt) (equal f (fmtf fmt)) (equal x (rtl::unbox a f)) (equal y (rtl::unbox b f)) (not (nodigits x y f)) (natp md) (<= md 4) (unsigned-byte-p 13 e) (equal (logext 13 e) (expn x y f)) (far (expn x y f) fmt))
           (equal (k-out (sign-of x y f) (expt 2 56) 1 e md f) (rtl::rv-div x y (rtl::rv-mode md) f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) '(k-out (:e unsigned-byte-p) (:e natp) (:e <)))
           :cases ((equal (* (rtl::z14 x y f) (rtl::num y f)) (* (expt 2 56) (rtl::num x f))))
           :use (fmt-facts plain-ok sign-same expn-same sx-bit md-3 (:instance codes-ok (v a)) (:instance codes-ok (v b))
                 (:instance rtl::z14-ok (rtl::x x) (rtl::y y) (rtl::f f)) (:instance cut-range (z (rtl::z14 x y f)) (n1 (rtl::num x f)) (n2 (rtl::num y f)) (p (rtl::prec f)) (m 13))
                 (:instance far-same (s (rtl::sxor x y f)) (z (rtl::z14 x y f)) (stk 0)) (:instance far-same (s (rtl::sxor x y f)) (z (rtl::z14 x y f)) (stk 1))
                 (:instance rtl::div-rounds-as (rtl::x x) (rtl::y y) (rtl::f f) (rtl::md md) (rtl::m 13) (rtl::z (rtl::z14 x y f)))))))
