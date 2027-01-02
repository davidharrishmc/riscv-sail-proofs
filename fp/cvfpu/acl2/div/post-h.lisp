; post-h.lisp
;
; Purpose: Rounding and flags of a half-precision division
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "SV")
(include-book "post-base")
(value-triple (acl2::tshell-ensure))

(def-post 2 1) (def-post 2 2) (def-post 2 3)
(def-far 2)
