; sqpost-d-b.lisp
;
; Purpose: Rounding and flags of a double-precision square root that stops in round 7 or later
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqpost-base")
(value-triple (acl2::tshell-ensure))

(def-sq-post 1 7) (def-sq-post 1 8) (def-sq-post 1 9) (def-sq-post 1 10) (def-sq-post 1 11) (def-sq-post 1 12) (def-sq-post 1 13)
