; sqpost-s.lisp
;
; Purpose: Rounding and flags of a single-precision square root
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "sqpost-base")
(value-triple (acl2::tshell-ensure))

(def-sq-post 0 1) (def-sq-post 0 2) (def-sq-post 0 3) (def-sq-post 0 4) (def-sq-post 0 5) (def-sq-post 0 6)
