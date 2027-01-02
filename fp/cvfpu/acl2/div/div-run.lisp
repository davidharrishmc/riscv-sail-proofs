; div-run.lisp
;
; Purpose: One divide or square root of CVFPU from reset as a function, with places to cut the run between the rounds
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "div-rtl")
(include-book "centaur/sv/svtv/svtv-generalize" :dir :system)

(defun nm (s n) (declare (xargs :mode :program)) (intern-in-package-of-symbol (concatenate 'string s (coerce (explode-atom n 10) 'string)) 'div-run))
; A place where the run may be cut: v is the value there, and it replaces the signal where the bits of <v>-OVR are set.
(defun cut (sig s n)
  (declare (xargs :mode :program))
  (let ((v (nm s n))) (list sig v :cond (intern-in-package-of-symbol (concatenate 'string (symbol-name v) "-OVR") 'div-run) :output v)))
(defun in-srt (s) (declare (xargs :mode :program)) (concatenate 'string "dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt." s))
(defun in-step (s) (declare (xargs :mode :program)) (in-srt (concatenate 'string "x_ct_vfdsu_srt_radix16_with_sqrt." s)))

; Cycle k after the one in which the operation enters the unit (k = 0).  The unit registers the operands, selects the function and prepares
; the operands in k = 0 to 2, and round j is in cycle 3 + j.  The operands are given in cycle 0 only and are unknown in every other cycle.  Rj Qj QMj are the registers before round j.
; LASTj says that round j is the last one.  The controller and the recurrence both read it, so a cut there keeps them consistent.
(defun cycles (k n)
  (declare (xargs :mode :program))
  (if (< n k) nil
    (let ((j (- k 3)))
      (cons (list :label (nm "C" k)
                  :inputs (if (= k 0) '(("valid" 1) ("a" a) ("b" b) ("op" op) ("rm" rm) ("fmt" fmt)) (if (= k 1) '(("valid" 0 :hold t)) nil))
                  :outputs (append (list (list "out_valid" (nm "VALID" k)) (list "r" (nm "RES" k)) (list "fl" (nm "FL" k)))
                                   (and (<= 0 j) (<= j 14) (list (list "dut.i_ct_vfdsu_top.x_ct_vfdsu_ctrl.srt_cnt" (nm "CNT" j)) (list (in-srt "srt_ctrl_skip_srt") (nm "SK" j)))))
                  :overrides
                  (and (<= 0 j) (<= j 14)
                       (list (cut "dut.i_ct_vfdsu_top.x_ct_vfdsu_ctrl.srt_last_round" "LAST" j)
                             (cut (in-step "srt_remainder") "R" j) (cut (in-step "total_qt_rt") "Q" j) (cut (in-step "total_qt_rt_minus") "QM" j)
                             (cut (in-step "srt_divisor") "D" j) (cut (in-step "bound_sel") "BS" j)
                             (cut (in-srt "vfdsu_ex2_expnt_rst") "E" j) (cut (in-srt "vfdsu_ex3_rem_sign") "RS" j))))
            (cycles (1+ k) n)))))
(make-event
 `(defsvtv$ div-run
    :design *div*
    ; The reset pulse is in the low half of the clock.  In the high half the other inputs are unknown, and the registers read rst_n there, so it is 1.
    :cycle-phases (list (make-svtv-cyclephase :constants '(("clk" . 0)) :inputs-free t :outputs-captured t)
                        (make-svtv-cyclephase :constants '(("clk" . 1) ("rst_n" . 1))))
    :phases
    ; The reset acts on its falling edge, so it is 1 first
    ((:label p :inputs (("rst_n" 1) ("valid" 0) ("flush" 0 :hold t) ("ready" 1 :hold t)))
     (:label r :inputs (("rst_n" 0) ("valid" 0)))
     (:label s :inputs (("rst_n" 1 :hold t) ("valid" 0)))
     ,@(cycles 0 20))
    :define-macros nil))
(def-svtv-data-export div-data)
(def-svtv-refinement div-run div-data)
