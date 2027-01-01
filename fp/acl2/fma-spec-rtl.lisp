; fma-spec-rtl.lisp
;
; Purpose: Read ../spec/fma_spec.sv, the specification that the proofs of the FPUs use
;
; Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
; Copyright (C) 2026 David_Harris@hmc.edu
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "centaur/sv/top" :dir :system)
(include-book "std/util/defconsts" :dir :system)
(local (include-book "centaur/vl/loader/top" :dir :system))
(local (include-book "oslib/ls" :dir :system))
(defconsts (*spec* *spec-bad* state)
  (b* (((mv load state)
        (vl::vl-load (vl::make-vl-loadconfig :start-files '("fma_spec.sv") :search-exts '("sv"))))
       ((mv err design ?good bad)
        (vl::vl-design->sv-design "fma_spec" (vl::vl-loadresult->design load) (vl::make-vl-simpconfig)))
       (- (and err (raise "~@0" err))))
    (mv design (vl::vl-modulelist->names (vl::vl-design->mods bad)) state)))
(assert-event (and *spec* (not *spec-bad*)))
(defsvtv$ spec-run
  :design *spec*
  :phases ((:label p
    :inputs (("A" a) ("B" b) ("C" c) ("p" p) ("np" np) ("nz" nz) ("md" md))
    :outputs (("wd" wd) ("fl" fl)))))
