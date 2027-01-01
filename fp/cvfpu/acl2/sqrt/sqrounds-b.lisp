; sqrounds-b.lisp
;
; Purpose: Rounds 7 to 13 of a square root, inside the whole run, are rounds of the model
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqrounds-base")
(value-triple (acl2::tshell-ensure))

(def-sq-round 7) (def-sq-round 8) (def-sq-round 9) (def-sq-round 10) (def-sq-round 11) (def-sq-round 12) (def-sq-round 13)
