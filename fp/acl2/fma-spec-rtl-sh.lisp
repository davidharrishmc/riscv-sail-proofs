; fma-spec-rtl-sh.lisp
;
; Purpose: The same for single and half precision
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "centaur/sv/top" :dir :system)
(include-book "std/util/defconsts" :dir :system)
(local (include-book "centaur/vl/loader/top" :dir :system))
(local (include-book "oslib/ls" :dir :system))
(defconsts (*spec-sh* *spec-sh-bad* state)
  (b* (((mv load state)
        (vl::vl-load (vl::make-vl-loadconfig :start-files '("fma_spec.sv" "fma_spec_sh.sv") :search-exts '("sv"))))
       ((mv err design ?good bad)
        (vl::vl-design->sv-design "fma_spec_sh" (vl::vl-loadresult->design load) (vl::make-vl-simpconfig)))
       (- (and err (raise "~@0" err))))
    (mv design (vl::vl-modulelist->names (vl::vl-design->mods bad)) state)))
(assert-event (and *spec-sh* (not *spec-sh-bad*)))
(defsvtv$ spec-run-sh
  :design *spec-sh*
  :phases ((:label p
    :inputs (("A" a) ("B" b) ("C" c) ("ps" ps) ("ph" ph) ("np" np) ("nz" nz) ("md" md))
    :outputs (("wds" wds) ("fls" fls) ("wdh" wdh) ("flh" flh)))))
