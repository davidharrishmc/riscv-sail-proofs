; post-d-a.lisp
;
; Purpose: Rounding and flags of a double-precision division that stops before round 7
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "post-base")
(value-triple (acl2::tshell-ensure))

(def-post 1 1) (def-post 1 2) (def-post 1 3) (def-post 1 4) (def-post 1 5) (def-post 1 6)
(def-far 1)
