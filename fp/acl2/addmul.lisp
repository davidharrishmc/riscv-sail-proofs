; addmul.lisp
;
; Purpose: Add and multiply are fused multiply-adds: x + y is 1 * x + y, and x * y is x * y + 0 with the right sign of the zero
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "order")
(local (include-book "arithmetic-5/top" :dir :system))

; The code of 1, and the zero that multiply adds: +0 if the mode rounds down, else -0
(defund one (f) (* (bias f) (expt 2 (sigw f))))
(defund mul-zero (mode f) (if (eql mode 'rdn) 0 (expt 2 (+ (expw f) (sigw f)))))
(defund fmt3 (f) (or (equal f (hp)) (equal f (sp)) (equal f (dp))))

(local (defthm one-is
  (implies (fmt3 f)
           (and (stdfmt f) (equal (sgnf (one f) f) 0) (equal (decode (one f) f) 1)
                (not (nanp (one f) f)) (not (snanp (one f) f)) (not (infp (one f) f)) (not (zerp (one f) f))))
  :rule-classes nil
  :hints (("Goal" :in-theory '(fmt3 (:e hp) (:e sp) (:e dp) (:e stdfmt) (:e one) (:e sgnf) (:e decode) (:e nanp) (:e snanp) (:e infp) (:e zerp) (:e equal) (:e not))))))
(local (defthm zero-is
  (implies (fmt3 f)
           (let ((z (mul-zero mode f)))
             (and (equal (sgnf z f) (if (eql mode 'rdn) 0 1)) (equal (decode z f) 0) (not (nanp z f)) (not (snanp z f)) (not (infp z f)))))
  :rule-classes nil
  :hints (("Goal" :in-theory '(fmt3 mul-zero eql (:e expw) (:e sigw) (:e expt) (:e binary-+) (:e hp) (:e sp) (:e dp) (:e sgnf) (:e decode) (:e nanp) (:e snanp) (:e infp) (:e equal) (:e not))))))
(local (defthm product-0
  (implies (and (integerp m) (integerp e) (or (equal s 1) (equal s -1))) (and (rationalp (* s m (expt 2 e))) (equal (equal (* s m (expt 2 e)) 0) (equal m 0))))
  :rule-classes nil))
(local (defthm zerp-decode
  (implies (and (stdfmt f) (codep x f) (not (nanp x f)))
           (and (rationalp (decode x f)) (bitp (sgnf x f)) (iff (equal (decode x f) 0) (zerp x f))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (isig zerp unsupp) (stdfmt decode prec bias expw sigw codep iex sgnf expf manf sigf encodingp))
           :use (decode-is-ival mag-facts (:instance product-0 (s (if (= (sgnf x f) 1) -1 1)) (m (isig x f)) (e (iex x f))))))))

(local (defthm kinds
  (implies (fmt3 f) (and (not (and (zerp x f) (nanp x f))) (not (and (infp x f) (nanp x f))) (not (and (zerp x f) (infp x f)))))
  :rule-classes nil
  :hints (("Goal" :in-theory (enable fmt3 zerp nanp infp unsupp hp sp dp expw sigw (hp) (sp) (dp) (expw) (sigw))))))

(defthm rv-add-is-fma
  (implies (and (fmt3 f) (codep x f) (codep y f) (bitp neg-y))
           (equal (rv-add x y neg-y mode f) (rv-fma (one f) x y 0 neg-y mode f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (rv-add rv-fma snanp) (stdfmt decode prec bias expw sigw codep sgnf nanp infp zerp rv-round one (one)))
           :use (one-is zerp-decode (:instance zerp-decode (x y))))))
(defthm rv-mul-is-fma
  (implies (and (fmt3 f) (codep x f) (codep y f))
           (equal (rv-mul x y mode f) (rv-fma x y (mul-zero mode f) 0 0 mode f)))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (rv-mul rv-fma snanp) (stdfmt decode prec bias expw sigw codep sgnf nanp infp zerp rv-round mul-zero (mul-zero)))
           :use (one-is zero-is zerp-decode (:instance zerp-decode (x y)) kinds (:instance kinds (x y))))))

; The top file of an FPU gives the specification these constants in a 64-bit register: 1 as multiplicand, or a zero as addend
(defthm constants
  (and (equal (box (one (hp)) (hp)) #xffffffffffff3c00) (equal (box (one (sp)) (sp)) #xffffffff3f800000) (equal (box (one (dp)) (dp)) #x3ff0000000000000)
       (equal (box (mul-zero mode (hp)) (hp)) (if (eql mode 'rdn) #xffffffffffff0000 #xffffffffffff8000))
       (equal (box (mul-zero mode (sp)) (sp)) (if (eql mode 'rdn) #xffffffff00000000 #xffffffff80000000))
       (equal (box (mul-zero mode (dp)) (dp)) (if (eql mode 'rdn) 0 #x8000000000000000)))
  :rule-classes nil
  :hints (("Goal" :in-theory (enable mul-zero one box cat binary-cat bits bitn fl width hp sp dp expw sigw bias (hp) (sp) (dp) (box) (one) (expw) (sigw) (bias) (width) (binary-cat)))))
(defthm constants-ok
  (implies (fmt3 f)
           (and (unsigned-byte-p 64 (box (one f) f)) (equal (unbox (box (one f) f) f) (one f))
                (unsigned-byte-p 64 (box (mul-zero mode f) f)) (equal (unbox (box (mul-zero mode f) f) f) (mul-zero mode f))))
  :rule-classes nil
  :hints (("Goal" :in-theory (enable fmt3 mul-zero (unbox) (box) (one) (hp) (sp) (dp) (expw) (sigw)))))
