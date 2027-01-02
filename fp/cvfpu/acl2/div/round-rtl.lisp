; round-rtl.lisp
;
; Purpose: One round of the RTL in divide mode is one step of the model, whatever the registers hold
;
; Copyright (C) 2026 David_Harris@hmc.edu
;
; SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(in-package "RTL")
(include-book "div-rtl")
(include-book "sat")
(include-book "digit16")
(value-triple (acl2::tshell-ensure))

(sv::defsvtv$ round-run
  :design sv::*div*
  :phases ((:label p
    :overrides (("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.srt_remainder" rem)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.srt_divisor" d)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.bound_sel" bs)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.srt_sel_div" 1)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.srt_sel_sqrt" 0)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.total_qt_rt" q)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.total_qt_rt_minus" qm)
                ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.qt_rt_const_shift_std" k))
    :outputs (("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.srt_remainder_nxt" rem1)
              ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.total_qt_rt_next" q1)
              ("dut.i_ct_vfdsu_top.x_ct_vfdsu_double.x_ct_vfdsu_srt.x_ct_vfdsu_srt_radix16_with_sqrt.total_qt_rt_minus_next" qm1)))))

; The table once more, one number for each column with 12 bits for each row, because the bit-level prover can shift by an unknown amount
(defconst *columns* '(
  (1 #x3403303303303203203103103103003002f02f02f02e02e02d02d02d02c02c02b02b02b02a02a02902902902802802702702702602602502502502402402302302302202202102102102002001f01f01f01e01e01d01d01d01c01c01b01b01b)
  (2 #xb40b30b10b00ae0ad0ac0aa0a90a70a60a50a30a20a009f09e09c09b09909809709509409209109008e08d08b08a08908708608408308208007f07d07c07b07907807607507407207106f06e06d06b06a06806706606406306106005f05d05c)
  (3 #x13413213012d12b12812612412111f11c11a11811511311010e10c1091071041021000fd0fb0f80f60f40f10ef0ec0ea0e80e50e30e00de0dc0d90d70d40d20d00cd0cb0c80c60c40c10bf0bc0ba0b80b50b30b00ae0ac0a90a70a40a20a009d)
  (4 #x1b51b11ae1aa1a71a41a019d19919619318f18c18818518217e17b17717417116d16a16616316015c15915515214f14b14814414113e13a13713313012d12912612211f11c11811511110e10b1071041000fd0fa0f60f30ef0ec0e90e50e20de)
  (5 #x23523022c22822321f21a21621220d2092042001fc1f71f31ee1ea1e61e11dd1d81d41d01cb1c71c21be1ba1b51b11ac1a81a419f19b19619218e18918518017c17817316f16a16616215d15915415014c14714313e13a13613112d128124120)
  (6 #x2b52b02aa2a52a029a29528f28a28527f27a27426f26a26425f25925424f24924423e23923422e22922321e21921320e2082031fe1f81f31ed1e81e31dd1d81d21cd1c81c21bd1b71b21ad1a71a219c19719218c18718117c17717116c166161)
  (7 #x33532f32932231c31530f3093022fc2f52ef2e92e22dc2d52cf2c92c22bc2b52af2a92a229c29528f28928227c27526f26926225c25524f24924223c23522f22922221c21520f2092021fc1f51ef1e91e21dc1d51cf1c91c21bc1b51af1a91a2)
  (8 #x3b63ae3a739f39839138938237a37336c36435d35534e34733f33833032932231a31330b3042fd2f52ee2e62df2d82d02c92c12ba2b32ab2a429c29528e28627f27727026926125a25224b24423c23522d22621f2172102082011fa1f21eb1e3)
  (9 #x43642e42541d41440c4043fb3f33ea3e23da3d13c93c03b83b03a739f39638e38637d37536c36435c35334b34233a3323293213183103082ff2f72ee2e62de2d52cd2c42bc2b42ab2a329a29228a28127927026826025724f24623e23622d225)))
(defund col16 (b m) (acl2::loghead 12 (ash (cadr (assoc m *columns*)) (* -12 (- b 64)))))
(defund same-entries (b m) (if (zp m) t (and (equal (bnd b m) (col16 b m)) (same-entries b (1- m)))))
(defund same-rows (b) (if (or (not (natp b)) (< b 64)) t (and (same-entries b 9) (same-rows (1- b)))))
(local (defthm same-all (same-rows 127) :rule-classes nil))
(local (defthm entries-entry (implies (and (same-entries b n) (natp n) (posp m) (<= m n)) (equal (bnd b m) (col16 b m))) :rule-classes nil
  :hints (("Goal" :induct (same-entries b n) :in-theory (enable same-entries)))))
(local (defthm rows-entries (implies (and (same-rows n) (natp n) (natp b) (<= 64 b) (<= b n)) (same-entries b 9)) :rule-classes nil
  :hints (("Goal" :induct (same-rows n) :in-theory (enable same-rows)))))
(defthmd bnd-is-col16
  (implies (and (integerp b) (<= 64 b) (<= b 127) (posp m) (<= m 9)) (equal (bnd b m) (col16 b m)))
  :hints (("Goal" :use (same-all (:instance rows-entries (n 127)) (:instance entries-entry (n 9))) :in-theory (disable (same-rows) (same-entries)))))
(fgl::disable-definition bnd)
(fgl::add-fgl-rewrite bnd-is-col16)

; The estimate: bits 56 to 45 of the remainder, inverted if it is negative
(defund est16 (rem) (let ((p (acl2::loghead 12 (ash rem -45)))) (if (logbitp 60 rem) (- 4095 p) p)))
(defun tm (m d) (case m (0 0) (1 d) (2 (* 2 d)) (3 (* 3 d)) (4 (* 4 d)) (5 (* 5 d)) (6 (* 6 d)) (7 (* 7 d)) (8 (* 8 d)) (otherwise (* 9 d))))
(defmacro round-outs (body)
  `(let* ((outs (sv::svtv-run (round-run) (list (cons 'rem rem) (cons 'd d) (cons 'bs bs) (cons 'q q) (cons 'qm qm) (cons 'k k))))
          (rem1 (cdr (assoc 'rem1 outs))) (q1 (cdr (assoc 'q1 outs))) (qm1 (cdr (assoc 'qm1 outs))) (m (digit bs (est16 rem))))
     (declare (ignorable rem1 q1 qm1)) ,body))

(fgl::def-fgl-thm round-rem
  :hyp (and (unsigned-byte-p 61 rem) (unsigned-byte-p 56 d) (unsigned-byte-p 7 bs) (<= 64 bs) (unsigned-byte-p 58 q) (unsigned-byte-p 58 qm) (unsigned-byte-p 58 k))
  :concl (round-outs (equal rem1 (acl2::loghead 61 (if (logbitp 60 rem) (+ (* 16 rem) (tm m d)) (- (* 16 rem) (tm m d))))))
  :rule-classes nil)

; The quotient registers in round j: Q has the digits so far, and QM is Q less one unit of the last digit
(defund quo-ok (j q qm) (and (equal (acl2::loghead (- 58 (* 4 j)) q) 0) (equal qm (if (= j 0) 0 (acl2::loghead 58 (- q (expt 2 (- 58 (* 4 j)))))))))
(defmacro quo-thm (j)
  `(fgl::def-fgl-thm ,(intern-in-package-of-symbol (concatenate 'string "ROUND-QUO-" (coerce (explode-atom j 10) 'string)) 'round-rem)
     :hyp (and (unsigned-byte-p 61 rem) (unsigned-byte-p 56 d) (unsigned-byte-p 7 bs) (<= 64 bs) (unsigned-byte-p 58 q) (unsigned-byte-p 58 qm)
               (equal k ,(expt 2 (- 54 (* 4 j)))) (quo-ok ,j q qm))
     :concl (round-outs (let ((w (tm m ,(expt 2 (- 54 (* 4 j))))))
              (and (equal q1 (acl2::loghead 58 (if (logbitp 60 rem) (- q w) (+ q w))))
                   (equal qm1 (acl2::loghead 58 (- (if (logbitp 60 rem) (- q w) (+ q w)) ,(expt 2 (- 54 (* 4 j)))))))))
     :rule-classes nil))
(quo-thm 0) (quo-thm 1) (quo-thm 2) (quo-thm 3) (quo-thm 4) (quo-thm 5) (quo-thm 6)
(quo-thm 7) (quo-thm 8) (quo-thm 9) (quo-thm 10) (quo-thm 11) (quo-thm 12) (quo-thm 13)

; The registers as numbers, and the bounds
(defund rval (rem) (acl2::logext 61 rem))
(fgl::def-fgl-thm est16-ok
  :hyp (and (unsigned-byte-p 61 rem) (< (rval rem) (expt 2 57)) (< (- (expt 2 57)) (rval rem)))
  :concl (let ((e (est16 rem)) (r (if (logbitp 60 rem) (- (rval rem)) (rval rem))))
           (and (natp e) (<= (* (expt 2 45) e) r) (<= r (* (expt 2 45) (1+ e))) (<= 0 r) (iff (logbitp 60 rem) (< (rval rem) 0))))
  :rule-classes nil)
(fgl::def-fgl-thm top-bits
  :hyp (and (unsigned-byte-p 56 d) (<= (expt 2 55) d))
  :concl (let ((b (acl2::loghead 7 (ash d -49)))) (and (natp b) (<= 64 b) (<= b 127) (<= (* (expt 2 49) b) d) (< d (* (expt 2 49) (1+ b)))))
  :rule-classes nil)
(fgl::def-fgl-thm next-rem
  :hyp (and (unsigned-byte-p 61 rem) (unsigned-byte-p 56 d) (natp m) (<= m 9) (unsigned-byte-p 4 m))
  :concl (let ((v (if (logbitp 60 rem) (+ (* 16 (rval rem)) (tm m d)) (- (* 16 (rval rem)) (tm m d)))))
           (implies (and (< v (expt 2 57)) (< (- (expt 2 57)) v))
                    (equal (rval (acl2::loghead 61 (if (logbitp 60 rem) (+ (* 16 rem) (tm m d)) (- (* 16 rem) (tm m d))))) v)))
  :rule-classes nil)
(defthm tm-is (implies (and (natp m) (<= m 9) (acl2-numberp d)) (equal (tm m d) (* m d))) :rule-classes nil
  :hints (("Goal" :cases ((= m 0) (= m 1) (= m 2) (= m 3) (= m 4) (= m 5) (= m 6) (= m 7) (= m 8) (= m 9)))))

; One round of the RTL keeps the invariant
(defund sdigit (rem d) (let ((m (digit (acl2::loghead 7 (ash d -49)) (est16 rem)))) (if (logbitp 60 rem) (- m) m)))
(defund rem-next (rem d)
  (let ((m (digit (acl2::loghead 7 (ash d -49)) (est16 rem)))) (acl2::loghead 61 (if (logbitp 60 rem) (+ (* 16 rem) (tm m d)) (- (* 16 rem) (tm m d))))))
(local (defthm small (implies (and (unsigned-byte-p 56 d) (integerp r) (<= (* 5 r) (* 3 d)) (<= (* -3 d) (* 5 r))) (and (< r (expt 2 57)) (< (- (expt 2 57)) r)))
  :rule-classes nil :hints (("Goal" :in-theory (enable unsigned-byte-p)))))
(defthm rval-int (integerp (rval rem)) :hints (("Goal" :in-theory (enable rval))))
(defthm round-bound
  (implies (and (unsigned-byte-p 61 rem) (unsigned-byte-p 56 d) (<= (expt 2 55) d) (<= (* 5 (rval rem)) (* 3 d)) (<= (* -3 d) (* 5 (rval rem))))
           (let ((v (- (* 16 (rval rem)) (* (sdigit rem d) d))))
             (and (integerp (sdigit rem d)) (equal (rval (rem-next rem d)) v) (<= (* 5 v) (* 3 d)) (<= (* -3 d) (* 5 v)))))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (e/d (sdigit rem-next) (logbitp tm acl2::loghead))
           :use ((:instance small (r (rval rem))) est16-ok top-bits
                 (:instance digit-contains (b (acl2::loghead 7 (ash d -49))) (e (est16 rem)) (r (if (logbitp 60 rem) (- (rval rem)) (rval rem))))
                 (:instance tm-is (m (digit (acl2::loghead 7 (ash d -49)) (est16 rem))))
                 (:instance next-rem (m (digit (acl2::loghead 7 (ash d -49)) (est16 rem))))
                 (:instance small (r (- (* 16 (rval rem)) (* (if (logbitp 60 rem) (- (digit (acl2::loghead 7 (ash d -49)) (est16 rem))) (digit (acl2::loghead 7 (ash d -49)) (est16 rem))) d))))))))
(defthm inv-bounds (implies (r16-inv j r q x d) (and (integerp r) (<= (* 5 r) (* 3 d)) (<= (* -3 d) (* 5 r)))) :rule-classes nil
  :hints (("Goal" :in-theory (enable r16-inv))))
(defthm round-keeps
  (implies (and (natp j) (<= j 13) (integerp x) (unsigned-byte-p 61 rem) (unsigned-byte-p 56 d) (<= (expt 2 55) d) (r16-inv j (rval rem) q x d))
           (r16-inv (1+ j) (rval (rem-next rem d)) (+ q (* (sdigit rem d) (wt j))) x d))
  :rule-classes nil
  :hints (("Goal" :do-not-induct t :in-theory (enable unsigned-byte-p)
           :use (round-bound (:instance inv-bounds (r (rval rem))) (:instance r16-step (r (rval rem)) (m (sdigit rem d)))))))
