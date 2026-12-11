// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Interface to track interrupts

`include "prim_assert.sv"

interface interrupt_if
  import interrupt_agent_pkg::MaxInterrupts;
(
  input wire                     clk,
  input wire                     rst_n,
  input wire [MaxInterrupts-1:0] interrupts
);

  default clocking @(posedge clk); endclocking
  default disable iff (rst_n !== 1'b1);

  // The interrupts that are being tracked by the monitor.
  //
  // The name has a leading underscore to show that it is internal to the interface (it's configured
  // by the monitor)
  bit [MaxInterrupts-1:0] _tracked_interrupts;

  clocking mon_cb @(posedge clk);
    input interrupts;
  endclocking

  // The interrupt signals should always be known
  KnownInterrupts_A:
    assert property (!$isunknown(interrupts & _tracked_interrupts))
    else `ASSERT_ERROR(KnownInterrupts_A)

endinterface
