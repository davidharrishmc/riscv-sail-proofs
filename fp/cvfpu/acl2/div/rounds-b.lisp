; rounds-b.lisp
;
; Purpose: Rounds 7 to 13 of a division, inside the whole run, are rounds of the model
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "rounds-base")
(value-triple (acl2::tshell-ensure))

(def-round 7) (def-round 8) (def-round 9) (def-round 10) (def-round 11) (def-round 12) (def-round 13)
