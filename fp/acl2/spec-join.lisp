; spec-join.lisp
;
; Purpose: The cases together are all operands
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "spec-cases")
(include-book "kfma9-rv")
(defthm bit-ok (implies (unsigned-byte-p 1 b) (bitp b)) :rule-classes nil)
(defthm nat-ok (implies (unsigned-byte-p n b) (natp b)) :rule-classes nil)
(defthm std-ok (and (stdfmt (hp)) (stdfmt (sp)) (stdfmt (dp))) :rule-classes nil :hints (("Goal" :in-theory (enable stdfmt hp sp dp (hp) (sp) (dp) (stdfmt)))))
(defthm iex-diff
  (implies (or (equal f (hp)) (equal f (sp)) (equal f (dp)))
           (and (integerp (- (iex x f) (iex y f))) (integerp (- (iex z f) (+ (iex x f) (iex y f))))))
  :rule-classes nil :hints (("Goal" :in-theory (disable iex) :use (std-ok mag-facts (:instance mag-facts (x y)) (:instance mag-facts (x z))))))
(defun fits (c sub nrm) (and (consp c) (iff sub (first c)) (case (fourth c) (1 nrm) (2 (not nrm)) (otherwise t))))
(defun chain (cases sub nrm lo) ; the cases cover every d from lo on; nil is no limit
  (cond ((atom cases) nil)
        ((and (fits (car cases) sub nrm) (equal (second (car cases)) lo))
         (or (null (third (car cases)))
             (and (integerp (third (car cases))) (chain (cdr cases) sub nrm (1+ (third (car cases)))))))
        (t (chain (cdr cases) sub nrm lo))))
(defund covers (cases)
  (or (member t cases)
      (and (member 0 cases) (chain cases t t nil) (chain cases t nil nil) (chain cases nil t nil) (chain cases nil nil nil))))
(defun any-case (cases fin sub d nrm)
  (if (atom cases) nil (or (in-case (car cases) fin sub d nrm) (any-case (cdr cases) fin sub d nrm))))
(local (defthm chain-covers
  (implies (and (chain cases sub nrm lo) (integerp d) fin (or (null lo) (and (integerp lo) (<= lo d)))) (any-case cases fin sub d nrm))
  :hints (("Goal" :induct (chain cases sub nrm lo) :in-theory (enable in-case)))))
(local (defthm chain-sub (implies sub (equal (chain cases sub nrm lo) (chain cases t nrm lo))) :rule-classes nil))
(local (defthm chain-nrm (implies nrm (equal (chain cases sub nrm lo) (chain cases sub t lo))) :rule-classes nil))
(local (defthm zero-covers (implies (and (member 0 cases) (not fin)) (any-case cases fin sub d nrm)) :hints (("Goal" :in-theory (enable in-case)))))
(local (defthm t-covers (implies (member t cases) (any-case cases fin sub d nrm)) :hints (("Goal" :in-theory (enable in-case)))))
(defthm covers-ok
  (implies (and (covers cases) (integerp d)) (any-case cases fin sub d nrm))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (covers) (chain any-case)) :cases ((and sub nrm) (and sub (not nrm)) (and (not sub) nrm))
           :use (chain-sub (:instance chain-nrm (lo nil)) (:instance chain-sub (lo nil)) (:instance chain-nrm (sub t) (lo nil))
                 (:instance chain-covers (lo nil))))))
(defun fma-cases (cases f) (if (atom cases) nil (cons `(fma-case ',(car cases) neg-p neg-z rd1 rd2 rd3 ,f) (fma-cases (cdr cases) f))))
(defconst *cover* '(any-case (:e covers) car-cons cdr-cons (:e car) (:e cdr) (:e atom) (:e consp) atom not))
(defmacro fma-cover (name f cases)
  `(defthm ,name (or ,@(fma-cases cases f)) :rule-classes nil
     :hints (("Goal" :do-not-induct t :in-theory (union-theories (theory 'minimal-theory) (cons 'fma-case *cover*))
              :use ((:instance iex-diff (x (unbox rd1 ,f)) (y (unbox rd2 ,f)) (z (unbox rd3 ,f)) (f ,f))
                    (:instance covers-ok (cases ',cases) (fin (and (finp (unbox rd1 ,f) ,f) (finp (unbox rd2 ,f) ,f) (finp (unbox rd3 ,f) ,f)))
                      (sub (not (equal (logxor neg-p (logxor (sgnf (unbox rd1 ,f) ,f) (sgnf (unbox rd2 ,f) ,f))) (logxor neg-z (sgnf (unbox rd3 ,f) ,f)))))
                      (d (- (iex (unbox rd3 ,f) ,f) (+ (iex (unbox rd1 ,f) ,f) (iex (unbox rd2 ,f) ,f))))
                      (nrm (and (not (equal (expf (unbox rd1 ,f) ,f) 0)) (not (equal (expf (unbox rd2 ,f) ,f) 0))))))))))
