; sqmodel16.lisp
;
; Purpose: One round of the square root as the unit does it, on its registers, and the bound that every round keeps
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "sq16")
(include-book "sqdigit16")
(include-book "round-rtl")
(value-triple (acl2::tshell-ensure))

; The digit tables.  Round 0 has one row, round 1 has a row for each root it can meet and one table for each sign, and the later rounds use the
; table of the division.  The row is the top seven bits of the root, so row 0 belongs to a root of 2^57.
(defconst *first* '(2 16 53 95 160 240 335 450 570))
(defconst *second-pos* '((64 33 98 164 231 299 368 438 509 581) (80 41 122 204 287 371 456 542 629 717) (96 49 146 244 343 443 544 646 749 853) (112 57 170 284 399 515 632 750 869 989) (0 65 194 324 455 587 720 854 989 1125)))
(defconst *second-neg* '((64 32 95 157 218 278 337 395 452 508) (80 40 119 197 274 350 425 499 572 644) (96 48 143 237 330 422 513 603 692 780) (112 56 167 277 386 494 601 707 812 916) (0 64 191 317 442 566 689 811 932 1052)))
(defun count-row (row e m) (if (zp m) 0 (if (<= (nth (1- m) row) e) m (count-row row e (1- m)))))
(defun second-digit (tab bs e)
  (cond ((equal bs 64) (count-row (cdr (assoc 64 tab)) e 9)) ((equal bs 80) (count-row (cdr (assoc 80 tab)) e 9)) ((equal bs 96) (count-row (cdr (assoc 96 tab)) e 9))
        ((equal bs 112) (count-row (cdr (assoc 112 tab)) e 9)) (t (count-row (cdr (assoc 0 tab)) e 9))))
(defun tab-from (bs e m) (if (zp m) 0 (if (<= (col16 bs m) e) m (tab-from bs e (1- m)))))
(defun tab-digit (bs e) (if (equal bs 0) (count-row *row-128* e 9) (tab-from bs e 9)))
(defun sq-dig (j bs rem)
  (let ((e (est16 rem))) (cond ((equal j 0) (count-row *first* e 9)) ((equal j 1) (if (logbitp 60 rem) (second-digit *second-neg* bs e) (second-digit *second-pos* bs e))) (t (tab-digit bs e)))))
(defun sqm (m) (case m (0 0) (1 1) (2 4) (3 9) (4 16) (5 25) (6 36) (7 49) (8 64) (otherwise 81)))

; The registers after the round: remainder, root, and root less one unit of the new digit.  w is the weight of the digit.
(defun sq-rem1 (j w rem s bs)
  (let* ((m (sq-dig j bs rem)) (ms (tm m (ash s -1))) (mmw (ash (* w (sqm m)) -2))) (acl2::loghead 61 (if (logbitp 60 rem) (- (+ (* 16 rem) ms) mmw) (- (* 16 rem) (+ ms mmw))))))
(defun sq-s1 (j w rem s bs) (let ((m (sq-dig j bs rem))) (if (logbitp 60 rem) (- s (tm m w)) (+ s (tm m w)))))

; What the registers hold before round j, from 1 on: g is the unit of the last digit
(defun sq-form (j s sm bs)
  (let ((n (- 58 (* 4 j)))) (and (equal (acl2::loghead n s) 0) (equal sm (- s (ash 1 n))) (equal bs (acl2::loghead 7 (ash s -50))) (<= (expt 2 56) s) (<= s (expt 2 57)))))
; The bound, and two facts about a root at an end of its range.  Before round 2 there is one more fact, which rounds 0 and 1 give.
; Without it the table would be wrong for three values of s.
(defun sq-near (j r s)
  (let ((g (ash 1 (- 58 (* 4 j)))))
    (and (<= (* 100 r) (+ (* 30 s) (* 9 g))) (<= (+ (* -30 s) (* 9 g)) (* 100 r)) (implies (equal s (expt 2 56)) (<= 0 r)) (implies (equal s (expt 2 57)) (< r 0))
         (implies (and (equal j 2) (< s (* 68 (expt 2 50)))) (<= (* -530 (expt 2 45)) r)))))

; Rounds 0, 1 and 2, each on its own: the bound holds after the round, and the registers hold the exact numbers.
; The claim about the remainder is that of sq-rem times 4, with the digit q.
(defmacro early (j hyp)
  (let ((w (expt 2 (- 54 (* 4 j)))))
    `(fgl::def-fgl-thm ,(intern-in-package-of-symbol (concatenate 'string "SQ-EARLY-" (coerce (explode-atom j 10) 'string)) 'sq-dig)
       :hyp (and (unsigned-byte-p 61 rem) (unsigned-byte-p 58 s) (unsigned-byte-p 7 bs) ,hyp)
       :concl (let* ((r1 (sq-rem1 ,j ,w rem s bs)) (s1 (sq-s1 ,j ,w rem s bs)) (m (sq-dig ,j bs rem)) (mm (tm m (+ (* 2 s) (if (logbitp 60 rem) (- (tm m ,w)) (tm m ,w))))))
                (and (sq-form ,(1+ j) s1 (- s1 ,w) (acl2::loghead 7 (ash s1 -50))) (sq-near ,(1+ j) (rval r1) s1) (natp m) (<= m 9)
                     (equal (* 4 (rval r1)) (if (logbitp 60 rem) (+ (* 64 (rval rem)) mm) (- (* 64 (rval rem)) mm)))))
       :rule-classes nil)))
(early 0 (and (<= (expt 2 52) rem) (< rem (expt 2 54)) (equal s 0)))
(early 1 (and (sq-form 1 s (- s (expt 2 54)) bs) (sq-near 1 (rval rem) s)))
(early 2 (and (sq-form 2 s (- s (expt 2 50)) bs) (sq-near 2 (rval rem) s)))
