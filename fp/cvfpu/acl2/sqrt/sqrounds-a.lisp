; sqrounds-a.lisp
;
; Purpose: Rounds 0 to 6 of a square root, inside the whole run, are rounds of the model
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqrounds-base")
(value-triple (acl2::tshell-ensure))

(def-sq-round 0) (def-sq-round 1) (def-sq-round 2) (def-sq-round 3) (def-sq-round 4) (def-sq-round 5) (def-sq-round 6)
