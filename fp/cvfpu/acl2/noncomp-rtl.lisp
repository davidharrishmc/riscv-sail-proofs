; noncomp-rtl.lisp
;
; Purpose: Read the module of CVFPU for compare, minimum, maximum, sign injection and classify from its SystemVerilog source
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
(defconsts (*noncomp* state)
  (b* (((mv load state)
        (vl::vl-load (vl::make-vl-loadconfig
          :start-files '("cvfpu/src/fpnew_pkg.sv" "cvfpu/src/fpnew_classifier.sv" "cvfpu/src/fpnew_noncomp.sv" "noncomp_top.sv")
          :include-dirs '("common_cells/include"))))
       ((mv err design ?good bad)
        (vl::vl-design->sv-design "noncomp_top" (vl::vl-loadresult->design load) (vl::make-vl-simpconfig)))
       (- (and err (raise "~@0" err)))
       (- (and (vl::vl-design->mods bad) (raise "not translated: ~x0" (vl::vl-modulelist->names (vl::vl-design->mods bad))))))
    (mv design state)))

(defsvtv$ noncomp-run
  :design *noncomp*
  :phases ((:label p :inputs (("a" a) ("b" b) ("op" op) ("rm" rm))
                     :outputs (("rh" rh) ("rs" rs) ("rd" rd) ("flh" flh) ("fls" fls) ("fld" fld)))))
