; rounds-a.lisp
;
; Purpose: Rounds 0 to 6 of a division, inside the whole run, are rounds of the model
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "rounds-base")
(value-triple (acl2::tshell-ensure))

(def-round 0) (def-round 1) (def-round 2) (def-round 3) (def-round 4) (def-round 5) (def-round 6)
