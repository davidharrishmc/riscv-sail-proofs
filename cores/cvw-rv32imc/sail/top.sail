// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// One call of the official try_step.  Returns whether the hart waits after it.

// A waiting hart has executed WFI in an earlier step
function w_state(waiting : bool) -> HartState =
  if waiting then HART_WAITING(WAIT_WFI, struct {
    fetch_privilege          = cur_privilege,
    fetch_trigger_reentrance = false,
    fetched_instruction      = WFI(),
    executed_instruction     = Some(WFI()),
    instbits                 = 0x10500073,
    compressed               = false,
  })
  else HART_ACTIVE()

register w_linked : bool       // the step ends in the state from which the next one starts here

val wally_step : (bool, bool) -> bool
function wally_step(waiting, exit_wait) = {
  hart_state = w_state(waiting);
  let waits = try_step(0, exit_wait);
  w_linked = hart_state == w_state(waits);
  waits
}
