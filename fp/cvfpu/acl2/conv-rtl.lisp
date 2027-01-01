; conv-rtl.lisp
;
; Purpose: Read the module of CVFPU for conversions from its SystemVerilog source
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "centaur/sv/top" :dir :system)
(include-book "std/util/defconsts" :dir :system)
(local (include-book "centaur/vl/loader/top" :dir :system))
(local (include-book "oslib/ls" :dir :system))

; ACL2 reads the source; check-fpu.py has emptied the regions that are marked as not for synthesis.  A module that it cannot translate stops the book.
; *conv* has half, single and double precision, and *conv-sd* only single and double.
(defconsts (*conv* *conv-sd* state)
  (b* (((mv load state)
        (vl::vl-load (vl::make-vl-loadconfig
          :start-files '("cvfpu/src/fpnew_pkg.sv" "common_cells/src/cf_math_pkg.sv" "common_cells/src/lzc.sv" "cvfpu/src/fpnew_classifier.sv"
                         "cvfpu/src/fpnew_rounding.sv" "cvfpu/src/fpnew_cast_multi.sv" "conv_top.sv")
          :include-dirs '("common_cells/include"))))
       ((mv err design ?good bad)
        (vl::vl-design->sv-design "conv_top" (vl::vl-loadresult->design load) (vl::make-vl-simpconfig)))
       (- (and err (raise "~@0" err)))
       (- (and (vl::vl-design->mods bad) (raise "not translated: ~x0" (vl::vl-modulelist->names (vl::vl-design->mods bad)))))
       ((mv err design-sd ?good bad)
        (vl::vl-design->sv-design "conv_top_sd" (vl::vl-loadresult->design load) (vl::make-vl-simpconfig)))
       (- (and err (raise "~@0" err)))
       (- (and (vl::vl-design->mods bad) (raise "not translated: ~x0" (vl::vl-modulelist->names (vl::vl-design->mods bad))))))
    (mv design design-sd state)))
