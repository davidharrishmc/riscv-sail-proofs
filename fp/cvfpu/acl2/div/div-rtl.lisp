; div-rtl.lisp
;
; Purpose: Read the divide and square root unit of CVFPU from its SystemVerilog source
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

; ACL2 reads the unmodified source.  A module that it cannot translate stops the book.
(defconsts (*div* state)
  (b* (((mv load state)
        (vl::vl-load (vl::make-vl-loadconfig
          :start-files '("cvfpu/src/fpnew_pkg.sv" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/clk/rtl/gated_clk_cell.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_ctrl.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_double.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_ff1.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_pack.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_prepare.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_round.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_scalar_dp.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_srt.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_srt_radix16_bound_table.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_srt_radix16_with_sqrt.v" "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/ct_vfdsu_top.v" "cvfpu/src/fpnew_divsqrt_th_64_multi.sv" "div_top.sv")
          :include-dirs '("common_cells/include"))))
       ((mv err design ?good bad)
        (vl::vl-design->sv-design "div_top" (vl::vl-loadresult->design load) (vl::make-vl-simpconfig)))
       (- (and err (raise "~@0" err)))
       (- (and (vl::vl-design->mods bad) (raise "not translated: ~x0" (vl::vl-modulelist->names (vl::vl-design->mods bad))))))
    (mv design state)))
